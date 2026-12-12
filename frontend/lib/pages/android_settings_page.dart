import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/settings.dart';
import '../services/android_bridge.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/common.dart';

/// Android settings: Routing, DNS, Kill switch and Network (MTU).
/// Only settings the Android prototype implements are shown; desktop-only
/// paths (helper binaries, local proxy port, updater channel, theme choice)
/// stay absent rather than being faked.
class AndroidSettingsPage extends StatefulWidget {
  final AppStore store;
  final AndroidBridge bridge;

  const AndroidSettingsPage({
    super.key,
    required this.store,
    required this.bridge,
  });

  @override
  State<AndroidSettingsPage> createState() => _AndroidSettingsPageState();
}

class _AndroidSettingsPageState extends State<AndroidSettingsPage> {
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final s = store.settings;
        return ListView(
          key: const Key('android-settings-scroll'),
          padding: const EdgeInsets.all(ConnectiveTheme.pagePadding),
          children: [
            if (store.lastError != null) ...[
              ErrorBanner(
                message: store.lastError!,
                onDismiss: store.dismissError,
              ),
              const SizedBox(height: ConnectiveTheme.cardGap),
            ],
            const CSectionLabel(label: 'Routing'),
            RadioGroup<String>(
              groupValue: s.routingMode,
              onChanged: (v) {
                if (v == null) return;
                // Iran Direct bundles proxy-aware DNS (rendered as
                // the Iran DNS profile); see desktop live_state.
                store.updateSettings(s.copyWith(
                  routingMode: v,
                  dnsMode: v == 'iran-direct' ? 'proxy-aware' : s.dnsMode,
                ));
              },
              child: CGroup(
                children: [
                  _ChoiceRow(
                    value: 'global',
                    selected: s.routingMode == 'global',
                    title: 'Global',
                    description:
                        'Almost everything goes through the proxy',
                    onTap: () => store.updateSettings(
                        s.copyWith(routingMode: 'global')),
                  ),
                  _ChoiceRow(
                    value: 'rules',
                    selected: s.routingMode == 'rules',
                    title: 'Rules',
                    description:
                        'Bypass LAN/private, route the rest by rule',
                    onTap: () => store.updateSettings(
                        s.copyWith(routingMode: 'rules')),
                  ),
                  _ChoiceRow(
                    value: 'iran-direct',
                    selected: s.routingMode == 'iran-direct',
                    title: 'Iran Direct',
                    description:
                        'Iranian sites direct (Shecan DNS), rest via VPN',
                    onTap: () => store.updateSettings(s.copyWith(
                      routingMode: 'iran-direct',
                      dnsMode: 'proxy-aware',
                    )),
                  ),
                ],
              ),
            ),
            const CSectionLabel(label: 'DNS'),
            RadioGroup<String>(
              groupValue: s.dnsMode,
              onChanged: (v) {
                if (v == null) return;
                store.updateSettings(s.copyWith(dnsMode: v));
              },
              child: CGroup(
                children: [
                  _ChoiceRow(
                    value: 'proxy-aware',
                    selected: s.dnsMode == 'proxy-aware',
                    title: 'Proxy-aware',
                    description:
                        'Lookups go through the tunnel (anti-leak)',
                    onTap: () => store.updateSettings(
                        s.copyWith(dnsMode: 'proxy-aware')),
                  ),
                  _ChoiceRow(
                    value: 'system',
                    selected: s.dnsMode == 'system',
                    title: 'System',
                    description: 'Use the network resolver directly',
                    onTap: () => store.updateSettings(
                        s.copyWith(dnsMode: 'system')),
                  ),
                ],
              ),
            ),
            const CSectionLabel(label: 'Kill switch'),
            _KillSwitchCard(
              store: store,
              bridge: widget.bridge,
            ),
            const CSectionLabel(label: 'Split tunneling'),
            _SplitCard(
              store: store,
              bridge: widget.bridge,
            ),
            const CSectionLabel(label: 'Network'),
            _MtuCard(
              value: s.mtu,
              onSave: (v) => store.updateSettings(
                  store.settings.copyWith(mtu: v)),
            ),
          ],
        );
      },
    );
  }
}

