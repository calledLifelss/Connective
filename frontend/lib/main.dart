import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:window_manager/window_manager.dart';

import 'models/connection_state.dart';
import 'pages/android_debug_page.dart';
import 'pages/android_home_page.dart';
import 'pages/android_servers_page.dart';
import 'pages/android_settings_page.dart';
import 'pages/dashboard_page.dart';
import 'pages/logs_page.dart';
import 'pages/routing_page.dart';
import 'pages/settings_page.dart';
import 'services/android_bridge.dart';
import 'services/backend_launcher.dart';
import 'services/debug_log_store.dart';
import 'services/notifier.dart';
import 'state/app_store.dart';
import 'theme/connective_theme.dart';
import 'widgets/common.dart';

/// Connective entrypoint. The UI owns presentation only; all networking
/// truth comes from connectived over IPC (docs/IPC_CONTRACT.md) on
/// desktop, or from the in-process Go mobile engine via the Kotlin
/// VpnService layer (docs/ANDROID_PROTOTYPE.md) on Android.
final BackendLauncher _launcher = BackendLauncher();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    await _bootAndroid();
    return;
  }
  final store = AppStore();
  await Notifier.init();
  await _initDesktop(store);
  await _bootBackend(store);
  runApp(ConnectiveApp(store: store, launcher: _launcher));
}

/// Android boot: attach to the Kotlin service over channels, load
/// everything from the Go engine, run the phone layout. No tray, no
/// window manager, no login integration, no updater — and no boot
/// auto-connect (the engine forces it off).
Future<void> _bootAndroid() async {
  final store = AppStore();
  final bridge = AndroidBridge();
  final debug = DebugLogStore(bridge: bridge, store: store);
  FlutterError.onError = (details) {
    debug.error('Flutter',
        'uncaught UI error: ${details.exceptionAsString().split('\n').first}');
  };
  debug.info('Flutter', 'app startup (Android)');
  store.client = bridge;
  try {
    await Notifier.init();
  } catch (_) {}
  try {
    await bridge.connect('android');
    debug.info('Flutter', 'backend channel attached');
    debug.attach();
    store.attachEvents();
    await store.refreshAll();
    debug.info('Flutter',
        'initial state=${store.connectionState} servers=${store.servers.length} subs=${store.subscriptions.length}');
    await store.refreshLogs();
    store.quitApp = () => bridge.closeApp();
  } catch (e) {
    debug.error('Flutter', 'boot failed: $e');
    store.lastError = 'Could not reach the VPN service. Restart the app. ($e)';
  }
  runApp(ConnectiveAndroidApp(store: store, bridge: bridge, debug: debug));
}

Future<void> _bootBackend(AppStore store) async {
  // Start (or attach to) the backend first; the UI cannot work without it.
  final ok = await _launcher.ensure(null);
  if (!ok) {
    store.lastError =
        'Backend not found: place connectived next to the app or on PATH.';
    return;
  }
  final sock = BackendLauncher.socketPath();
  for (var i = 0; i < 10; i++) {
    try {
      await store.boot(sock);
      return;
    } catch (_) {
      await Future.delayed(const Duration(seconds: 1));
    }
  }
  // Boot visible without backend; pages show reconnect guidance.
  store.lastError =
      'Could not reach connectived. Start the backend and restart.';
}

/// Desktop integration: window behavior and owned-close. Runs only in
/// the real app, never in widget tests.
Future<void> _initDesktop(AppStore store) async {
  try {
    await windowManager.ensureInitialized();
    await windowManager.setTitle('Connective');
    await windowManager.setMinimumSize(const Size(900, 620));
    // Own the close gesture so closing the window (X button, Alt+F4 or
    // the taskbar entry's Close) runs the real shutdown path instead of
    // destroying the window and orphaning the daemon.
    await windowManager.setPreventClose(true);
    // launch_at_startup writes the Run value verbatim on Windows:
    // the default install root (C:\Program Files\...) contains
    // spaces, so the path must arrive pre-quoted or the entry
    // truncates at the first space and never launches.
    launchAtStartup.setup(
      appName: 'connective',
      appPath: Platform.isWindows
          ? '"${Platform.resolvedExecutable}"'
          : Platform.resolvedExecutable,
    );
    // Re-point an existing registration at THIS version's exe on
    // every launch: the versioned layout (versions\<ver>\...) makes
    // last update's Run entry stale otherwise.
    if (await launchAtStartup.isEnabled()) {
      await launchAtStartup.enable();
    }
  } catch (_) {
    // Headless/test environments: desktop integration is optional.
  }
}

