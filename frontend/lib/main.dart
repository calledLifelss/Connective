import 'dart:io';

import 'package:flutter/material.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:tray_manager/legacy.dart';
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
import 'widgets/honey.dart';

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
  debug.info('Flutter', 'app startup (Android debug prototype)');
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
    store.lastError =
        'Could not reach the VPN service. Restart the app. ($e)';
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

/// Desktop integration: tray, window behavior, owned-close (closing
/// the window quits the app). Runs only in the real app, never in
/// widget tests.
Future<void> _initDesktop(AppStore store) async {
  try {
    await windowManager.ensureInitialized();
    await windowManager.setTitle('Connective');
    await windowManager.setMinimumSize(const Size(900, 620));
    // Own the close gesture so closing the window (X button or the
    // taskbar entry's Close) runs the real shutdown path. Without
    // this, the window was destroyed while the tray kept the process
    // alive — a zombie with no way back.
    await windowManager.setPreventClose(true);
    // tray_manager needs .ico on Windows, .png elsewhere.
    await trayManager.setIcon(
        Platform.isWindows ? 'assets/tray.ico' : 'assets/tray.png');
    await trayManager.setToolTip('Connective');
    await trayManager.setContextMenu(Menu(items: [
      MenuItem(key: 'show', label: 'Show'),
      MenuItem(key: 'quit', label: 'Quit'),
    ]));
    launchAtStartup.setup(
      appName: 'connective',
      appPath: Platform.resolvedExecutable,
    );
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

class _ConnectiveAppState extends State<ConnectiveApp>
    with TrayListener, WindowListener {
  int _index = 0;
  bool _authDialogOpen = false;

  @override
  void initState() {
    super.initState();
    widget.store.quitApp = _quit;
    widget.store.addListener(_onStoreChanged);
    trayManager.addListener(this);
    windowManager.addListener(this);
  }

  @override
  void dispose() {
    widget.store.quitApp = null;
    widget.store.removeListener(_onStoreChanged);
    trayManager.removeListener(this);
    windowManager.removeListener(this);
    // NOTE: the store is injected (owned by main/test), never disposed here.
    super.dispose();
  }

  /// Shows the session sudo-password popup when the daemon reports a
  /// privileged operation is blocked on authentication. The popup
  /// re-asks on a wrong password; on success the pending connect is
  /// retried automatically.
  void _onStoreChanged() {
    if (!widget.store.authRequired || _authDialogOpen) return;
    _authDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _showAuthDialog();
      _authDialogOpen = false;
    });
  }

  Future<void> _showAuthDialog() async {
    final store = widget.store;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _AuthDialog(store: store),
    );
    if (ok == true) {
      // Password accepted and cached for the session: retry the
      // connect that asked for elevation.
      await store.toggleConnection();
    } else {
      store.dismissAuthPrompt();
    }
  }

  @override
  void onTrayIconMouseDown() => windowManager.show();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    if (menuItem.key == 'show') windowManager.show();
    if (menuItem.key == 'quit') _quit();
  }

  Future<void> _quit() async {
    await widget.launcher?.stopOwned();
    exit(0);
  }

  @override
  void onWindowClose() async {
    // Closing the window (X or the taskbar entry's Close) quits the
    // app fully: the owned backend is stopped, the VPN goes down with
    // it, and the process exits — no invisible zombie. Use the window's
    // minimize button to keep it running in the tray instead.
    await _quit();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardPage(store: widget.store),
      RoutingPage(store: widget.store),
      SettingsPage(store: widget.store),
      LogsPage(store: widget.store),
    ];
    return MaterialApp(
      title: 'Connective',
      theme: ConnectiveTheme.dark(),
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: AmbientBackground(
          child: Row(
            children: [
              _Sidebar(
                store: widget.store,
                index: _index,
                onSelect: (i) => setState(() => _index = i),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) {
                    final slide = Tween<Offset>(
                      begin: const Offset(0.018, 0),
                      end: Offset.zero,
                    ).animate(animation);
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(position: slide, child: child),
                    );
                  },
                  child: KeyedSubtree(
                    key: ValueKey(_index),
                    child: pages[_index],
                  ),
                ),
              ),
            ],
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
    return HoneyDialog(
      title: 'Administrator permission',
      subtitle: 'A one-time unlock for this session',
      icon: Icons.lock_open_rounded,
      width: 440,
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Unlock'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ConnectiveTheme.accent.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                  color: ConnectiveTheme.accent.withValues(alpha: 0.16)),
            ),
            child: const Text(
              'Connective needs administrator rights to manage the VPN '
              '(TUN device, firewall). Enter your user password — it is '
              'kept in memory for this session only and never stored.',
              style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: ConnectiveTheme.textSecondary),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            obscureText: _obscure,
            autofocus: true,
            enabled: !_busy,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Password',
              errorText: _error,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 18,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Native-feeling left navigation: warm glass rail, a sliding honey
