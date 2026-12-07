import 'package:flutter/material.dart';

import '../models/settings.dart';
import '../models/update.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/common.dart';

/// Preferences: connection, auto-server behaviour, appearance, updates,
/// notifications and advanced paths. Every control maps to the existing
/// settings/update backend logic; this screen only restyles it.
class SettingsPage extends StatelessWidget {
  final AppStore store;

  const SettingsPage({super.key, required this.store});

  static const double _pageMaxWidth = 840;
  static const double _pagePadH = 24;
  static const double _pagePadTop = 20;
  static const double _pagePadBottom = 32;
  static const double _sectionGap = 24;
  static const double _labelGap = 8;

  static const double _numberFieldWidth = 96;
  static const double _pathFieldWidth = 280;
  static const double _fieldHeight = 36;
  static const double _fieldPadH = 12;

  static const double _tileWidth = 132;
  static const double _tileHeight = 84;
  static const double _tileGap = 16;
  static const double _tileBorder = 1;
  static const double _tileBorderSelected = 2;

  static const double _updateCheckIcon = 14;
  static const double _tinySpinner = 14;
  static const double _noticeIcon = 16;
  static const double _pathButtonGap = 8;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store.settings;
        final t = ConnectiveTheme.of(context);
        return ListView(
          key: const Key('settings-scroll'),
          padding: const EdgeInsets.fromLTRB(
            _pagePadH,
            _pagePadTop,
            _pagePadH,
            _pagePadBottom,
          ),
          children: [
            _frame(Text('Preferences', style: t.pageTitle)),
            if (store.lastError != null) _errorNotice(t),
            _section(context, 'Connection', [
              _switchRow(
                icon: Icons.power_settings_new_rounded,
                title: 'Auto-connect on startup',
                value: s.autoConnect,
                onChanged: (v) =>
                    store.updateSettings(s.copyWith(autoConnect: v)),
              ),
              _switchRow(
                icon: Icons.sync_rounded,
                title: 'Update subscriptions on startup',
                value: s.updateOnStart,
                onChanged: (v) =>
                    store.updateSettings(s.copyWith(updateOnStart: v)),
              ),
              _numberRow(
                icon: Icons.lan_outlined,
                title: 'Local proxy port',
                caption: 'Mixed SOCKS5+HTTP inbound',
                fieldKey: ValueKey(s.mixedPort),
                value: '${s.mixedPort}',
                onSubmitted: (v) => store.updateSettings(
                    s.copyWith(mixedPort: int.tryParse(v) ?? s.mixedPort)),
              ),
            ]),
            _section(context, 'Auto server', [
              _numberRow(
                icon: Icons.monitor_heart_outlined,
                title: 'Health check interval',
                caption: 'Seconds between path probes',
                fieldKey: ValueKey(s.healthIntervalSec),
                value: '${s.healthIntervalSec}',
                suffix: 's',
                onSubmitted: (v) => store.updateSettings(s.copyWith(
                    healthIntervalSec: int.tryParse(v) ?? s.healthIntervalSec)),
              ),
              _numberRow(
                icon: Icons.timer_outlined,
                title: 'Test timeout',
                caption: 'Milliseconds per server test',
                fieldKey: ValueKey(s.testTimeoutMs),
                value: '${s.testTimeoutMs}',
                suffix: 'ms',
                onSubmitted: (v) => store.updateSettings(s.copyWith(
                    testTimeoutMs: int.tryParse(v) ?? s.testTimeoutMs)),
              ),
              _numberRow(
                icon: Icons.speed_rounded,
                title: 'Test concurrency',
                caption: 'Parallel server tests',
                fieldKey: ValueKey(s.testConcurrency),
                value: '${s.testConcurrency}',
                onSubmitted: (v) => store.updateSettings(s.copyWith(
                    testConcurrency: int.tryParse(v) ?? s.testConcurrency)),
              ),
            ]),
            _appearanceSection(context, s),
            _updatesSection(context, s),
            _section(context, 'Notifications', [
              _switchRow(
                icon: Icons.notifications_none_rounded,
                title: 'Desktop notifications',
                caption: 'Connect, failover, updates (never spam)',
                value: store.notificationsEnabled,
                onChanged: store.setNotifications,
              ),
              _switchRow(
                icon: Icons.rocket_launch_outlined,
                title: 'Launch on login',
                caption: 'Start Connective with the desktop session',
                value: store.launchOnLogin,
                onChanged: store.setLaunchOnLogin,
              ),
            ]),
            _advancedSection(context, s),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Frame and section helpers
  // ---------------------------------------------------------------------------

  Widget _frame(Widget child) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _pageMaxWidth),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }

  Widget _section(
    BuildContext context,
    String label,
    List<Widget> rows,
  ) {
    final t = ConnectiveTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: _sectionGap),
      child: _frame(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: t.sectionLabel),
            const SizedBox(height: _labelGap),
            CGroup(children: rows),
          ],
        ),
      ),
    );
  }

  Widget _errorNotice(ConnectiveTheme t) {
    return _frame(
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
                size: _noticeIcon,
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

  // ---------------------------------------------------------------------------
  // Rows
  // ---------------------------------------------------------------------------

  Widget _switchRow({
    required IconData icon,
    required String title,
    String? caption,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return CRow(
      icon: icon,
      title: title,
      caption: caption,
      onTap: () => onChanged(!value),
      trailing: CSwitch(value: value, onChanged: onChanged),
    );
  }

  Widget _numberRow({
    required IconData icon,
    required String title,
    required String caption,
    required String value,
    required ValueChanged<String> onSubmitted,
    Key? fieldKey,
    String? suffix,
  }) {
    return CRow(
      icon: icon,
      title: title,
      caption: caption,
      trailing: SizedBox(
        width: _numberFieldWidth,
        child: _SettingsField(
          fieldKey: fieldKey,
          initialValue: value,
          textAlign: TextAlign.end,
          keyboardType: TextInputType.number,
          suffixText: suffix,
          onSubmitted: onSubmitted,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Appearance
  // ---------------------------------------------------------------------------

  Widget _appearanceSection(BuildContext context, AppSettings s) {
    return _section(context, 'Appearance', [
      Padding(
        padding: const EdgeInsets.all(ConnectiveTheme.s16),
        child: Wrap(
          spacing: _tileGap,
          runSpacing: _tileGap,
          crossAxisAlignment: WrapCrossAlignment.start,
          children: [
            _ThemeTile(
              previewTheme: ConnectiveTheme.light(),
              label: 'Light theme',
              caption: 'Soft light — cool grey',
              selected: s.theme == 'light',
              onTap: () => store.updateSettings(s.copyWith(theme: 'light')),
            ),
            _ThemeTile(
              previewTheme: ConnectiveTheme.dark(),
              label: 'Dark theme',
              caption: 'Soft dark — graphite',
              selected: s.theme == 'dark',
              onTap: () => store.updateSettings(s.copyWith(theme: 'dark')),
            ),
          ],
        ),
      ),
    ]);
  }

  // ---------------------------------------------------------------------------
  // Updates
  // ---------------------------------------------------------------------------

  Widget _updatesSection(BuildContext context, AppSettings s) {
    final t = ConnectiveTheme.of(context);
    return _section(context, 'Updates', [
      CRow(
        icon: Icons.auto_awesome_outlined,
        title: 'Current version',
        caption: 'Stable channel',
        trailing: Text(
          store.updateCurrent.isEmpty ? '—' : store.updateCurrent,
          style: t.body.copyWith(
            color: t.textSecondary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
      CRow(
        icon: Icons.tune_rounded,
        title: 'Update channel',
        trailing: _UpdateChannelMenu(store: store, channel: s.updateChannel),
      ),
      _switchRow(
        icon: Icons.update_rounded,
        title: 'Check automatically',
        caption: 'Background check at most every few hours',
        value: s.updateAutoCheck,
        onChanged: (v) => store.updateSettings(s.copyWith(updateAutoCheck: v)),
      ),
      CRow(
        icon: Icons.history_rounded,
        title: 'Last checked',
        trailing: Text(
          store.updateLastCheckLabel(),
          style: t.body.copyWith(color: t.textSecondary),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: ConnectiveTheme.s16,
          vertical: ConnectiveTheme.s12,
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: _updateAction(context),
        ),
      ),
    ]);
  }

  Widget _updateAction(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final state = store.updateState;

    final Widget child;
    if (state == UpdateStates.failed ||
        state == UpdateStates.rolledBack ||
        state == UpdateStates.cancelled) {
      child = Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: _noticeIcon,
            color: t.danger,
          ),
          const SizedBox(width: ConnectiveTheme.s8),
          Expanded(
            child: Text(
              store.updateError ?? UpdateStates.label(state),
              style: t.body.copyWith(color: t.danger),
            ),
          ),
          const SizedBox(width: ConnectiveTheme.s8),
          CButton(
            key: const Key('settings-check-updates'),
            label: 'Retry',
            variant: CButtonVariant.text,
            onPressed: store.checkForUpdates,
          ),
        ],
      );
    } else if (store.updateBusy) {
      child = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: _tinySpinner,
            height: _tinySpinner,
            child: CircularProgressIndicator(
              strokeWidth: ConnectiveTheme.strokeHairline,
              color: t.accent,
            ),
          ),
          const SizedBox(width: ConnectiveTheme.s8),
          Text(
            UpdateStates.label(state),
            style: t.body.copyWith(color: t.textSecondary),
          ),
        ],
      );
    } else if (state == UpdateStates.noUpdate) {
      child = _UpToDateAction(
        key: const Key('settings-check-updates'),
        onPressed: store.checkForUpdates,
      );
    } else if (state == UpdateStates.available) {
      child = CButton(
        key: const Key('settings-check-updates'),
        label: 'Check for updates — ${UpdateStates.label(state)}',
        variant: CButtonVariant.primary,
        onPressed: store.checkForUpdates,
      );
    } else if (state == UpdateStates.updated) {
      child = CButton(
        key: const Key('settings-check-updates'),
        label: 'Check for updates — ${UpdateStates.label(state)}',
        variant: CButtonVariant.secondary,
        onPressed: store.checkForUpdates,
      );
    } else {
      child = CButton(
        key: const Key('settings-check-updates'),
        label: 'Check for updates',
        variant: CButtonVariant.secondary,
        onPressed: store.checkForUpdates,
      );
    }

    return AnimatedSwitcher(
      duration: ConnectiveMotion.dur(context, ConnectiveMotion.updateSwitch),
      switchInCurve: ConnectiveMotion.standard,
      switchOutCurve: ConnectiveMotion.standard,
      child: KeyedSubtree(
        key: ValueKey('update-action-${store.updateBusy}-$state'),
        child: child,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Advanced
  // ---------------------------------------------------------------------------

  Widget _advancedSection(BuildContext context, AppSettings s) {
    final t = ConnectiveTheme.of(context);
    return _section(context, 'Advanced', [
      _pathRow(
        context,
        title: 'sing-box binary',
        value: s.corePath,
        save: (v) => store.updateSettings(s.copyWith(corePath: v)),
      ),
      _pathRow(
        context,
        title: 'Privileged helper',
        value: s.helperPath,
        save: (v) => store.updateSettings(s.copyWith(helperPath: v)),
      ),
      _numberRow(
        icon: Icons.api_rounded,
        title: 'Clash API port',
        caption: 'Local stats/control (127.0.0.1 only)',
        fieldKey: ValueKey(s.clashApiPort),
        value: '${s.clashApiPort}',
        onSubmitted: (v) => store.updateSettings(
            s.copyWith(clashApiPort: int.tryParse(v) ?? s.clashApiPort)),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: ConnectiveTheme.s16,
          vertical: ConnectiveTheme.s12,
        ),
        child: Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: ConnectiveTheme.s14,
              color: t.textTertiary,
            ),
            const SizedBox(width: ConnectiveTheme.s8),
            Expanded(
              child: Text(
                'Port and path changes apply on the next connect.',
                style: t.caption.copyWith(color: t.textTertiary),
              ),
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _pathRow(
    BuildContext context, {
    required String title,
    required String value,
    required void Function(String) save,
  }) {
    return CRow(
      icon: Icons.folder_outlined,
      title: title,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: _pathFieldWidth,
            child: _SettingsField(
              initialValue: value.isEmpty ? 'Auto-detect' : value,
              mono: true,
              readOnly: true,
              onTap: () => _editPath(context, title, value, save),
            ),
          ),
          const SizedBox(width: _pathButtonGap),
          CIconButton(
            icon: Icons.folder_open_rounded,
            tooltip: 'Browse…',
            onPressed: () => _editPath(context, title, value, save),
          ),
        ],
      ),
    );
  }

  /// Existing path-edit flow: open a small dialog, then save the trimmed
  /// absolute path (empty means auto-detect).
  Future<void> _editPath(
    BuildContext context,
    String title,
    String value,
    void Function(String) save,
  ) async {
    final c = TextEditingController(text: value);
    await showConnectiveDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          decoration: const InputDecoration(
            labelText: 'Absolute path (empty = auto)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(d);
              save(c.text.trim());
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Local widgets
// -----------------------------------------------------------------------------

/// Theme preview tile: a tiny flat schematic in the target theme's colours,
/// with the label and caption underneath. Selected uses a 2px accent border.
class _ThemeTile extends StatelessWidget {
  final ConnectiveTheme previewTheme;
  final String label;
  final String caption;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeTile({
    required this.previewTheme,
    required this.label,
    required this.caption,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return CFocusRing(
      radius: ConnectiveTheme.rLg,
      onActivate: onTap,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(
              width: SettingsPage._tileWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration:
                        ConnectiveMotion.dur(context, ConnectiveMotion.selection),
                    curve: ConnectiveMotion.standard,
                    width: SettingsPage._tileWidth,
                    height: SettingsPage._tileHeight,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(ConnectiveTheme.rLg),
                    ),
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(ConnectiveTheme.rLg),
                      border: Border.all(
                        color: selected ? t.accent : t.border,
                        width: selected
                            ? SettingsPage._tileBorderSelected
                            : SettingsPage._tileBorder,
                      ),
                    ),
                    child: _ThemePreview(theme: previewTheme),
                  ),
                  const SizedBox(height: ConnectiveTheme.s8),
                  Text(
                    label,
                    style: t.caption.copyWith(
                      fontWeight: FontWeight.w500,
                      color: t.textPrimary,
                    ),
                  ),
                  const SizedBox(height: ConnectiveTheme.s2),
                  Text(caption, style: t.caption),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const double _previewSidebarW = 26;
const double _previewCardLeft = 38;
const double _previewCardTop = 14;
const double _previewCardW = 74;
const double _previewCardH = 36;
const double _previewBarLeft = 44;
const double _previewBarTop1 = 20;
const double _previewBarTop2 = 29;
const double _previewBarTop3 = 38;
const double _previewBarW1 = 32;
const double _previewBarW2 = 54;
const double _previewBarW3 = 38;
const double _previewBarH = 4;
const double _previewStripTop = 58;
const double _previewStripH = 18;

/// Flat rectangles only: window background, sidebar strip, card and accent
/// bar. No text and no decoration inside the preview.
class _ThemePreview extends StatelessWidget {
  final ConnectiveTheme theme;

  const _ThemePreview({required this.theme});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: theme.bg),
        Positioned(
          left: ConnectiveTheme.s0,
          top: ConnectiveTheme.s0,
          bottom: ConnectiveTheme.s0,
          width: _previewSidebarW,
          child: ColoredBox(color: theme.sidebar),
        ),
        Positioned(
          left: _previewCardLeft,
          top: _previewCardTop,
          width: _previewCardW,
          height: _previewCardH,
          child: ColoredBox(color: theme.surface),
        ),
        Positioned(
          left: _previewBarLeft,
          top: _previewBarTop1,
          width: _previewBarW1,
          height: _previewBarH,
          child: ColoredBox(color: theme.accent),
        ),
        Positioned(
          left: _previewBarLeft,
          top: _previewBarTop2,
          width: _previewBarW2,
          height: _previewBarH,
          child: ColoredBox(color: theme.divider),
        ),
        Positioned(
          left: _previewBarLeft,
          top: _previewBarTop3,
          width: _previewBarW3,
          height: _previewBarH,
          child: ColoredBox(color: theme.divider),
        ),
        Positioned(
          left: _previewCardLeft,
          top: _previewStripTop,
          width: _previewCardW,
          height: _previewStripH,
          child: ColoredBox(color: theme.surfaceHover),
        ),
      ],
    );
  }
}

/// Update channel dropdown, styled like the dashboard sort menu.
class _UpdateChannelMenu extends StatelessWidget {
  final AppStore store;
  final String channel;

  const _UpdateChannelMenu({required this.store, required this.channel});

  static const _channels = [
    ('stable', 'Stable'),
    ('beta', 'Beta'),
    ('dev', 'Dev'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final value = _channels.any((c) => c.$1 == channel) ? channel : 'stable';
    final label = _channels
        .firstWhere((c) => c.$1 == value, orElse: () => _channels.first)
        .$2;
    return CFocusRingScope(
      radius: ConnectiveTheme.rMd,
      child: PopupMenuButton<String>(
        key: const Key('settings-update-channel'),
        tooltip: 'Update channel',
        onSelected: (v) =>
            store.updateSettings(store.settings.copyWith(updateChannel: v)),
        color: t.surface,
        elevation: ConnectiveTheme.s0,
        shadowColor: ConnectiveTheme.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ConnectiveTheme.rMd),
          side: BorderSide(color: t.border),
        ),
        itemBuilder: (context) => [
          for (final (value, label) in _channels)
            PopupMenuItem<String>(
              value: value,
              height: ConnectiveTheme.s36,
              child: Text(label, style: t.body),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: ConnectiveTheme.s8,
            vertical: ConnectiveTheme.s4,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: t.body.copyWith(
                  fontSize: ConnectiveTheme.fs13,
                  fontWeight: FontWeight.w500,
                  color: t.textPrimary,
                ),
              ),
              const SizedBox(width: ConnectiveTheme.s4),
              Icon(
                Icons.unfold_more_rounded,
                size: ConnectiveTheme.s14,
                color: t.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Secondary-style "Check for updates — ✓ Up to date" action. Kept
/// clickable so a manual re-check is still possible.
class _UpToDateAction extends StatefulWidget {
  final VoidCallback onPressed;

  const _UpToDateAction({super.key, required this.onPressed});

  @override
  State<_UpToDateAction> createState() => _UpToDateActionState();
}

class _UpToDateActionState extends State<_UpToDateAction> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return CFocusRing(
      radius: ConnectiveTheme.rMd,
      onActivate: widget.onPressed,
      child: Semantics(
        button: true,
        label: 'Check for updates — Up to date',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            child: AnimatedContainer(
              duration: ConnectiveMotion.dur(context, ConnectiveMotion.hover),
              curve: ConnectiveMotion.standard,
              height: ConnectiveTheme.s36,
              padding: const EdgeInsets.symmetric(horizontal: ConnectiveTheme.s14),
              decoration: BoxDecoration(
                color: _pressed
                    ? t.surfacePressed
                    : (_hover ? t.surfaceHover : t.surface),
                borderRadius: BorderRadius.circular(ConnectiveTheme.rMd),
                border: Border.all(
                  color: t.border,
                  width: ConnectiveTheme.borderWidth,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      'Check for updates — ',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.buttonText.copyWith(color: t.textPrimary),
                    ),
                  ),
                  _DrawCheck(
                    size: SettingsPage._updateCheckIcon,
                    color: t.success,
                  ),
                  const SizedBox(width: ConnectiveTheme.s4),
                  Flexible(
                    child: Text(
                      'Up to date',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.buttonText.copyWith(color: t.success),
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

/// "Up to date" tick that draws itself once over 180ms.
class _DrawCheck extends StatelessWidget {
  final double size;
  final Color color;

  const _DrawCheck({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: ConnectiveMotion.dur(context, ConnectiveMotion.checkDraw),
      curve: ConnectiveMotion.standard,
      builder: (context, v, _) => CustomPaint(
        size: Size.square(size),
        painter: _CheckPainter(progress: v, color: color),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  final double progress;
  final Color color;

  const _CheckPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.22, size.height * 0.53)
      ..lineTo(size.width * 0.42, size.height * 0.72)
      ..lineTo(size.width * 0.78, size.height * 0.30);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * progress.clamp(0.0, 1.0)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CheckPainter old) =>
      old.progress != progress || old.color != color;
}

/// Compact field matching [CField]'s 36px/radius/type treatment while
/// keeping the historical "commit on Enter" behaviour and mono path text.
class _SettingsField extends StatelessWidget {
  final String initialValue;
  final String? suffixText;
  final TextAlign textAlign;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onSubmitted;
  final bool mono;
  final bool readOnly;
  final VoidCallback? onTap;
  final Key? fieldKey;

  const _SettingsField({
    required this.initialValue,
    this.suffixText,
    this.textAlign = TextAlign.start,
    this.keyboardType,
    this.onSubmitted,
    this.mono = false,
    this.readOnly = false,
    this.onTap,
    this.fieldKey,
  });

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return CFocusRingScope(
      radius: ConnectiveTheme.rMd,
      child: TextFormField(
        key: fieldKey ?? ValueKey(initialValue),
        initialValue: initialValue,
        keyboardType: keyboardType,
        textAlign: textAlign,
        readOnly: readOnly,
        onTap: onTap,
        cursorColor: t.accent,
        style: mono
            ? t.logText.copyWith(fontSize: ConnectiveTheme.fs12)
            : t.body.copyWith(color: t.textPrimary),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: SettingsPage._fieldPadH,
            vertical: ConnectiveTheme.s9,
          ),
          constraints: const BoxConstraints(
            minHeight: SettingsPage._fieldHeight,
          ),
          suffixText: suffixText,
          suffixStyle: t.caption.copyWith(color: t.textTertiary),
        ),
        onFieldSubmitted: onSubmitted,
      ),
    );
  }
}