class ConnectiveApp extends StatefulWidget {
  final AppStore store;
  final BackendLauncher? launcher;

  const ConnectiveApp({super.key, required this.store, this.launcher});

  @override
  State<ConnectiveApp> createState() => _ConnectiveAppState();
}

class _ConnectiveAppState extends State<ConnectiveApp> with WindowListener {
  int _index = 0;
  bool _authDialogOpen = false;

  /// True once the single quit routine started. Every close gesture (X,
  /// Alt+F4, Ctrl+Q, SIGTERM/INT/HUP) funnels into [_quit], which runs
  /// exactly once and exits the process.
  bool _closing = false;

  /// OS signal subscriptions (logout / kill / session teardown). They
  /// route through the same quit routine so the tunnel never outlives
  /// the UI.
  final List<StreamSubscription<ProcessSignal>> _signalSubs = [];

  /// Root navigator key: dialogs must be shown from the Navigator's
  /// context (inside MaterialApp), never from this State's own context,
  /// which sits ABOVE MaterialApp and has no Navigator or
  /// MaterialLocalizations (that was the Bug 4 null-check crash that
  /// left Connect hanging forever).
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _lastTheme = widget.store.settings.theme;
    widget.store.quitApp = _quit;
    final launcher = widget.launcher;
    if (launcher != null) {
      widget.store.ensureBackend = () => launcher.ensure(null);
    }
    widget.store.addListener(_onStoreChanged);
    windowManager.addListener(this);
    // A logout, `kill` or session teardown must take the tunnel down
    // with the UI, not leave connectived orphaned.
    //
    // Windows: watch NOTHING. Dart throws SignalException when
    // listening for SIGTERM/SIGHUP there — and asynchronously, so a
    // try/catch around listen() does NOT contain it (it escapes into
    // the zone and crashes every widget test pumping this app; this
    // was the dominant Windows CI failure). Graceful quit on Windows
    // comes from the window-close path (_quit via windowManager),
    // and a GUI app receives no console-control signals anyway.
    if (!Platform.isWindows) {
      for (final sig in const [
        ProcessSignal.sigterm,
        ProcessSignal.sigint,
        ProcessSignal.sighup,
      ]) {
        try {
          _signalSubs.add(sig.watch().listen((_) => _quit(), onError: (_) {}));
        } catch (_) {
          // A platform without this signal: skip it, others may work.
        }
      }
    }
  }

  @override
  void dispose() {
    for (final s in _signalSubs) {
      s.cancel();
    }
    widget.store.quitApp = null;
    widget.store.removeListener(_onStoreChanged);
    windowManager.removeListener(this);
    // NOTE: the store is injected (owned by main/test), never disposed here.
    super.dispose();
  }

  /// Shows the session sudo-password popup when the daemon reports a
  /// privileged operation is blocked on authentication. The popup
  /// re-asks on a wrong password; on success the pending connect is
  /// retried automatically.
  String _lastTheme = '';

  void _onStoreChanged() {
    final theme = widget.store.settings.theme;
    if (theme != _lastTheme) {
      _lastTheme = theme;
      if (mounted) setState(() {});
    }
    if (!widget.store.authRequired || _authDialogOpen) return;
    _authDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await _showAuthDialog();
      } catch (_) {
        // Never let a dialog failure wedge the connect flow: end the
        // auth prompt visibly instead of hanging on "Connecting".
        widget.store.dismissAuthPrompt();
      } finally {
        _authDialogOpen = false;
        // A retried operation that fails elevation again sets
        // authRequired while this dialog is still open (the listener
        // above drops it because _authDialogOpen was true). Re-check
        // now that we're closed, or the user is stranded disconnected
        // with no prompt and no error.
        if (mounted && widget.store.authRequired) _onStoreChanged();
      }
    });
  }

  Future<void> _showAuthDialog() async {
    final store = widget.store;
    final navContext = _navigatorKey.currentContext;
    if (navContext == null) {
      // No Navigator yet (dialog requested before the first frame):
      // fail visibly instead of crashing or hanging.
      store.dismissAuthPrompt();
      return;
    }
    final ok = await showConnectiveDialog<bool>(
      context: navContext,
      barrierDismissible: false,
      builder: (dialogContext) => _AuthDialog(store: store),
    );
    if (ok == true) {
      // Password accepted and cached for the session: retry the exact
      // operation that asked for elevation (toggles re-evaluate state;
      // a server switch retries the switch, not a disconnect).
      final retry = store.consumeAuthRetry() ?? store.toggleConnection;
      await retry();
    } else {
      store.dismissAuthPrompt();
    }
  }

  /// The single desktop quit routine. Shows a non-interactive
  /// "Closing…" state, asks the daemon to tear down and exit, waits for
  /// the socket to disappear, and force-stops it if the graceful path
  /// stalls. Capped at ~10 seconds so a wedged helper can never block
  /// quitting forever.
  Future<void> _quit() async {
    if (_closing) return;
    _closing = true;
    // Closing our own socket looks exactly like a daemon drop: tell the
    // store so its auto-reconnect doesn't fight the quit.
    widget.store.quitInProgress = true;
    if (mounted) setState(() {});
    // Let the closing frame paint before any teardown work.
    await Future<void>.delayed(const Duration(milliseconds: 80));

    final store = widget.store;
    final deadline = DateTime.now().add(const Duration(seconds: 10));

    try {
      await store.client
          .call('daemon.shutdown')
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      // Daemon already gone or busy; the safety net still covers it.
    }
    try {
      await store.client.close();
    } catch (_) {}

    final sock = BackendLauncher.socketPath();
    while (DateTime.now().isBefore(deadline)) {
      if (!await BackendLauncher.socketAlive(sock)) break;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (await BackendLauncher.socketAlive(sock)) {
      // Graceful shutdown stalled (elevated core, stuck helper): stop the
      // daemon by pid, then SIGKILL as the last resort.
      await widget.launcher?.forceStop();
    }
    await widget.launcher?.stopOwned();
    exit(0);
  }

  @override
  void onWindowClose() async {
    // Closing the window (X, Alt+F4 or the taskbar entry's Close) quits
    // the app fully: the tunnel and daemon go down with it. Minimize
    // stays an ordinary minimize — there is no tray or hidden mode.
    await _quit();
  }

  /// Maps the persisted `settings.theme` string to a [ThemeMode]. The
  /// desktop app ships both palettes; anything unrecognised stays dark,
  /// matching the historical default.
  ThemeMode _themeMode(String theme) {
    switch (theme) {
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      default:
        return ThemeMode.dark;
    }
  }

  @override
  Widget build(BuildContext context) {
    // No store-wide ListenableBuilder here: it rebuilt the ENTIRE app
    // tree (all mounted pages, visible or Offstage) on every store
    // notification — including the ~1/s stats ticks of a connected
    // session. Pages subscribe to the store themselves; this shell
    // rebuilds only for navigation, theme, and closing state (theme
    // changes arrive via _onStoreChanged -> setState).
    {
      final pages = [
        DashboardPage(store: widget.store),
        RoutingPage(store: widget.store),
        SettingsPage(store: widget.store),
        LogsPage(store: widget.store),
      ];
      return MaterialApp(
        navigatorKey: _navigatorKey,
        title: 'Connective',
        theme: ConnectiveTheme.buildLightTheme(),
        darkTheme: ConnectiveTheme.buildDarkTheme(),
        themeMode: _themeMode(widget.store.settings.theme),
        themeAnimationDuration: ConnectiveMotion.themeSwitch,
        themeAnimationCurve: ConnectiveMotion.standard,
        debugShowCheckedModeBanner: false,
        home: Focus(
          autofocus: true,
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.keyQ, control: true):
                  _quit,
            },
            child: Stack(
              children: [
                Scaffold(
                  body: Row(
                    children: [
                      _Sidebar(
                        store: widget.store,
                        index: _index,
                        onSelect: (i) {
                          setState(() => _index = i);
                          // Pages stay mounted once visited (scroll/focus
                          // survive), so LogsPage.initState won't re-fire
                          // on revisit — pull fresh logs on every entry.
                          if (i == 3) widget.store.refreshLogs();
                        },
                      ),
                      Expanded(
                        child: _ScreenSwitcher(index: _index, pages: pages),
                      ),
                    ],
                  ),
                ),
                if (_closing) const _ClosingOverlay(),
              ],
            ),
          ),
        ),
      );
    }
  }
}