/// selection, and a quiet live status at the foot.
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
    return Container(
      width: 236,
      decoration: const BoxDecoration(
        gradient: ConnectiveTheme.sidebarGradient,
        border: Border(
          right: BorderSide(color: ConnectiveTheme.borderSubtle),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 22, 18, 22),
            child: Row(
              children: [
                _BrandMark(),
                SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Connective',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: ConnectiveTheme.textPrimary,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'PRIVATE NETWORK',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                          color: ConnectiveTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(22, 4, 22, 8),
            child: Text(
              'WORKSPACE',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.7,
                color: ConnectiveTheme.textMuted,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: LayoutBuilder(builder: (context, box) {
              const itemH = 46.0;
              const gap = 5.0;
              const top = 4.0;
              return SizedBox(
                height: _labels.length * (itemH + gap) + top,
                child: Stack(
                  children: [
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      left: 0,
                      right: 0,
                      top: top + index * (itemH + gap),
                      height: itemH,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              ConnectiveTheme.accent.withValues(alpha: 0.18),
                              ConnectiveTheme.accent.withValues(alpha: 0.055),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: ConnectiveTheme.accent
                                .withValues(alpha: 0.26),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: ConnectiveTheme.accent
                                  .withValues(alpha: 0.06),
                              blurRadius: 22,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Column(
                      children: [
                        for (var i = 0; i < _labels.length; i++)
                          Padding(
                            padding: EdgeInsets.only(
                                top: i == 0 ? top : gap),
                            child: _SidebarItem(
                              label: _labels[i],
                              icon: _icons[i],
                              activeIcon: _iconsActive[i],
                              selected: i == index,
                              badge: i == 2 && store.updateAvailable,
                              onTap: () => onSelect(i),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ),
          const SizedBox(height: 18),
          const Padding(
            padding: EdgeInsets.fromLTRB(22, 0, 22, 8),
            child: Text(
              'SESSION',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.7,
                color: ConnectiveTheme.textMuted,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: ListenableBuilder(
              listenable: store,
              builder: (context, _) => _SidebarStatus(store: store),
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
            child: Row(
              children: [
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: store.backendAlive
                        ? ConnectiveTheme.success
                        : ConnectiveTheme.danger,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    store.backendAlive ? 'connectived' : 'daemon offline',
                    style: const TextStyle(
                      fontSize: 10,
                      letterSpacing: 0.2,
                      color: ConnectiveTheme.textMuted,
                    ),
                  ),
                ),
                const Text(
                  'v6',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: ConnectiveTheme.textMuted,
                  ),
                ),
              ],
            ),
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
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        gradient: ConnectiveTheme.honeyGradient,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: ConnectiveTheme.accent.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: const Icon(
        Icons.all_inclusive_rounded,
        size: 22,
        color: ConnectiveTheme.onAccent,
      ),
    );
  }
}

class _SidebarItem extends StatefulWidget {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final bool badge;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.badge,
    required this.onTap,
  });

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.selected;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: !active && _hover
                  ? ConnectiveTheme.surfaceElevated.withValues(alpha: 0.55)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Icon(
                    active ? widget.activeIcon : widget.icon,
                    key: ValueKey(active),
                    size: 18,
                    color: active
                        ? ConnectiveTheme.accent
                        : _hover
                            ? ConnectiveTheme.textPrimary
                            : ConnectiveTheme.textMuted,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 200),
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight:
                          active ? FontWeight.w600 : FontWeight.w500,
                      color: active
                          ? ConnectiveTheme.textPrimary
                          : _hover
                              ? ConnectiveTheme.textPrimary
                              : ConnectiveTheme.textSecondary,
                    ),
                    child: Text(widget.label),
                  ),
                ),
                if (widget.badge)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: ConnectiveTheme.accent,
                      shape: BoxShape.circle,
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

class _SidebarStatus extends StatefulWidget {
  final AppStore store;
  const _SidebarStatus({required this.store});

  @override
  State<_SidebarStatus> createState() => _SidebarStatusState();
}

class _SidebarStatusState extends State<_SidebarStatus>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.store.connectionState;
    final connected = ConnectionStates.isConnected(state);
    final busy = ConnectionStates.isBusy(state);
    final Color dot;
    if (connected) {
      dot = state == ConnectionStates.degraded
          ? ConnectiveTheme.warning
          : ConnectiveTheme.success;
    } else if (busy) {
      dot = ConnectiveTheme.accent;
    } else if (state == ConnectionStates.error) {
      dot = ConnectiveTheme.danger;
    } else {
      dot = ConnectiveTheme.textMuted;
    }
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            ConnectiveTheme.surfaceElevated.withValues(alpha: 0.85),
            ConnectiveTheme.surface.withValues(alpha: 0.65),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ConnectiveTheme.borderSubtle),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 10,
            height: 10,
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, child) => DecoratedBox(
                decoration: BoxDecoration(
                  color: dot.withValues(
                      alpha: connected ? 0.55 + _pulse.value * 0.45 : 1),
                  shape: BoxShape.circle,
                  boxShadow: connected
                      ? [
                          BoxShadow(
                            color: dot.withValues(alpha: 0.28),
                            blurRadius: 8 + _pulse.value * 5,
                        ),
                        ]
                      : null,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ConnectionStates.label(state),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ConnectiveTheme.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  connected ? 'Protected' : 'Not protected',
                  style: TextStyle(
                    fontSize: 10,
                    color: connected
                        ? ConnectiveTheme.success
                        : ConnectiveTheme.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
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
  State<ConnectiveAndroidApp> createState() =>
      _ConnectiveAndroidAppState();
}

class _ConnectiveAndroidAppState
    extends State<ConnectiveAndroidApp> with WidgetsBindingObserver {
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
      widget.debug.info(
          'Flutter', 'app paused (backgrounded; VPN keeps running)');
    }
  }

  void _openDebug() {
    widget.debug.info('Flutter', 'debug viewer opened');
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Debug Logs')),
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
    final ok = await showDialog<bool>(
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
      ),
      AndroidServersPage(store: widget.store),
      AndroidSubscriptionsPage(store: widget.store),
      AndroidSettingsPage(
          store: widget.store, bridge: widget.bridge),
      LogsPage(store: widget.store),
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
    return MaterialApp(
      title: 'Connective',
      theme: ConnectiveTheme.dark(),
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        appBar: AppBar(
          title: const Text('Connective Debug'),
          actions: [
            IconButton(
              tooltip: 'Debug logs',
              icon: const Icon(Icons.bug_report_outlined),
              onPressed: _openDebug,
            ),
            ListenableBuilder(
              listenable: widget.store,
              builder: (context, _) {
                final s = widget.store.connectionState;
                final connected =
                    ConnectionStates.isConnected(s);
                return Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: connected
                            ? ConnectiveTheme.success
                            : ConnectiveTheme.textMuted,
                        shape: BoxShape.circle,
                      ),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (v) {
                        if (v == 'close') _closeApp();
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'close',
                          child: Text(
                              'Close app (disconnects VPN)'),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ),
        body: SafeArea(child: pages[_index]),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _index,
          type: BottomNavigationBarType.fixed,
          onTap: (i) => setState(() => _index = i),
          items: [
            for (var i = 0; i < labels.length; i++)
              BottomNavigationBarItem(
                icon: Icon(icons[i]),
                label: labels[i],
              ),
          ],
        ),
      ),
    );
  }
}