/// Radio row: radio on the left, title (body w600) over description
/// (caption), inside a grouped card. The selected radio is accent via the
/// theme.
class _ChoiceRow extends StatelessWidget {
  final String value;
  final bool selected;
  final String title;
  final String description;
  final VoidCallback onTap;

  const _ChoiceRow({
    required this.value,
    required this.selected,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: ConnectiveTheme.rowPadH,
            vertical: ConnectiveTheme.rowPadV,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IgnorePointer(
                child: Radio<String>(value: value),
              ),
              const SizedBox(width: ConnectiveTheme.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: t.bodyStrong),
                    const SizedBox(height: ConnectiveTheme.s4),
                    Text(description, style: t.caption),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dart mirror of the Go engine's apps.NormalizePackageName (the
/// authority for settings.update on Android): lowercase, at least
/// one dot, segments start with a letter and otherwise contain
/// [a-z0-9_], total length capped at 255.
String? normalizeAndroidPackage(String raw) {
  final s = raw.trim().toLowerCase();
  if (s.isEmpty || s.length > 255 || !s.contains('.')) return null;
  if (s.startsWith('.') || s.endsWith('.') || s.contains('..')) return null;
  for (final seg in s.split('.')) {
    if (seg.isEmpty || seg.length > 63) return null;
    for (var i = 0; i < seg.length; i++) {
      final c = seg.codeUnitAt(i);
      final letter = c >= 0x61 && c <= 0x7a;
      final digit = c >= 0x30 && c <= 0x39;
      if (!(letter || c == 0x5f || (digit && i > 0))) return null;
    }
  }
  return s;
}

/// Split tunneling (per-app VPN membership), parity with the desktop
/// Routing page: Off / Bypass listed apps / Only listed apps. The
/// engine enforces membership natively via VpnService.Builder
/// addAllowed/DisallowedApplication (never process_name rules);
/// selections persist in settings.splitApps as package names.
class _SplitCard extends StatefulWidget {
  final AppStore store;
  final AndroidBridge bridge;

  const _SplitCard({required this.store, required this.bridge});

  @override
  State<_SplitCard> createState() => _SplitCardState();
}

class _SplitCardState extends State<_SplitCard> {
  static const double _listMaxHeight = 320;

  final TextEditingController _addCtrl = TextEditingController();
  final TextEditingController _filterCtrl = TextEditingController();
  String _filter = '';
  String? _addError;
  List<Map<String, dynamic>> _apps = const [];
  bool _loading = false;
  // Label/icon info for configured packages missing from the
  // launchable-apps query (filled via bridge.appInfo), plus a
  // decoded-icon cache so rows don't re-decode base64 per build.
  final Map<String, Map<String, dynamic>> _extraInfo = {};
  final Map<String, Uint8List> _iconCache = {};

  @override
  void initState() {
    super.initState();
    _loadApps();
  }

  @override
  void dispose() {
    _addCtrl.dispose();
    _filterCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadApps() async {
    setState(() => _loading = true);
    List<Map<String, dynamic>> apps = const [];
    try {
      apps = await widget.bridge.installedApps();
    } catch (_) {
      apps = const [];
    }
    if (!mounted) return;
    setState(() {
      _apps = apps;
      _loading = false;
    });
    // Friendly label/icon for configured packages the launchable
    // query did not return (e.g. manually added ones).
    final installedIds = {
      for (final a in apps) (a['packageName'] as String?) ?? ''
    };
    final extras = widget.store.settings.splitApps
        .where((p) => !installedIds.contains(p))
        .toList();
    for (final pkg in extras) {
      await _loadExtra(pkg);
    }
  }

  Future<void> _loadExtra(String pkg) async {
    if (_extraInfo.containsKey(pkg)) return;
    Map<String, dynamic>? info;
    try {
      info = await widget.bridge.appInfo(pkg);
    } catch (_) {
      info = null;
    }
    if (!mounted || info == null) return;
    final resolved = info;
    setState(() => _extraInfo[pkg] = resolved);
  }

  void _add(AppStore store) {
    final raw = _addCtrl.text.trim();
    if (raw.isEmpty) return;
    final id = normalizeAndroidPackage(raw);
    if (id == null) {
      setState(() => _addError =
          'Enter an Android package name like "org.mozilla.firefox".');
      return;
    }
    setState(() => _addError = null);
    store.addSplitApp(id);
    _addCtrl.clear();
    _loadExtra(id);
  }

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final store = widget.store;
    final s = store.settings;
    final mode = s.splitMode;
    final configured = s.splitApps.toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RadioGroup<String>(
          groupValue: mode,
          onChanged: (v) {
            if (v == null) return;
            store.setSplitMode(v);
          },
          child: CGroup(
            children: [
              _ChoiceRow(
                value: 'off',
                selected: mode == 'off',
                title: 'Off',
                description: 'Everything follows the routing mode above',
                onTap: () => store.setSplitMode('off'),
              ),
              _ChoiceRow(
                value: 'bypass',
                selected: mode == 'bypass',
                title: 'Bypass VPN for these apps',
                description: 'Listed apps connect directly, rest uses the VPN',
                onTap: () => store.setSplitMode('bypass'),
              ),
              _ChoiceRow(
                value: 'only',
                selected: mode == 'only',
                title: 'Only these apps use VPN',
                description: 'Listed apps use the VPN, rest connects directly',
                onTap: () => store.setSplitMode('only'),
              ),
            ],
          ),
        ),
        if (mode != 'off') ...[
          const SizedBox(height: ConnectiveTheme.cardGap),
          Container(
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(ConnectiveTheme.radiusCard),
              border: Border.all(
                color: t.hairline,
                width: ConnectiveTheme.borderWidth,
              ),
            ),
            padding: const EdgeInsets.all(ConnectiveTheme.cardPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: CSearchField(
                        key: const Key('android-split-add-field'),
                        controller: _addCtrl,
                        hint: 'Add by package name (e.g. org.mozilla.firefox)',
                        prefixIcon: Icons.add_rounded,
                        onChanged: (_) {
                          if (_addError != null) {
                            setState(() => _addError = null);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: ConnectiveTheme.s8),
                    TextButton(
                      key: const Key('android-split-add-button'),
                      onPressed: () => _add(store),
                      child: const Text('Add'),
                    ),
                  ],
                ),
                if (_addError != null) ...[
                  const SizedBox(height: ConnectiveTheme.s4),
                  Text(_addError!, style: t.caption.copyWith(color: t.danger)),
                ],
                const SizedBox(height: ConnectiveTheme.s12),
                CSearchField(
                  key: const Key('android-split-filter-field'),
                  controller: _filterCtrl,
                  hint: 'Filter apps…',
                  prefixIcon: Icons.search_rounded,
                  onChanged: (v) =>
                      setState(() => _filter = v.trim().toLowerCase()),
                ),
                const SizedBox(height: ConnectiveTheme.s8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _loading ? 'Loading apps…' : 'Installed apps',
                        style: t.caption.copyWith(color: t.textSecondary),
                      ),
                    ),
                    TextButton(
                      onPressed: _loading ? null : _loadApps,
                      child: const Text('Refresh'),
                    ),
                  ],
                ),
                const SizedBox(height: ConnectiveTheme.s4),
                _appList(t, store, configured),
                const SizedBox(height: ConnectiveTheme.s8),
                Text(
                  s.killSwitch
                      ? 'Split tunneling can\'t be combined with the kill '
                          'switch — turn it off first. Changes apply on '
                          'the next connect.'
                      : 'Changes apply on the next connect.',
                  style: t.caption.copyWith(color: t.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// Decoded icon bytes for a package, or null (generic glyph).
  Uint8List? _iconBytes(String pkg, String? iconB64) {
    if (iconB64 == null || iconB64.isEmpty) return null;
    final cached = _iconCache[pkg];
    if (cached != null) return cached;
    try {
      final bytes = base64Decode(iconB64);
      _iconCache[pkg] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Widget _appList(ConnectiveTheme t, AppStore store, Set<String> configured) {
    // Installed apps (alphabetical by label), then configured
    // packages that are not installed/launchable (still removable,
    // with label/icon resolved via bridge.appInfo when possible).
    // Rows are (packageName, label, iconBase64?): beginners see the
    // app's own name and icon first, package string only as caption.
    final installed = [
      for (final a in _apps)
        if ((a['packageName'] as String?)?.isNotEmpty ?? false)
          (
            a['packageName'] as String,
            (a['label'] as String?)?.trim().isNotEmpty == true
                ? a['label'] as String
                : a['packageName'] as String,
            a['icon'] as String?,
          ),
    ]..sort((x, y) => x.$2.toLowerCase().compareTo(y.$2.toLowerCase()));
    final installedIds = installed.map((e) => e.$1).toSet();
    final extra = configured.where((p) => !installedIds.contains(p)).toList()
      ..sort();
    bool matches(String pkg, String label) =>
        _filter.isEmpty ||
        pkg.toLowerCase().contains(_filter) ||
        label.toLowerCase().contains(_filter);
    final rows = <(String, String, String?)>[
      for (final e in installed)
        if (matches(e.$1, e.$2)) e,
      for (final p in extra)
        if (matches(p, (_extraInfo[p]?['label'] as String?) ?? p))
          (
            p,
            (_extraInfo[p]?['label'] as String?)?.trim().isNotEmpty == true
                ? _extraInfo[p]!['label'] as String
                : p,
            _extraInfo[p]?['icon'] as String?,
          ),
    ];
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: ConnectiveTheme.s12),
        child: Center(
          child: Text(
            _loading
                ? 'Loading apps…'
                : _filter.isNotEmpty
                    ? 'No apps match your filter.'
                    : 'No apps found. Add one by package name above.',
            textAlign: TextAlign.center,
            style: t.caption.copyWith(color: t.textSecondary),
          ),
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: _listMaxHeight),
      child: ListView.builder(
        key: const Key('android-split-app-list'),
        shrinkWrap: true,
        primary: false,
        padding: EdgeInsets.zero,
        itemCount: rows.length,
        itemBuilder: (context, i) {
          final (pkg, label, iconB64) = rows[i];
          final selected = configured.contains(pkg);
          final iconBytes = _iconBytes(pkg, iconB64);
          return InkWell(
            key: ValueKey('android-split-app-$pkg'),
            onTap: () => store.setSplitAppSelected(pkg, !selected),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: ConnectiveTheme.s8,
                horizontal: ConnectiveTheme.s4,
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: ConnectiveTheme.iconSize + ConnectiveTheme.s16,
                    height: ConnectiveTheme.iconSize + ConnectiveTheme.s16,
                    child: iconBytes != null
                        ? ClipRRect(
                            borderRadius:
                                BorderRadius.circular(ConnectiveTheme.rSm),
                            child: Image.memory(iconBytes, fit: BoxFit.cover),
                          )
                        : Icon(
                            Icons.apps_rounded,
                            size: ConnectiveTheme.iconSize,
                            color: t.textSecondary,
                          ),
                  ),
                  const SizedBox(width: ConnectiveTheme.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.body),
                        if (label != pkg) ...[
                          const SizedBox(height: ConnectiveTheme.s4),
                          Text(pkg,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.caption),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: ConnectiveTheme.s8),
                  Icon(
                    selected
                        ? Icons.check_box_rounded
                        : Icons.check_box_outline_blank_rounded,
                    color: selected ? t.accent : t.textSecondary,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _KillSwitchCard extends StatelessWidget {
  final AppStore store;
  final AndroidBridge bridge;

  const _KillSwitchCard({required this.store, required this.bridge});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final s = store.settings;
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(ConnectiveTheme.radiusCard),
        border: Border.all(
          color: t.hairline,
          width: ConnectiveTheme.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ConnectiveTheme.rowPadH,
              vertical: ConnectiveTheme.rowPadV,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Reconnect on drop', style: t.bodyStrong),
                      const SizedBox(height: ConnectiveTheme.s4),
                      Text(
                        'Never leave the tunnel silently down after an '
                        'unexpected drop',
                        style: t.caption,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: ConnectiveTheme.s12),
                Switch(
                  value: s.killSwitch,
                  onChanged: (v) => store.updateSettings(
                      s.copyWith(killSwitch: v)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ConnectiveTheme.rowPadH,
            ),
            child: Container(
              height: ConnectiveTheme.borderWidth,
              color: t.hairline,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              ConnectiveTheme.rowPadH,
              ConnectiveTheme.s12,
              ConnectiveTheme.rowPadH,
              ConnectiveTheme.s12,
            ),
            child: Text(
              "While connected, no app can bypass the VPN. Blocking "
              "connections without VPN is an Android setting; Connective "
              "can't enable it.",
              style: t.caption,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              ConnectiveTheme.rowPadH,
              0,
              ConnectiveTheme.rowPadH,
              ConnectiveTheme.rowPadV,
            ),
            child: SizedBox(
              width: double.infinity,
              height: ConnectiveTheme.controlHeight,
              child: OutlinedButton(
                key: const Key('android-open-vpn-settings'),
                onPressed: () => bridge.openVpnSettings(),
                child: const Text('Open Android VPN settings'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// MTU row with digits-only input, range validation and revert-on-blur.
class _MtuCard extends StatefulWidget {
  final int value;
  final ValueChanged<int> onSave;

  const _MtuCard({required this.value, required this.onSave});

  @override
  State<_MtuCard> createState() => _MtuCardState();
}

class _MtuCardState extends State<_MtuCard> {
  late final TextEditingController _controller;
  late final FocusNode _focus;
  late int _lastValid;
  bool _invalid = false;

  @override
  void initState() {
    super.initState();
    _lastValid = widget.value.clamp(AppSettings.mtuMin, AppSettings.mtuMax);
    _controller = TextEditingController(text: '$_lastValid');
    _focus = FocusNode()..addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant _MtuCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && widget.value != _lastValid) {
      _lastValid =
          widget.value.clamp(AppSettings.mtuMin, AppSettings.mtuMax);
      _controller.text = '$_lastValid';
      _invalid = false;
    }
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocusChanged)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (_focus.hasFocus) return;
    final parsed = int.tryParse(_controller.text);
    if (parsed == null || !_inRange(parsed)) {
      _controller.text = '$_lastValid';
      setState(() => _invalid = false);
    }
  }

  static bool _inRange(int v) =>
      v >= AppSettings.mtuMin && v <= AppSettings.mtuMax;

  void _onChanged(String raw) {
    final parsed = int.tryParse(raw);
    final valid = parsed != null && _inRange(parsed);
    setState(() => _invalid = !valid);
    if (valid && parsed != _lastValid) {
      _lastValid = parsed;
      widget.onSave(parsed);
    }
  }

  void _reset() {
    _controller.text = '${AppSettings.mtuDefault}';
    setState(() => _invalid = false);
    _lastValid = AppSettings.mtuDefault;
    widget.onSave(AppSettings.mtuDefault);
  }

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final radius = BorderRadius.circular(ConnectiveTheme.radiusButton);
    final border = OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(
        color: _invalid ? t.danger : t.hairline,
        width: ConnectiveTheme.borderWidth,
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(ConnectiveTheme.radiusCard),
        border: Border.all(
          color: t.hairline,
          width: ConnectiveTheme.borderWidth,
        ),
      ),
      padding: const EdgeInsets.all(ConnectiveTheme.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('MTU', style: t.bodyStrong),
                    const SizedBox(height: ConnectiveTheme.s4),
                    Text(
                      '1280–9000 · default 9000',
                      style: t.caption,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: ConnectiveTheme.s12),
              SizedBox(
                width: ConnectiveTheme.mtuFieldWidth,
                height: ConnectiveTheme.controlHeight,
                child: TextField(
                  key: const Key('android-mtu-field'),
                  controller: _controller,
                  focusNode: _focus,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.end,
                  textAlignVertical: TextAlignVertical.center,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  onChanged: _onChanged,
                  style: t.monoCaption.copyWith(color: t.textPrimary),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: t.surface,
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: ConnectiveTheme.s12,
                      vertical: ConnectiveTheme.s8,
                    ),
                    border: border,
                    enabledBorder: border,
                    focusedBorder: OutlineInputBorder(
                      borderRadius: radius,
                      borderSide: BorderSide(
                        color: _invalid ? t.danger : t.accent,
                        width: ConnectiveTheme.borderWidth,
                      ),
                    ),
                    errorBorder: border,
                    focusedErrorBorder: border,
                  ),
                ),
              ),
            ],
          ),
          if (_invalid) ...[
            const SizedBox(height: ConnectiveTheme.s4),
            Text(
              'Enter a value from 1280 to 9000',
              style: t.caption.copyWith(color: t.danger),
            ),
          ],
          if (_lastValid != AppSettings.mtuDefault)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('android-mtu-reset'),
                onPressed: _reset,
                child: const Text('Reset to default'),
              ),
            ),
        ],
      ),
    );
  }
}