/// Keeps every visited page mounted (so scroll position, filter text and
/// focus survive) while switching with a 120ms cross-fade (fade only,
/// no slide). Pages never overlap interactively: the outgoing page is
/// pointer-ignored for the duration of the fade.
class _ScreenSwitcher extends StatefulWidget {
  final int index;
  final List<Widget> pages;

  const _ScreenSwitcher({required this.index, required this.pages});

  @override
  State<_ScreenSwitcher> createState() => _ScreenSwitcherState();
}

class _ScreenSwitcherState extends State<_ScreenSwitcher>
    with TickerProviderStateMixin {
  late final AnimationController _in;
  late final AnimationController _out;
  late int _current;
  int? _outgoing;
  final Set<int> _mounted = <int>{};

  @override
  void initState() {
    super.initState();
    _current = widget.index;
    _mounted.add(_current);
    _in = AnimationController(
      vsync: this,
      duration: ConnectiveMotion.pageEnter,
      value: 1,
    );
    _out = AnimationController(
      vsync: this,
      duration: ConnectiveMotion.pageExit,
    );
  }

  @override
  void didUpdateWidget(covariant _ScreenSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index == _current) return;
    final reduce = ConnectiveMotion.reduced(context);
    setState(() {
      _outgoing = _current;
      _current = widget.index;
      _mounted.add(_current);
    });
    if (reduce) {
      _out.value = 0;
      _in.value = 1;
      setState(() => _outgoing = null);
      return;
    }
    // 120ms cross-fade only: outgoing fades out while incoming fades
    // in, simultaneously (no slide, no sequential wait).
    _in.forward(from: 0);
    _out.forward(from: 0).then((_) {
      if (!mounted) return;
      setState(() => _outgoing = null);
    });
  }

  @override
  void dispose() {
    _in.dispose();
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inCurve = CurvedAnimation(parent: _in, curve: ConnectiveMotion.enter);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.pages.length; i++)
          if (i == _outgoing)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _out,
                  child: widget.pages[i],
                  builder: (context, child) => Opacity(
                    opacity: (1 -
                            ConnectiveMotion.exit
                                .transform(_out.value.clamp(0.0, 1.0)))
                        .clamp(0.0, 1.0),
                    child: child,
                  ),
                ),
              ),
            )
          else if (i == _current)
            Positioned.fill(
              child: AnimatedBuilder(
                animation: inCurve,
                child: widget.pages[i],
                builder: (context, child) => Opacity(
                  opacity: inCurve.value.clamp(0.0, 1.0),
                  child: child,
                ),
              ),
            )
          else if (_mounted.contains(i))
            Positioned.fill(
              child: Offstage(offstage: true, child: widget.pages[i]),
            ),
      ],
    );
  }
}

