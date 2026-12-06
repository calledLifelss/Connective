import 'package:flutter/material.dart';

import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/common.dart';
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
        final t = ConnectiveTheme.of(context);
        return Container(
          key: const Key('update-banner'),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(ConnectiveTheme.rMd),
            border: Border.all(color: t.border, width: 1),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: ConnectiveTheme.s12,
            vertical: ConnectiveTheme.s8,
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: t.surfaceHover,
                  borderRadius: BorderRadius.circular(ConnectiveTheme.rMd),
                ),
                child: Icon(
                  Icons.system_update_alt_rounded,
                  size: 17,
                  color: t.textSecondary,
                ),
              ),
              const SizedBox(width: ConnectiveTheme.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Connective ${info.version} is available',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.rowTitle.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: ConnectiveTheme.s1),
                    Text(
                      '${info.sizeLabel} · a fresh build is ready',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.caption.copyWith(color: t.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: ConnectiveTheme.s8),
              CButton(
                label: 'Later',
                variant: CButtonVariant.text,
                onPressed: () => store.dismissUpdate(),
              ),
              const SizedBox(width: ConnectiveTheme.s8),
              CButton(
                key: const Key('update-banner-now'),
                label: 'Update',
                variant: CButtonVariant.primary,
                onPressed: () => showUpdateDialog(context, store),
              ),
            ],
          ),
        );
      },
    );
  }
}
