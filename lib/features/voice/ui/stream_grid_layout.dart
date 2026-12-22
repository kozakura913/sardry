// 視聴中の複数配信をグリッド表示するステージと、列数・タイルサイズの計算。

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../voice_models.dart';

/// グリッドのタイル間・行間の余白。
const double kStreamGridSpacing = 12.0;

/// 2 列以上（横並びグリッド）に切り替える際の 1 タイルあたりの最小幅。
/// ステージ幅が `kStreamGridMinTileWidth * 2 + spacing`（デフォルト 1112px）
/// 未満では縦 1 列に並べる。
const double kStreamGridMinTileWidth = 550.0;

/// 複数列グリッドで全タイルを画面内に収める際の 1 タイル幅の下限。
/// これより小さくなる場合のみ縮小を止め、縦スクロールを許可する。
const double kStreamGridFitMinTileWidth = 200.0;

/// グリッドタイルの縦横比（16:9）。
const double kStreamTileAspectRatio = 16 / 9;

/// グリッドの列数を計算する。
///
/// デスクトップでは `ceil(sqrt(count))` 列（2 本→2 列、5 本→3 列、10 本→4 列）。
/// [maxWidth] が指定されている場合は：
/// - `minTileWidth * 2 + spacing` 未満では 1 列（縦並び）にする。
/// - それ以上の幅では [fitMinTileWidth] と [spacing] を満たす列数を上限として
///   複数列グリッドにする。
int computeStreamGridColumns(
  int streamCount, {
  double? maxWidth,
  double minTileWidth = kStreamGridMinTileWidth,
  double fitMinTileWidth = kStreamGridFitMinTileWidth,
  double spacing = kStreamGridSpacing,
}) {
  if (streamCount <= 1) return 1;
  final ideal = math.sqrt(streamCount).ceil();
  if (maxWidth == null || maxWidth <= 0 || !maxWidth.isFinite) return ideal;
  final safeMinTileWidth = minTileWidth > 0 ? minTileWidth : 1.0;
  final safeFitMinTileWidth = fitMinTileWidth > 0 ? fitMinTileWidth : 1.0;
  final safeSpacing = spacing.isFinite && spacing > 0 ? spacing : 0.0;
  final twoColumnThreshold = safeMinTileWidth * 2 + safeSpacing;
  if (maxWidth < twoColumnThreshold) return 1;
  final fit = math.max(
    2,
    ((maxWidth + safeSpacing) / (safeFitMinTileWidth + safeSpacing)).floor(),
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
///
/// 複数列（[columns] >= 2）かつ [maxHeight] と [streamCount] が与えられた場合は、
/// 全行が [maxHeight] 内に収まるように縮小する。ただし 1 タイル幅が
/// [minFitTileWidth] 未満になる場合は下限でクランプし（幅上限は超えない）、
/// 縦スクロールにフォールバックできるようにする。
Size computeStreamGridTileSize({
  required double maxWidth,
  required int columns,
  int? streamCount,
  double? maxHeight,
  double spacing = kStreamGridSpacing,
  double minFitTileWidth = kStreamGridFitMinTileWidth,
}) {
  final widthLimited = computeStreamGridTileWidth(
    maxWidth: maxWidth,
    columns: columns,
    spacing: spacing,
  );
  if (columns <= 1 ||
      streamCount == null ||
      streamCount <= 0 ||
      maxHeight == null ||
      !maxHeight.isFinite ||
      maxHeight <= 0) {
    return Size(widthLimited, widthLimited / kStreamTileAspectRatio);
  }
  final safeSpacing = spacing.isFinite && spacing > 0 ? spacing : 0.0;
  final rows = computeStreamGridRows(streamCount, columns);
  final usableHeight = maxHeight - safeSpacing * (rows - 1);
  final heightLimitedHeight = usableHeight > 0 ? usableHeight / rows : 0.0;
  final heightLimitedWidth = heightLimitedHeight * kStreamTileAspectRatio;
  final fitWidth = math.min(widthLimited, heightLimitedWidth);
  final floorWidth = minFitTileWidth > 0
      ? math.min(widthLimited, minFitTileWidth)
      : 0.0;
  final width = math.max(fitWidth, floorWidth);
  return Size(width, width / kStreamTileAspectRatio);
}

/// 視聴中の複数配信を、本数と幅・高さに応じた列数・16:9 タイルでグリッド表示する。
///
/// 最終行が埋まらない場合は中央寄せにする。縦 1 列時や下限サイズ到達時など
/// 縦に収まらない場合は縦スクロールする。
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
        final maxHeight = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : null;
        final columns = computeStreamGridColumns(
          streams.length,
          maxWidth: maxWidth,
          spacing: spacing,
        );
        final rows = computeStreamGridRows(streams.length, columns);
        final tileSize = computeStreamGridTileSize(
          maxWidth: maxWidth,
          columns: columns,
          streamCount: streams.length,
          maxHeight: maxHeight,
          spacing: spacing,
        );
        final content = SizedBox(
          width: maxWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var rowIndex = 0; rowIndex < rows; rowIndex++) ...[
                if (rowIndex > 0) SizedBox(height: spacing),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var colIndex = 0; colIndex < columns; colIndex++)
                      if (rowIndex * columns + colIndex < streams.length) ...[
                        if (colIndex > 0) SizedBox(width: spacing),
                        SizedBox(
                          width: tileSize.width,
                          height: tileSize.height,
                          child: tileBuilder(
                            context,
                            streams[rowIndex * columns + colIndex],
                          ),
                        ),
                      ],
                  ],
                ),
              ],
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
