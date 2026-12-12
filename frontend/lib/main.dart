import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'models/connection_state.dart';
import 'pages/android_debug_page.dart';
import 'pages/android_home_page.dart';
import 'pages/android_servers_page.dart';
import 'pages/android_settings_page.dart';
import 'pages/dashboard_page.dart';
import 'pages/logs_page.dart' as legacy_logs;
import 'pages/routing_page.dart';
import 'pages/settings_page.dart';
import 'stitch/live_state.dart';
import 'stitch/pages/logs_page.dart' as stitch_logs;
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
    // The Stitch cockpit is a wide desktop layout (bento grid +
    // fixed dial): 900px wide overflowed its rows. 1180 keeps every
    // panel's designed proportions intact.
    await windowManager.setMinimumSize(const Size(1180, 720));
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

/// Whether a window-close gesture should hide to the tray instead of
/// quitting. Minimize-to-tray does that on Linux/macOS; on Windows
/// close always exits (the tray, when enabled, catches minimize —
/// see onWindowClose). Pure so the platform matrix is unit-testable
/// on any host.
bool shouldHideToTrayOnClose(
        {required bool isWindows, required bool trayMode}) =>
    !isWindows && trayMode;

class ConnectiveApp extends StatefulWidget {
  final AppStore store;
  final BackendLauncher? launcher;

  const ConnectiveApp({super.key, required this.store, this.launcher});

  @override
  State<ConnectiveApp> createState() => _ConnectiveAppState();
}

class _ConnectiveAppState extends State<ConnectiveApp>
    with WindowListener, TrayListener {
  int _index = 0;
  bool _authDialogOpen = false;

  /// One live adapter shared by all four Stitch pages (each page's own
  /// sidebar/header reads it; navigation switches the mounted page).
  late final StitchLiveState _stitchState = StitchLiveState(widget.store);

  bool _trayActive = false;
  String _trayMenuState = '';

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
    // Shell-owned preferences surfaced through the live adapter:
    // launch-on-login lives in the store/notifier, minimize-to-tray
    // is a window behavior persisted locally.
    _stitchState.onTrayModeChanged = _setTrayMode;
    _stitchState.onLaunchOnLoginChanged =
        (v) => widget.store.setLaunchOnLogin(v);
    unawaited(_loadTrayPref());
    unawaited(widget.store.refreshLoginState());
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
    if (_trayActive) {
      trayManager.removeListener(this);
      unawaited(_destroyTray());
    }
    _stitchState.dispose();
    // NOTE: the store is injected (owned by main/test), never disposed here.
    super.dispose();
  }

  /// Shows the session sudo-password popup when the daemon reports a
  /// privileged operation is blocked on authentication. The popup
  /// re-asks on a wrong password; on success the pending connect is
  /// retried automatically.
  String _lastTheme = '';

  void _onStoreChanged() {
    _stitchState.launchOnLoginState = widget.store.launchOnLogin;
    if (_trayActive && _trayMenuState != widget.store.connectionState) {
      _trayMenuState = widget.store.connectionState;
      unawaited(_refreshTrayMenu());
    }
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
    // Minimize-to-tray (Settings): closing hides to the tray and the
    // tunnel/app process stay alive in the background. Otherwise
    // closing (X, Alt+F4, taskbar Close) quits fully: tunnel and
    // daemon go down with it.
    //
    // Windows exception: closing the window always quits. Windows
    // users expect X / taskbar Close to exit; there the tray (when
    // enabled) catches *minimize* instead, and the tray menu's Exit
    // is the explicit quit path from the background.
    if (shouldHideToTrayOnClose(
        isWindows: Platform.isWindows, trayMode: _stitchState.trayMode == true)) {
      await _hideToTray();
      return;
    }
    await _quit();
  }

  @override
  void onWindowMinimize() async {
    if (_stitchState.trayMode == true) {
      await _hideToTray();
    }
  }

  // --- tray (optional, Settings → Minimize to system tray) ---

  Future<void> _loadTrayPref() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getBool('minimizeToTray') ?? false;
      _stitchState.trayMode = v;
      if (v) await _initTray();
    } catch (_) {
      // Headless/test: tray is optional desktop integration.
    }
  }

  Future<void> _setTrayMode(bool v) async {
    _stitchState.trayMode = v;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('minimizeToTray', v);
    } catch (_) {}
    if (v) {
      await _initTray();
    } else {
      await _destroyTray();
    }
    _stitchState.poke();
  }

  Future<void> _initTray() async {
    if (_trayActive) return;
    try {
      await trayManager.setIcon('assets/tray.ico');
      await trayManager.setToolTip('Connective');
      trayManager.addListener(this);
      _trayActive = true;
      _trayMenuState = widget.store.connectionState;
      await _refreshTrayMenu();
    } catch (_) {
      _trayActive = false;
    }
  }

  Future<void> _destroyTray() async {
    if (!_trayActive) return;
    _trayActive = false;
    try {
      trayManager.removeListener(this);
      await trayManager.destroy();
    } catch (_) {}
  }

  Future<void> _refreshTrayMenu() async {
    if (!_trayActive) return;
    final connected =
        ConnectionStates.isConnected(widget.store.connectionState);
    try {
      await trayManager.setContextMenu(Menu(items: [
        MenuItem(label: 'Open Connective', onClick: (_) => _showWindow()),
        MenuItem(
            label: connected ? 'Disconnect' : 'Connect',
            onClick: (_) => widget.store.toggleConnection()),
        MenuItem.separator(),
        MenuItem(label: 'Exit', onClick: (_) => _quit()),
      ]));
    } catch (_) {}
  }

  Future<void> _hideToTray() async {
    try {
      await windowManager.hide();
    } catch (_) {}
  }

  void _showWindow() {
    unawaited(windowManager.show());
    unawaited(windowManager.focus());
  }

  @override
  void onTrayIconMouseDown() => _showWindow();

  @override
  void onTrayIconRightMouseDown() async {
    // Rebuild right before showing so Connect/Disconnect always
    // matches the tunnel state at click time, not at last refresh.
    await _refreshTrayMenu();
    unawaited(trayManager.popUpContextMenu());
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
      void selectPage(int i) {
        setState(() => _index = i);
        // Pages stay mounted once visited (scroll/focus survive), so
        // LogsPage.initState won't re-fire on revisit — pull fresh
        // logs on every entry.
        if (i == 3) widget.store.refreshLogs();
      }

      final pages = [
        DashboardPage(
            store: widget.store, state: _stitchState, onNavigate: selectPage),
        RoutingPage(
            store: widget.store, state: _stitchState, onNavigate: selectPage),
        SettingsPage(
            store: widget.store, state: _stitchState, onNavigate: selectPage),
        stitch_logs.LogsPage(state: _stitchState, onNavigate: selectPage),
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
                  // The Stitch pages carry their own collapsible rail
                  // (ConnectivePageShell), so the shell only switches
                  // pages; each page's onNavigate drives selectPage.
                  body: _ScreenSwitcher(index: _index, pages: pages),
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

  // This State sits ABOVE the MaterialApp it builds, so
  // Navigator.of(context) finds no Navigator ancestor and the
  // Session Logs push silently threw (on-device 2026-12-10: the
  // AppBar session-logs button did nothing). Route via key instead.
  final _navigatorKey = GlobalKey<NavigatorState>();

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
    _navigatorKey.currentState?.push(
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
      legacy_logs.LogsPage(store: widget.store, showTitle: false),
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
      navigatorKey: _navigatorKey,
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
