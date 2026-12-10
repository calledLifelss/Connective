import 'package:flutter/material.dart';

import '../models/running_app.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/common.dart';

/// Routing + TUN + DNS + kill-switch + per-app split tunneling
/// (§9, §10). Every control maps to a real backend setting; applied on
/// change. Split-tunnel app rules render into the sing-box config on the
/// next connect; the picker lists currently-running apps first.
class RoutingPage extends StatefulWidget {
  final AppStore store;

  const RoutingPage({super.key, required this.store});

  @override
  State<RoutingPage> createState() => _RoutingPageState();
}

// Page framing (840 column, 24px padding, title) lives in
// [CPageScaffold]; only component-local metrics remain below.

const double _appListMaxHeight = 320;
const double _appRowHeight = 48;
const double _checkboxSize = 18;
const double _checkboxRadius = 5;
const double _checkboxBorder = 1.5;
const double _checkboxTick = 13;

const double _disabledOpacity = 0.55;

class _RoutingPageState extends State<RoutingPage> {
  final _addCtrl = TextEditingController();
  final _filterCtrl = TextEditingController();
  String _filter = '';
  String? _addError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.store.runningApps.isEmpty &&
          !widget.store.runningAppsLoading) {
        widget.store.refreshRunningApps();
      }
    });
  }

  @override
  void dispose() {
    _addCtrl.dispose();
    _filterCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final s = store.settings;
        final t = ConnectiveTheme.of(context);
        return CPageScaffold(
          title: 'Routing',
          child: ListView(
            key: const PageStorageKey<String>('routing-scroll'),
            padding: const EdgeInsets.only(bottom: ConnectiveTheme.s32),
            children: [
              if (store.lastError != null) _errorBanner(t, store),
              _section(
                context,
                'Routing mode',
                [
                  _choice(
                    icon: Icons.public_rounded,
                    title: 'Global',
                    caption: 'Almost everything goes through the proxy',
                    selected: s.routingMode == 'global',
                    onTap: () =>
                        store.updateSettings(s.copyWith(routingMode: 'global')),
                  ),
                  _choice(
                    icon: Icons.account_tree_outlined,
                    title: 'Rules',
                    caption: 'Bypass LAN/private, route the rest by rule',
                    selected: s.routingMode == 'rules',
                    onTap: () =>
                        store.updateSettings(s.copyWith(routingMode: 'rules')),
                  ),
                ],
              ),
              _section(
                context,
                'TUN',
                [
                  CRow(
                    icon: Icons.shield_outlined,
                    title: 'Enable TUN',
                    caption:
                        'Capture device traffic (needs elevation on connect)',
                    onTap: () => store
                        .updateSettings(s.copyWith(tunEnabled: !s.tunEnabled)),
                    trailing: CSwitch(
                      value: s.tunEnabled,
                      onChanged: (v) =>
                          store.updateSettings(s.copyWith(tunEnabled: v)),
                    ),
                  ),
                  IgnorePointer(
                    ignoring: !s.tunEnabled,
                    child: Opacity(
                      opacity: s.tunEnabled ? 1 : _disabledOpacity,
                      child: CRow(
                        icon: Icons.straighten_rounded,
                        title: 'Interface MTU',
                        caption: 'Lower it if large packets misbehave',
                        trailing: SizedBox(
                          width: ConnectiveTheme.numericFieldWidth,
                          child: CCompactField(
                            initialValue: '${s.mtu}',
                            fieldKey: ValueKey(s.mtu),
                            enabled: s.tunEnabled,
                            textAlign: TextAlign.end,
                            keyboardType: TextInputType.number,
                            onSubmitted: (v) {
                              final mtu = int.tryParse(v) ?? s.mtu;
                              store.updateSettings(s.copyWith(mtu: mtu));
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              _section(
                context,
                'DNS',
                [
                  _choice(
                    icon: Icons.travel_explore_rounded,
                    title: 'Proxy-aware',
                    caption: 'DNS through the proxy (anti-leak)',
                    selected: s.dnsMode == 'proxy-aware',
                    onTap: () => store
                        .updateSettings(s.copyWith(dnsMode: 'proxy-aware')),
                  ),
                  _choice(
                    icon: Icons.computer_rounded,
                    title: 'System',
                    caption: 'Leave the OS resolver alone',
                    selected: s.dnsMode == 'system',
                    onTap: () =>
                        store.updateSettings(s.copyWith(dnsMode: 'system')),
                  ),
                ],
              ),
              _section(
                context,
                'Kill switch',
                [
                  CRow(
                    icon: Icons.block_rounded,
                    title: 'Kill switch',
                    caption: 'Blocks all traffic if the tunnel drops',
                    onTap: () => store
                        .updateSettings(s.copyWith(killSwitch: !s.killSwitch)),
                    trailing: CSwitch(
                      value: s.killSwitch,
                      onChanged: (v) =>
                          store.updateSettings(s.copyWith(killSwitch: v)),
                    ),
                  ),
                ],
              ),
              _section(
                context,
                'Split tunneling',
                [
                  _choice(
                    icon: Icons.layers_clear_outlined,
                    title: 'Off',
                    caption: 'Everything follows the routing mode above',
                    selected: s.splitMode == 'off',
                    onTap: () => store.setSplitMode('off'),
                  ),
                  _choice(
                    icon: Icons.call_split_rounded,
                    title: 'Bypass VPN for these apps',
                    caption: 'Listed apps connect directly, rest uses the VPN',
                    selected: s.splitMode == 'bypass',
                    onTap: () => store.setSplitMode('bypass'),
                  ),
                  _choice(
                    icon: Icons.filter_alt_outlined,
                    title: 'Only these apps use VPN',
                    caption: 'Listed apps use the VPN, rest connects directly',
                    selected: s.splitMode == 'only',
                    onTap: () => store.setSplitMode('only'),
                  ),
                  if (s.splitMode != 'off')
                    CExpandIn(child: _splitPicker(t, store)),
                ],
              ),
              _constrained(
                Padding(
                  padding: const EdgeInsets.only(top: ConnectiveTheme.s24),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: ConnectiveTheme.s16,
                        color: t.textSecondary,
                      ),
                      const SizedBox(width: ConnectiveTheme.s8),
                      Expanded(
                        child: Text(
                          'Routing, TUN, kill-switch and split-tunnel changes apply on the next connect. Per-app rules need TUN enabled.',
                          style: t.caption,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Full-width inside the scaffold column (centering/max-width are
  /// owned by [CPageScaffold], not repeated per section).
  Widget _constrained(Widget child) {
    return SizedBox(width: double.infinity, child: child);
  }

  Widget _section(BuildContext context, String label, List<Widget> rows) {
    final t = ConnectiveTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: ConnectiveTheme.s24),
      child: _constrained(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: t.sectionLabel),
            const SizedBox(height: ConnectiveTheme.s8),
            CGroup(children: rows),
          ],
        ),
      ),
    );
  }

  /// A radio-group row: icon, title + caption, and the radio on the right.
  /// Selection state and the tap action come from the existing settings.
  Widget _choice({
    required IconData icon,
    required String title,
    required String caption,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return CRow(
      icon: icon,
      title: title,
      caption: caption,
      selected: selected,
      onTap: onTap,
      trailing: _RadioMark(selected: selected),
    );
  }

  Widget _errorBanner(ConnectiveTheme t, AppStore store) {
    return _constrained(
      Padding(
        padding: const EdgeInsets.only(top: ConnectiveTheme.s16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            ConnectiveTheme.s12,
            ConnectiveTheme.s8,
            ConnectiveTheme.s8,
            ConnectiveTheme.s8,
          ),
          decoration: BoxDecoration(
            color: t.dangerTint,
            borderRadius: BorderRadius.circular(ConnectiveTheme.rMd),
            border: Border.all(
              color: t.danger.withValues(alpha: 0.32),
              width: ConnectiveTheme.borderWidth,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: ConnectiveTheme.s16,
                color: t.danger,
              ),
              const SizedBox(width: ConnectiveTheme.s8),
              Expanded(
                child: Text(
                  store.lastError!,
                  style: t.body.copyWith(color: t.textPrimary),
                ),
              ),
              CIconButton(
                icon: Icons.close,
                tooltip: 'Dismiss',
                onPressed: store.dismissError,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _splitPicker(ConnectiveTheme t, AppStore store) {
    final rows = _visibleRows(store);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ConnectiveTheme.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ConnectiveTheme.s16,
            ),
            child: Row(
              children: [
                Expanded(
                  child: CField(
                    key: const Key('split-app-add-field'),
                    controller: _addCtrl,
                    hint: 'Add app by exe name (e.g. firefox)',
                    errorText: _addError,
                    onChanged: (_) {
                      if (_addError != null) {
                        setState(() => _addError = null);
                      }
                    },
                    onSubmitted: (_) => _add(store),
                  ),
                ),
                const SizedBox(width: ConnectiveTheme.s8),
                CButton(
                  key: const Key('split-app-add-button'),
                  label: 'Add',
                  variant: CButtonVariant.text,
                  onPressed: () => _add(store),
                ),
              ],
            ),
          ),
          const SizedBox(height: ConnectiveTheme.s8),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ConnectiveTheme.s16,
            ),
            child: CField(
              controller: _filterCtrl,
              hint: 'Filter apps…',
              leadingIcon: Icons.search_rounded,
              onChanged: (v) =>
                  setState(() => _filter = v.trim().toLowerCase()),
            ),
          ),
          const SizedBox(height: ConnectiveTheme.s8),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ConnectiveTheme.s16,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.monitor_heart_outlined,
                  size: ConnectiveTheme.s14,
                  color: t.textTertiary,
                ),
                const SizedBox(width: ConnectiveTheme.s8),
                Text(
                  'Running apps appear first',
                  style: t.caption.copyWith(color: t.textTertiary),
                ),
                const Spacer(),
                if (store.runningAppsLoading)
                  SizedBox(
                    width: ConnectiveTheme.s14,
                    height: ConnectiveTheme.s14,
                    child: CircularProgressIndicator(
                      strokeWidth: ConnectiveTheme.strokeThick,
                      color: t.textTertiary,
                    ),
                  )
                else
                  CButton(
                    label: 'Refresh',
                    variant: CButtonVariant.text,
                    onPressed: store.refreshRunningApps,
                  ),
              ],
            ),
          ),
          const SizedBox(height: ConnectiveTheme.s8),
          AnimatedSwitcher(
            duration:
                ConnectiveMotion.dur(context, ConnectiveMotion.filterSwitch),
            switchInCurve: ConnectiveMotion.standard,
            switchOutCurve: ConnectiveMotion.standard,
            child: rows.isEmpty
                ? Padding(
                    key: ValueKey('split-empty-$_filter'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: ConnectiveTheme.s16,
                      vertical: ConnectiveTheme.s12,
                    ),
                    child: Center(
                      child: Text(
                        _filter.isNotEmpty
                            ? 'No apps match your filter.'
                            : 'No running apps found.',
                        textAlign: TextAlign.center,
                        style: t.caption.copyWith(color: t.textSecondary),
                      ),
                    ),
                  )
                : ConstrainedBox(
                    key: ValueKey('split-list-$_filter'),
                    constraints:
                        const BoxConstraints(maxHeight: _appListMaxHeight),
                    child: ListView.builder(
                      shrinkWrap: true,
                      primary: false,
                      padding: EdgeInsets.zero,
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        return _AppRow(
                          key: ValueKey('split-app-${row.id}'),
                          row: row,
                          onToggle: () =>
                              store.setSplitAppSelected(row.id, !row.selected),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  void _add(AppStore store) {
    final raw = _addCtrl.text.trim();
    if (raw.isEmpty) return;
    // Validate client-side with the same rules as the daemon
    // (apps.NormalizeAppID) so bad input gets an inline error instead of
    // a bounced settings.update (B15).
    final id = normalizeSplitAppId(raw);
    if (id == null) {
      setState(() => _addError = 'Enter an executable name like "firefox" '
          '(letters, digits, . _ - +).');
      return;
    }
    setState(() => _addError = null);
    store.addSplitApp(id);
    _addCtrl.clear();
  }

  List<SplitAppRow> _visibleRows(AppStore store) {
    final rows = store.splitAppRows();
    if (_filter.isEmpty) return rows;
    return rows
        .where((r) =>
            r.name.toLowerCase().contains(_filter) ||
            r.id.toLowerCase().contains(_filter))
        .toList();
  }
}

class _RadioMark extends StatelessWidget {
  final bool selected;

  const _RadioMark({required this.selected});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return AnimatedContainer(
      duration: ConnectiveMotion.dur(context, ConnectiveMotion.selection),
      curve: ConnectiveMotion.standard,
      width: ConnectiveTheme.radioSize,
      height: ConnectiveTheme.radioSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: ConnectiveTheme.transparent,
        border: Border.all(
          color: selected ? t.accent : t.border,
          width: ConnectiveTheme.strokeHairline,
        ),
      ),
      child: AnimatedOpacity(
        opacity: selected ? 1 : 0,
        duration: ConnectiveMotion.dur(context, ConnectiveMotion.radio),
        curve: ConnectiveMotion.standard,
        child: Container(
          width: ConnectiveTheme.radioDot,
          height: ConnectiveTheme.radioDot,
          decoration: BoxDecoration(
            color: t.accent,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

class _AppRow extends StatefulWidget {
  final SplitAppRow row;
  final VoidCallback onToggle;

  const _AppRow({super.key, required this.row, required this.onToggle});

  @override
  State<_AppRow> createState() => _AppRowState();
}

class _AppRowState extends State<_AppRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final row = widget.row;
    final caption = row.running
        ? 'Running${row.count > 1 ? ' ×${row.count}' : ''} · ${row.id}'
        : 'Not running · ${row.id}';

    return CFocusRing(
      radius: ConnectiveTheme.rSm,
      onActivate: widget.onToggle,
      child: Semantics(
        checked: row.selected,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onToggle,
            child: AnimatedContainer(
              duration: ConnectiveMotion.dur(context, ConnectiveMotion.hover),
              curve: ConnectiveMotion.standard,
              height: _appRowHeight,
              padding: const EdgeInsets.symmetric(
                horizontal: ConnectiveTheme.s16,
              ),
              color: _hover ? t.surfaceHover : ConnectiveTheme.transparent,
              child: Row(
                children: [
                  _CheckBox(checked: row.selected),
                  const SizedBox(width: ConnectiveTheme.s12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.rowTitle,
                        ),
                        const SizedBox(height: ConnectiveTheme.s2),
                        Text(
                          caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.caption.copyWith(color: t.textTertiary),
                        ),
                      ],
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

class _CheckBox extends StatelessWidget {
  final bool checked;

  const _CheckBox({required this.checked});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return AnimatedContainer(
      duration: ConnectiveMotion.dur(context, ConnectiveMotion.checkbox),
      curve: ConnectiveMotion.standard,
      width: _checkboxSize,
      height: _checkboxSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: checked ? t.accent : ConnectiveTheme.transparent,
        borderRadius: BorderRadius.circular(_checkboxRadius),
        border: Border.all(
          color: checked ? t.accent : t.border,
          width: _checkboxBorder,
        ),
      ),
      child: AnimatedOpacity(
        opacity: checked ? 1 : 0,
        duration: ConnectiveMotion.dur(context, ConnectiveMotion.checkbox),
        curve: ConnectiveMotion.standard,
        child: Icon(
          Icons.check_rounded,
          size: _checkboxTick,
          color: t.onAccent,
        ),
      ),
    );
  }
}
