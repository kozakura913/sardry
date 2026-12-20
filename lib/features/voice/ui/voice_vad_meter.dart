// 音声設定の入力レベルメーターと VAD しきい値つまみ。

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';

/// 入力レベルメーターの範囲（dBFS）。
const _minDb = -80.0;
const _maxDb = 0.0;

/// 入力レベル（グラデーション）としきい値つまみ。
class VoiceVadMeter extends StatelessWidget {
  const VoiceVadMeter({
    super.key,
    required this.level,
    required this.threshold,
    required this.onChanged,
  });
  final Stream<double> level;
  final double threshold;
  final ValueChanged<double> onChanged;

  double _frac(double db) =>
      ((db - _minDb) / (_maxDb - _minDb)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        void set(double dx) => onChanged(
          (_minDb + (dx / w).clamp(0, 1) * (_maxDb - _minDb)).roundToDouble(),
        );
        return GestureDetector(
          onTapDown: (d) => set(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => set(d.localPosition.dx),
          child: SizedBox(
            height: 26,
            child: StreamBuilder<double>(
              stream: level,
              builder: (context, snap) {
                final lv = _frac(snap.data ?? _minDb);
                final th = _frac(threshold);
                return Stack(
                  alignment: Alignment.centerLeft,
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      height: 12,
                      decoration: const BoxDecoration(
                        color: MvColors.input,
                        borderRadius: MvRadius.brPill,
                      ),
                    ),
                    ClipRRect(
                      borderRadius: MvRadius.brPill,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: lv,
                        child: Container(
                          width: w,
                          height: 12,
                          decoration: const BoxDecoration(
                            gradient: MvColors.meterGradient,
                          ),
                        ),
                      ),
                    ),
                    // しきい値より下は暗くする。
                    Positioned(
                      left: 0,
                      width: w * th,
                      child: Container(
                        height: 12,
                        decoration: BoxDecoration(
                          color: MvColors.background.withValues(alpha: 0.55),
                          borderRadius: const BorderRadius.horizontal(
                            left: MvRadius.pill,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: (w * th - 11).clamp(0, w - 22),
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: MvColors.accentBright,
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}
