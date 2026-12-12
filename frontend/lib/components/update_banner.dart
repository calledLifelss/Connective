import 'package:flutter/material.dart';

import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/common.dart';
import 'update_dialog.dart';

/// Small themed update sign, shown on every tab (the desktop shell
/// mounts it under the header; see stitch/widgets/common.dart) only
/// when an update is actually available. It bobs gently so it reads
/// as "hanging" rather than merging into the page chrome, carries an
/// Update button plus a small ✕ that dismisses until a newer version
/// appears (backend `update.dismiss`), and is zero-footprint when
/// quiet — same contract the Dashboard goldens rely on.
class UpdateBanner extends StatelessWidget {
  final AppStore store;

  const UpdateBanner({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (!store.updateAvailable) return const SizedBox.shrink();
        return _BobbingBanner(store: store);
      },
    );
  }
}

class _BobbingBanner extends StatefulWidget {
  final AppStore store;
  const _BobbingBanner({required this.store});

  @override
  State<_BobbingBanner> createState() => _BobbingBannerState();
}

class _BobbingBannerState extends State<_BobbingBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void initState() {
    super.initState();
    _ctrl.repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final info = store.updateInfo!;
    final t = ConnectiveTheme.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final banner = Container(
      key: const Key('update-banner'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(ConnectiveTheme.rMd),
        border: Border.all(color: t.border, width: 1),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: ConnectiveTheme.s12,
        vertical: ConnectiveTheme.s6,
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: t.surfaceHover,
              borderRadius: BorderRadius.circular(ConnectiveTheme.rSm),
            ),
            child: Icon(
              Icons.system_update_alt_rounded,
              size: 15,
              color: t.textSecondary,
            ),
          ),
          const SizedBox(width: ConnectiveTheme.s8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'A new update is available — Connective ${info.version}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.rowTitle.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: ConnectiveTheme.s1),
                Text(
                  '${info.sizeLabel} · tap Update to install the new version',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.caption.copyWith(color: t.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: ConnectiveTheme.s8),
          CButton(
            key: const Key('update-banner-now'),
            label: 'Update',
            variant: CButtonVariant.primary,
            onPressed: () => showUpdateDialog(context, store),
          ),
          const SizedBox(width: ConnectiveTheme.s4),
          IconButton(
            key: const Key('update-banner-dismiss'),
            tooltip: 'Dismiss update',
            icon: const Icon(Icons.close, size: 14),
            color: t.textSecondary,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints:
                const BoxConstraints(minWidth: 24, minHeight: 24),
            onPressed: () => store.dismissUpdate(),
          ),
        ],
      ),
    );
    // Shell-level spacing lives inside the available branch only:
    // the quiet state must stay exactly zero-height everywhere.
    final padded = Padding(
      padding: const EdgeInsets.fromLTRB(
        ConnectiveTheme.s16,
        ConnectiveTheme.s8,
        ConnectiveTheme.s16,
        0,
      ),
      child: banner,
    );
    if (reduceMotion) return padded;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) => Transform.translate(
        // ±1.5px sway around rest — noticeable as a hanging sign,
        // never seasick. easeInOut via the reverse repeat curve.
        offset: Offset(0, -1.5 + 3 * Curves.easeInOut.transform(_ctrl.value)),
        child: child,
      ),
      child: padded,
    );
  }
}
