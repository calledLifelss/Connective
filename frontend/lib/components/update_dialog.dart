import 'package:flutter/material.dart';

import '../models/update.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/honey.dart';
import 'update_progress.dart';

/// Update details + action dialog (§13, §36): current → new version,
/// release notes, size, then state-driven actions. Everything reflects
/// backend state; the dialog never simulates progress.
Future<void> showUpdateDialog(BuildContext context, AppStore store) {
  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (c) => ListenableBuilder(
      listenable: store,
      builder: (context, _) => HoneyDialog(
        key: const Key('update-dialog'),
        title: store.updateInfo == null
            ? 'Software update'
            : 'Connective ${store.updateInfo!.version}',
        subtitle: store.updateInfo == null
            ? 'Checking for a new build'
            : 'A newer build is ready when you are',
        icon: Icons.system_update_alt_rounded,
        actions: _actions(context, store),
        child: _Body(store: store),
      ),
    ),
  );
}

class _Body extends StatelessWidget {
  final AppStore store;

  const _Body({required this.store});

  @override
  Widget build(BuildContext context) {
    final info = store.updateInfo;
    final state = store.updateState;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (info != null) ...[
          Container(
            padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
            decoration: BoxDecoration(
              color: ConnectiveTheme.surface.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: ConnectiveTheme.borderSubtle),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _Version(
                    label: 'Current:',
                    value:
                        store.updateCurrent.isEmpty ? '?' : store.updateCurrent,
                    muted: true,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Icon(Icons.arrow_forward_rounded,
                      size: 15, color: ConnectiveTheme.accent),
                ),
                Expanded(
                  child: _Version(
                    label: 'New:',
                    value: info.version,
                    muted: false,
                  ),
                ),
              ],
            ),
          ),
          if (info.releaseNotes.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text("What's new:",
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 7),
            for (final n in info.releaseNotes)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 4,
                      height: 4,
                      margin: const EdgeInsets.only(top: 6),
                      decoration: const BoxDecoration(
                          color: ConnectiveTheme.accent,
                          shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(n,
                            style: const TextStyle(
                                fontSize: 12,
                                height: 1.45,
                                color: ConnectiveTheme.textSecondary))),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.inventory_2_outlined,
                  size: 13, color: ConnectiveTheme.textMuted),
              const SizedBox(width: 6),
              Text(
                'Download: ${info.sizeLabel} · ${info.artifactType}',
                style: const TextStyle(
                    color: ConnectiveTheme.textMuted, fontSize: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (store.updateBusy)
          UpdateProgressBar(state: state, progress: store.updateProgress),
        if (state == UpdateStates.updated)
          _Notice(
            color: ConnectiveTheme.success,
            icon: Icons.check_circle_outline_rounded,
            text:
                'Connective is now running ${info?.version ?? 'the new version'}.',
          ),
        if (state == UpdateStates.restarting)
          const _Notice(
            color: ConnectiveTheme.info,
            icon: Icons.restart_alt_rounded,
            text:
                'The new version is ready. Close Connective to finish installing — your VPN disconnects — then start it again from the menu.',
          ),
        if (state == UpdateStates.failed && store.updateError != null)
          _Notice(
            color: ConnectiveTheme.danger,
            icon: Icons.error_outline_rounded,
            text: store.updateError!,
          ),
        if (state == UpdateStates.rolledBack)
          const _Notice(
            color: ConnectiveTheme.warning,
            icon: Icons.restore_rounded,
            text:
                'The new version failed its health check and the previous version was restored.',
          ),
      ],
    );
  }
}

class _Version extends StatelessWidget {
  final String label;
  final String value;
  final bool muted;

  const _Version(
      {required this.label, required this.value, required this.muted});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.45,
                color: ConnectiveTheme.textMuted)),
        const SizedBox(height: 2),
        Text(value,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: muted
                    ? ConnectiveTheme.textSecondary
                    : ConnectiveTheme.textPrimary)),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String text;

  const _Notice({required this.color, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 17),
          const SizedBox(width: 9),
          Expanded(
            child:
                Text(text, style: const TextStyle(fontSize: 12, height: 1.45)),
          ),
        ],
      ),
    );
  }
}

List<Widget> _actions(BuildContext context, AppStore store) {
  final state = store.updateState;
  void pop() => Navigator.of(context).maybePop();
  Widget later(String label) => TextButton(
        key: const Key('update-dialog-later'),
        onPressed: pop,
        child: Text(label),
      );
  if (state == UpdateStates.restarting) {
    // Restarting is "busy" but Cancel cannot recall a spawned
    // installer — the only honest actions are restart or wait.
    return [
      later('Not now'),
      FilledButton(
        key: const Key('update-dialog-restart'),
        onPressed: () {
          pop();
          store.restartForUpdate();
        },
        child: const Text('Restart now'),
      ),
    ];
  }
  if (store.updateBusy) {
    return [
      TextButton(
        key: const Key('update-dialog-cancel'),
        onPressed: () => store.cancelUpdate(),
        child: const Text('Cancel'),
      ),
    ];
  }
  switch (state) {
    case UpdateStates.available:
      if (store.updateStaged) {
        return [
          later('Later'),
          FilledButton(
            key: const Key('update-dialog-install'),
            onPressed: () => store.installUpdate(),
            child: const Text('Install now'),
          ),
        ];
      }
      return [
        later('Later'),
        FilledButton(
          key: const Key('update-dialog-download'),
          onPressed: () => store.downloadUpdate(),
          child: const Text('Update now'),
        ),
      ];
    case UpdateStates.updated:
      return [
        TextButton(
          key: const Key('update-dialog-close'),
          onPressed: pop,
          child: const Text('Close'),
        ),
      ];
    case UpdateStates.failed:
    case UpdateStates.rolledBack:
    case UpdateStates.cancelled:
      // Retry re-checks (the only legal transition out of these
      // states) and resumes the download automatically.
      return [
        TextButton(
          key: const Key('update-dialog-close'),
          onPressed: pop,
          child: const Text('Close'),
        ),
        FilledButton(
          key: const Key('update-dialog-retry'),
          onPressed: () => store.retryUpdate(),
          child: const Text('Try again'),
        ),
      ];
    default:
      return [later('Close')];
  }
}
