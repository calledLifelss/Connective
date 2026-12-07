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
                store.updateSettings(s.copyWith(routingMode: v));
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
