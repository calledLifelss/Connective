import 'package:flutter/material.dart';

import '../models/update.dart';
import '../theme/connective_theme.dart';
import '../widgets/honey.dart';

/// Real backend-driven progress (§14): bytes, percent, speed, ETA.
/// Never invents numbers; shows an indeterminate bar when the total is
/// still unknown.
class UpdateProgressBar extends StatelessWidget {
  final String state;
  final UpdateProgress progress;

  const UpdateProgressBar(
      {super.key, required this.state, required this.progress});

  @override
  Widget build(BuildContext context) {
    final known = progress.bytesTotal > 0;
    final target = (progress.percent / 100).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(UpdateStates.label(state),
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
            if (known)
              Text('${progress.percent.toStringAsFixed(0)}%',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: ConnectiveTheme.accent,
                      fontFeatures: [FontFeature.tabularFigures()])),
          ],
        ),
        const SizedBox(height: 8),
        if (known)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: target),
            duration: const Duration(milliseconds: 340),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => HoneyMeter(value: v, height: 8),
          )
        else
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: const LinearProgressIndicator(minHeight: 8),
          ),
        const SizedBox(height: 7),
        Row(
          children: [
            const Icon(Icons.downloading_rounded,
                size: 12, color: ConnectiveTheme.textMuted),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                _detail(),
                style: const TextStyle(
                    color: ConnectiveTheme.textMuted, fontSize: 11.5),
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _detail() {
    if (progress.bytesTotal <= 0) {
      return _rate();
    }
    final done = _bytes(progress.bytesDone);
    final total = _bytes(progress.bytesTotal);
    final rate = _rate();
    final eta =
        progress.etaSeconds > 0 ? ' · ${progress.etaSeconds}s left' : '';
    return '$done / $total${rate.isEmpty ? '' : ' · $rate'}$eta';
  }

  String _rate() {
    if (progress.speedBps <= 0) return '';
    return '${_bytes(progress.speedBps)}/s';
  }

  String _bytes(int n) {
    if (n < 1024) return '$n B';
    if (n < 1048576) return '${(n / 1024).toStringAsFixed(1)} KB';
    return '${(n / 1048576).toStringAsFixed(1)} MB';
  }
}
