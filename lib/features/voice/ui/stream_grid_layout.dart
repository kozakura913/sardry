// 視聴中の複数配信をグリッド表示するステージと、列数・タイルサイズの計算。

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../voice_models.dart';

/// グリッドのタイル間・行間の余白。
const double kStreamGridSpacing = 12.0;

/// 1 列に収めるタイルの最小幅。これより狭い幅では列数を減らす。
const double kStreamGridMinTileWidth = 320.0;

/// グリッドタイルの縦横比（16:9）。
const double kStreamTileAspectRatio = 16 / 9;

/// グリッドの列数を計算する。
///
/// デスクトップでは `ceil(sqrt(count))` 列（2 本→2 列、5 本→3 列、10 本→4 列）。
/// [maxWidth] が指定されている場合は、タイル間の余白 [spacing] を含めて
/// 1 タイルが [minTileWidth] 以上になる列数を上限としてさらに制限する
/// （幅 400px なら 1 列、700px なら 2 列）。
int computeStreamGridColumns(
  int streamCount, {
  double? maxWidth,
  double minTileWidth = kStreamGridMinTileWidth,
  double spacing = kStreamGridSpacing,
}) {
  if (streamCount <= 0) return 1;
  final ideal = math.sqrt(streamCount).ceil();
  if (maxWidth == null || maxWidth <= 0 || !maxWidth.isFinite) return ideal;
  final safeMinTileWidth = minTileWidth > 0 ? minTileWidth : 1.0;
  final safeSpacing = spacing.isFinite && spacing > 0 ? spacing : 0.0;
  final fit = math.max(
    1,
    ((maxWidth + safeSpacing) / (safeMinTileWidth + safeSpacing)).floor(),
  );
  return math.min(ideal, fit);
}

/// グリッドの行数を計算する。
int computeStreamGridRows(int streamCount, int columns) {
  if (streamCount <= 0) return 0;
  final safeColumns = columns < 1 ? 1 : columns;
  return (streamCount / safeColumns).ceil();
}

/// 1 タイルの幅を計算する。セル幅いっぱいに広げる。
double computeStreamGridTileWidth({
  required double maxWidth,
  required int columns,
  double spacing = kStreamGridSpacing,
}) {
  final safeColumns = columns < 1 ? 1 : columns;
  final usable = maxWidth - spacing * (safeColumns - 1);
  if (usable <= 0) return 0;
  return usable / safeColumns;
}

/// 1 タイルのサイズを計算する。16:9 を維持する。
Size computeStreamGridTileSize({
  required double maxWidth,
  required int columns,
  double spacing = kStreamGridSpacing,
}) {
  final width = computeStreamGridTileWidth(
    maxWidth: maxWidth,
    columns: columns,
    spacing: spacing,
  );
  return Size(width, width / kStreamTileAspectRatio);
}

/// 視聴中の複数配信を、本数と幅に応じた列数・16:9 タイルでグリッド表示する。
///
/// 最終行が埋まらない場合は中央寄せにする。縦に収まらない場合は縦スクロールする。
class StreamGridStage extends StatelessWidget {
  const StreamGridStage({
    super.key,
    required this.streams,
    required this.tileBuilder,
    this.spacing = kStreamGridSpacing,
  });

  final List<VoiceVideoStream> streams;
  final Widget Function(BuildContext context, VoiceVideoStream stream)
  tileBuilder;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 0.0;
        final columns = computeStreamGridColumns(
          streams.length,
          maxWidth: maxWidth,
          spacing: spacing,
        );
        final tileSize = computeStreamGridTileSize(
          maxWidth: maxWidth,
          columns: columns,
          spacing: spacing,
        );
        final content = SizedBox(
          width: maxWidth,
          child: Wrap(
            alignment: WrapAlignment.center,
            runAlignment: WrapAlignment.center,
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final stream in streams)
                SizedBox(
                  width: tileSize.width,
                  height: tileSize.height,
                  child: tileBuilder(context, stream),
                ),
            ],
          ),
        );
        if (!constraints.hasBoundedHeight) {
          return Center(child: content);
        }
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: content),
          ),
        );
      },
    );
  }
}