/// Non-interactive shutdown veil: the window stays visible while the
/// tunnel is torn down, but nothing can be clicked. Deliberately plain —
/// no spinner that implies an indefinite wait; the quit path is capped.
class _ClosingOverlay extends StatelessWidget {
  const _ClosingOverlay();

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Positioned.fill(
      child: AbsorbPointer(
        child: ColoredBox(
          color: t.scrim,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: ConnectiveTheme.s24,
                vertical: ConnectiveTheme.s16,
              ),
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(ConnectiveTheme.rLg),
                border: Border.all(
                    color: t.border, width: ConnectiveTheme.borderWidth),
              ),
              child: Text('Closing…', style: t.body),
            ),
          ),
        ),
      ),
    );
  }
}

/// Session elevation popup: collects the user's sudo password once per
/// session so the daemon can run privileged helper operations without
/// per-action system dialogs. A wrong password keeps the dialog open
/// with an error; Cancel aborts the pending connection.
class _AuthDialog extends StatefulWidget {
  final AppStore store;
  const _AuthDialog({required this.store});

  @override
  State<_AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<_AuthDialog> {
  final _controller = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final password = _controller.text;
    if (password.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ok = await widget.store.provideAuthPassword(password);
      if (!mounted) return;
      if (ok) {
        _controller.clear();
        Navigator.of(context).pop(true);
        return;
      }
      // Wrong password: clear the field and ask again.
      _controller.clear();
      setState(() {
        _busy = false;
        _error = 'Incorrect password. Try again.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = widget.store.lastError ?? e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Dialog(
      backgroundColor: ConnectiveTheme.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: ConnectiveTheme.s24,
        vertical: ConnectiveTheme.s24,
      ),
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: ConnectiveTheme.dialogMaxWidth),
        child: Container(
          padding: const EdgeInsets.all(ConnectiveTheme.s20),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(ConnectiveTheme.rXl),
            border:
                Border.all(color: t.border, width: ConnectiveTheme.borderWidth),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Administrator permission',
                style: t.body.copyWith(
                  fontSize: ConnectiveTheme.fs15,
                  fontWeight: FontWeight.w600,
                  color: t.textPrimary,
                ),
              ),
              const SizedBox(height: ConnectiveTheme.s4),
              Text(
                'A one-time unlock for this session',
                style: t.caption,
              ),
              const SizedBox(height: ConnectiveTheme.s16),
              Text(
                'Connective needs administrator rights to manage the VPN '
                '(TUN device, firewall). Enter your user password — it is '
                'kept in memory for this session only and never stored.',
                style: t.caption,
              ),
              const SizedBox(height: ConnectiveTheme.s16),
              TextField(
                controller: _controller,
                obscureText: _obscure,
                enableSuggestions: false,
                autocorrect: false,
                autofocus: true,
                enabled: !_busy,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Password',
                  errorText: _error,
                  suffixIcon: IconButton(
                    tooltip: _obscure ? 'Show password' : 'Hide password',
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: ConnectiveTheme.s18,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
              ),
              const SizedBox(height: ConnectiveTheme.s20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  CButton(
                    label: 'Cancel',
                    variant: CButtonVariant.text,
                    onPressed:
                        _busy ? null : () => Navigator.of(context).pop(false),
                  ),
                  const SizedBox(width: ConnectiveTheme.s8),
                  CButton(
                    label: 'Unlock',
                    variant: CButtonVariant.primary,
                    loading: _busy,
                    onPressed: _busy ? null : _submit,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Flat, compact left navigation: a brand block, four 36px rows and a
/// pinned session status. No gradients, glows or section labels.
class _Sidebar extends StatelessWidget {
  final AppStore store;
  final int index;
  final ValueChanged<int> onSelect;

  const _Sidebar(
      {required this.store, required this.index, required this.onSelect});

  static const _labels = [
    'Dashboard',
    'Routing',
    'Settings',
    'Logs',
  ];

  static const _icons = [
    Icons.grid_view_outlined,
    Icons.route_outlined,
    Icons.tune_outlined,
    Icons.terminal_outlined,
  ];

  static const _iconsActive = [
    Icons.grid_view_rounded,
    Icons.route_rounded,
    Icons.tune_rounded,
    Icons.terminal_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    // The sidebar reads live store state (status pill, update dot), so
    // it subscribes itself now that the app shell no longer rebuilds
    // the whole tree on every store notification.
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Container(
      width: ConnectiveTheme.sidebarWidth,
      decoration: BoxDecoration(
        color: t.sidebar,
        border: Border(
          right:
              BorderSide(color: t.border, width: ConnectiveTheme.borderWidth),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              ConnectiveTheme.s16,
              ConnectiveTheme.s16,
              ConnectiveTheme.s16,
              ConnectiveTheme.s12,
            ),
            child: Row(
              children: [
                const _BrandMark(),
                const SizedBox(width: ConnectiveTheme.s12),
                Expanded(
                  child: Text(
                    'Connective',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.body.copyWith(
                      fontSize: ConnectiveTheme.fs15,
                      fontWeight: FontWeight.w600,
                      color: t.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: ConnectiveTheme.s8),
            child: SizedBox(
              height: _labels.length * _SidebarItem.pitch -
                  (_SidebarItem.pitch - _SidebarItem.height),
              child: Stack(
                children: [
                  AnimatedPositioned(
                    duration: ConnectiveMotion.dur(
                      context,
                      ConnectiveMotion.sidebarPill,
                    ),
                    curve: ConnectiveMotion.standard,
                    left: 0,
                    right: 0,
                    top: index * _SidebarItem.pitch,
                    height: _SidebarItem.height,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        // Selected = filled accentTint pill (no outline;
                        // the outline is reserved for keyboard focus).
                        color: t.accentTint,
                        borderRadius:
                            BorderRadius.circular(ConnectiveTheme.rMd),
                      ),
                    ),
                  ),
                  Column(
                    children: [
                      for (var i = 0; i < _labels.length; i++)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: i == _labels.length - 1
                                ? 0
                                : ConnectiveTheme.s2,
                          ),
                          child: _SidebarItem(
                            label: _labels[i],
                            icon: _icons[i],
                            activeIcon: _iconsActive[i],
                            selected: i == index,
                            showUpdateDot: i == 2 && store.updateAvailable,
                            onTap: () => onSelect(i),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          _SidebarStatus(
            store: store,
            onTap: () => onSelect(0),
          ),
        ],
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Container(
      width: ConnectiveTheme.s28,
      height: ConnectiveTheme.s28,
      decoration: BoxDecoration(
        color: t.textPrimary,
        borderRadius: BorderRadius.circular(ConnectiveTheme.rSm),
      ),
      child: Icon(
        Icons.all_inclusive,
        size: ConnectiveTheme.s18,
        color: t.surface,
      ),
    );
  }
}

class _SidebarItem extends StatefulWidget {
  static const double height = 36;
  static const double pitch = 38;

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final bool showUpdateDot;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.showUpdateDot,
    required this.onTap,
  });

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final selected = widget.selected;
    // Selected: accent icon + primary text on the accentTint pill.
    final foreground = selected ? t.textPrimary : t.textSecondary;
    final iconForeground = selected ? t.accent : t.textSecondary;
    final background =
        !selected && _hover ? t.surfaceHover : ConnectiveTheme.transparent;

    return CFocusRing(
      radius: ConnectiveTheme.rMd,
      onActivate: widget.onTap,
      child: Semantics(
        button: true,
        selected: selected,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: ConnectiveMotion.dur(context, ConnectiveMotion.hover),
              curve: ConnectiveMotion.standard,
              height: _SidebarItem.height,
              padding: const EdgeInsets.symmetric(
                horizontal: ConnectiveTheme.s12,
              ),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(ConnectiveTheme.rMd),
              ),
              child: Row(
                children: [
                  TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: iconForeground),
                    duration:
                        ConnectiveMotion.dur(context, ConnectiveMotion.fast),
                    curve: ConnectiveMotion.standard,
                    builder: (context, color, _) => Icon(
                      selected ? widget.activeIcon : widget.icon,
                      size: ConnectiveTheme.s18,
                      color: color ?? iconForeground,
                    ),
                  ),
                  const SizedBox(width: ConnectiveTheme.s8),
                  Expanded(
                    child: AnimatedDefaultTextStyle(
                      duration:
                          ConnectiveMotion.dur(context, ConnectiveMotion.fast),
                      curve: ConnectiveMotion.standard,
                      style: t.rowTitle.copyWith(
                        fontSize: ConnectiveTheme.fs13_5,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                        color: foreground,
                      ),
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (widget.showUpdateDot)
                    Container(
                      width: ConnectiveTheme.dotSize,
                      height: ConnectiveTheme.dotSize,
                      decoration: BoxDecoration(
                        color: t.textSecondary,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarStatus extends StatefulWidget {
  final AppStore store;
  final VoidCallback onTap;

  const _SidebarStatus({required this.store, required this.onTap});

  @override
  State<_SidebarStatus> createState() => _SidebarStatusState();
}

class _SidebarStatusState extends State<_SidebarStatus> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final state = widget.store.connectionState;
    final connected = ConnectionStates.isConnected(state);
    final alive = widget.store.backendAlive;

    final Color dot;
    if (!alive) {
      dot = t.danger;
    } else if (connected) {
      dot = state == ConnectionStates.degraded ? t.warning : t.success;
    } else {
      dot = t.textTertiary;
    }

    final server = widget.store.activeServer;
    final title = connected
        ? (server?.displayName ?? ConnectionStates.label(state))
        : ConnectionStates.label(state);
    final caption = !alive
        ? 'daemon offline'
        : connected
            ? 'Protected'
            : 'Not protected';
    final captionColor = t.textSecondary;

    return CFocusRing(
      radius: ConnectiveTheme.rSm,
      onActivate: widget.onTap,
      child: Semantics(
        button: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: ConnectiveMotion.dur(context, ConnectiveMotion.hover),
              curve: ConnectiveMotion.standard,
              padding: const EdgeInsets.symmetric(
                horizontal: ConnectiveTheme.s12,
                vertical: ConnectiveTheme.s12,
              ),
              decoration: BoxDecoration(
                color: _hover ? t.surfaceHover : ConnectiveTheme.transparent,
                border: Border(
                  top: BorderSide(
                      color: t.divider, width: ConnectiveTheme.borderWidth),
                ),
              ),
              child: Row(
                children: [
                  CStatusDot(
                    color: dot,
                    pulse: ConnectionStates.isBusy(state),
                  ),
                  const SizedBox(width: ConnectiveTheme.s8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CStatusSwap(
                          child: connected && server != null
                              ? ServerNameText(
                                  server.rawName,
                                  key: ValueKey(
                                      'sidebar-title-${server.rawName}'),
                                  style: t.body.copyWith(
                                    fontSize: ConnectiveTheme.fs12_5,
                                    fontWeight: FontWeight.w500,
                                    color: t.textPrimary,
                                  ),
                                )
                              : Text(
                                  title,
                                  key: ValueKey('sidebar-title-$title'),
                                  maxLines: 1,
                                  style: t.body.copyWith(
                                    fontSize: ConnectiveTheme.fs12_5,
                                    fontWeight: FontWeight.w500,
                                    color: t.textPrimary,
                                  ),
                                ),
                        ),
                        const SizedBox(height: ConnectiveTheme.s2),
                        CStatusSwap(
                          child: Text(
                            caption,
                            key: ValueKey('sidebar-caption-$caption'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.caption.copyWith(color: captionColor),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: ConnectiveTheme.s8),
                  Text(
                    'v6.0',
                    style: t.caption.copyWith(
                      fontSize: ConnectiveTheme.fs10,
                      fontWeight: FontWeight.w500,
                      color: t.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Android shell: phone-first bottom navigation (no sidebar, no tray,
/// no window controls). Backgrounding the activity or recreating it
/// never disconnects the VPN — the VpnService owns the session. The
/// overflow "Close app" action is the explicit full-close path: it
/// disconnects the VPN, stops the service, and removes the task.
class ConnectiveAndroidApp extends StatefulWidget {
  final AppStore store;
  final AndroidBridge bridge;
  final DebugLogStore debug;

  const ConnectiveAndroidApp(
      {super.key,
      required this.store,
      required this.bridge,
      required this.debug});

  @override
  State<ConnectiveAndroidApp> createState() => _ConnectiveAndroidAppState();
}

class _ConnectiveAndroidAppState extends State<ConnectiveAndroidApp>
    with WidgetsBindingObserver {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.debug.info('Flutter', 'app resumed (VPN session untouched)');
    } else if (state == AppLifecycleState.paused) {
      widget.debug
          .info('Flutter', 'app paused (backgrounded; VPN keeps running)');
    }
  }

  void _openSessionLogs() {
    widget.debug.info('Flutter', 'session logs opened');
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Session Logs')),
          body: SafeArea(
            child: AndroidDebugPage(
              debug: widget.debug,
              fetchInfo: widget.bridge.debugInfo,
              onExport: widget.bridge.debugExport,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _closeApp() async {
    final ok = await showConnectiveDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Close Connective?'),
            content: const Text(
                'This disconnects the VPN and stops the app completely.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('Close app')),
            ],
          ),
        ) ??
        false;
    if (ok) {
      try {
        widget.store.quitInProgress = true;
        await widget.bridge.closeApp();
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      AndroidHomePage(
        store: widget.store,
        bridge: widget.bridge,
        debug: widget.debug,
        onOpenServers: () => setState(() => _index = 1),
        onOpenSubscriptions: () => setState(() => _index = 2),
      ),
      AndroidServersPage(store: widget.store),
      AndroidSubscriptionsPage(store: widget.store),
      AndroidSettingsPage(store: widget.store, bridge: widget.bridge),
      LogsPage(store: widget.store, showTitle: false),
    ];
    const labels = [
      'Home',
      'Servers',
      'Subs',
      'Settings',
      'Logs',
    ];
    const icons = [
      Icons.home_outlined,
      Icons.dns_outlined,
      Icons.subscriptions_outlined,
      Icons.settings_outlined,
      Icons.terminal_outlined,
    ];
    const activeIcons = [
      Icons.home_rounded,
      Icons.dns_rounded,
      Icons.subscriptions_rounded,
      Icons.settings_rounded,
      Icons.terminal_rounded,
    ];
    return MaterialApp(
      title: 'Connective',
      theme: ConnectiveTheme.buildLightTheme(),
      darkTheme: ConnectiveTheme.buildDarkTheme(),
      themeMode: ThemeMode.system,
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        final t = ConnectiveTheme.of(context);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: ConnectiveTheme.systemUiOverlay(t),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: Scaffold(
        appBar: AppBar(
          title: Text(labels[_index]),
          actions: [
            // No build-flavor chip here: the Session Logs screen
            // header already shows version/flavor/commit. Keep the
            // bar to the session-logs entry, status dot and overflow.
            IconButton(
              tooltip: 'Session logs',
              icon: const Icon(Icons.receipt_long_outlined),
              onPressed: _openSessionLogs,
            ),
            ListenableBuilder(
              listenable: widget.store,
              builder: (context, _) {
                final t = ConnectiveTheme.of(context);
                final s = widget.store.connectionState;
                final connected = ConnectionStates.isConnected(s);
                final busy = ConnectionStates.isBusy(s);
                final dot = connected
                    ? (s == ConnectionStates.degraded ? t.warning : t.success)
                    : (s == ConnectionStates.error
                        ? t.danger
                        : (busy ? t.warning : t.textSecondary));
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: ConnectiveTheme.dotSize,
                      height: ConnectiveTheme.dotSize,
                      decoration:
                          BoxDecoration(color: dot, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: ConnectiveTheme.s4),
                    PopupMenuButton<String>(
                      tooltip: 'More',
                      icon: const Icon(Icons.more_horiz),
                      onSelected: (v) {
                        if (v == 'close') _closeApp();
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem<String>(
                          value: 'close',
                          child: Text('Close app (disconnects VPN)'),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(width: ConnectiveTheme.s4),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: IndexedStack(index: _index, children: pages),
        ),
        bottomNavigationBar: _AndroidBottomNav(
          index: _index,
          labels: labels,
          icons: icons,
          activeIcons: activeIcons,
          onSelect: (i) {
            setState(() => _index = i);
            if (i == 4) widget.store.refreshLogs();
          },
        ),
      ),
    );
  }
}

/// Phone bottom navigation: surface bar with a hairline top border, a
/// surfaceMuted indicator pill for the active item, primary text for the
/// active icon/label, secondary for the rest. Accent is deliberately absent.
class _AndroidBottomNav extends StatelessWidget {
  final int index;
  final List<String> labels;
  final List<IconData> icons;
  final List<IconData> activeIcons;
  final ValueChanged<int> onSelect;

  const _AndroidBottomNav({
    required this.index,
    required this.labels,
    required this.icons,
    required this.activeIcons,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(
          top: BorderSide(
            color: t.hairline,
            width: ConnectiveTheme.borderWidth,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: ConnectiveTheme.navBarHeight,
          child: Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: _AndroidNavItem(
                    label: labels[i],
                    icon: i == index ? activeIcons[i] : icons[i],
                    selected: i == index,
                    onTap: () => onSelect(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AndroidNavItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _AndroidNavItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final foreground = selected ? t.textPrimary : t.textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: AnimatedContainer(
            duration: ConnectiveMotion.dur(context, ConnectiveMotion.fast),
            curve: ConnectiveMotion.standard,
            margin: const EdgeInsets.symmetric(
              horizontal: ConnectiveTheme.s8,
              vertical: ConnectiveTheme.s4,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: ConnectiveTheme.s12,
              vertical: ConnectiveTheme.s4,
            ),
            decoration: BoxDecoration(
              color: selected ? t.surfaceMuted : ConnectiveTheme.transparent,
              borderRadius: BorderRadius.circular(ConnectiveTheme.radiusPill),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon,
                    size: ConnectiveTheme.navIconSize, color: foreground),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.caption.copyWith(
                    fontSize: ConnectiveTheme.navLabelSize,
                    color: foreground,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
