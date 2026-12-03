import 'package:flutter/material.dart';

import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import 'update_dialog.dart';

/// Non-intrusive Dashboard banner: visible only when an
/// update is actually available. Dismissing hides it until a NEWER
/// version appears; checks continue in the background.
class UpdateBanner extends StatelessWidget {
  final AppStore store;

  const UpdateBanner({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        // Zero footprint when quiet: the Dashboard goldens and layout
        // must be pixel-identical with no update available.
        if (!store.updateAvailable) return const SizedBox.shrink();
        final info = store.updateInfo!;
        return Padding(
          padding: const EdgeInsets.fromLTRB(
              ConnectiveTheme.pad, 12, ConnectiveTheme.pad, 0),
          child: Container(
            key: const Key('update-banner'),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  ConnectiveTheme.accent.withValues(alpha: 0.13),
                  ConnectiveTheme.surface.withValues(alpha: 0.72),
                ],
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: ConnectiveTheme.accent.withValues(alpha: 0.26)),
              boxShadow: [
                BoxShadow(
                  color: ConnectiveTheme.accent.withValues(alpha: 0.05),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [
                        ConnectiveTheme.accent.withValues(alpha: 0.28),
                        ConnectiveTheme.accent.withValues(alpha: 0.08),
                      ]),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color:
                              ConnectiveTheme.accent.withValues(alpha: 0.32)),
                    ),
                    child: const Icon(Icons.auto_awesome_rounded,
                        size: 17, color: ConnectiveTheme.accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Connective ${info.version} is available',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 12.5),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${info.sizeLabel} · a fresh build is ready',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: ConnectiveTheme.textSecondary,
                              fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: () => store.dismissUpdate(),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: const Text('Later'),
                  ),
                  const SizedBox(width: 2),
                  FilledButton(
                    key: const Key('update-banner-now'),
                    onPressed: () => showUpdateDialog(context, store),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    child: const Text('Update'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
