// 配信グリッドの列数・行数・タイルサイズ計算のユニットテスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/voice/ui/stream_grid_layout.dart';

void main() {
  group('computeStreamGridColumns', () {
    test('本数に応じて ceil(sqrt(n)) 列にする', () {
      expect(computeStreamGridColumns(2), 2);
      expect(computeStreamGridColumns(3), 2);
      expect(computeStreamGridColumns(4), 2);
      expect(computeStreamGridColumns(5), 3);
      expect(computeStreamGridColumns(6), 3);
      expect(computeStreamGridColumns(7), 3);
      expect(computeStreamGridColumns(9), 3);
      expect(computeStreamGridColumns(10), 4);
    });

    test('狭い幅〜中幅では縦 1 列に制限し、550px 境界以上で複数列にする', () {
      // 2 列にするには 550 * 2 + 12 = 1112px 必要。
      expect(computeStreamGridColumns(4, maxWidth: 400), 1);
      expect(computeStreamGridColumns(4, maxWidth: 670), 1);
      expect(computeStreamGridColumns(4, maxWidth: 1111), 1);
      expect(computeStreamGridColumns(4, maxWidth: 1112), 2);
      expect(computeStreamGridColumns(5, maxWidth: 1111), 1);
      expect(computeStreamGridColumns(5, maxWidth: 1112), 3);
      expect(computeStreamGridColumns(10, maxWidth: 1112), 4);
      expect(computeStreamGridColumns(10, maxWidth: 1624), 4);
    });

    test('列数制限はタイル間の余白を含めて境界幅を満たす', () {
      // 2 列切替は 550 * 2 + 12 = 1112px が境界。
      expect(computeStreamGridColumns(3, maxWidth: 1111), 1);
      expect(computeStreamGridColumns(3, maxWidth: 1112), 2);
      // 複数列モードでは fitMinTileWidth（200px）で横に収まる列数を上限にする。
      // 1112px で 200px タイルは floor((1112 + 12) / 212) = 5 列まで収まる。
      expect(computeStreamGridColumns(30, maxWidth: 1112), 5);
      final columns = computeStreamGridColumns(4, maxWidth: 670);
      final size = computeStreamGridTileSize(maxWidth: 670, columns: columns);
      expect(size.width, greaterThanOrEqualTo(kStreamGridMinTileWidth));
    });

    test('本数が 0 以下でも 1 列を返す', () {
      expect(computeStreamGridColumns(0), 1);
      expect(computeStreamGridColumns(-1), 1);
    });
  });

  group('computeStreamGridRows', () {
    test('列数から必要な行数を計算する', () {
      expect(computeStreamGridRows(2, 2), 1);
      expect(computeStreamGridRows(3, 2), 2);
      expect(computeStreamGridRows(4, 2), 2);
      expect(computeStreamGridRows(5, 3), 2);
      expect(computeStreamGridRows(10, 4), 3);
      expect(computeStreamGridRows(0, 2), 0);
    });
  });

  group('computeStreamGridTileSize', () {
    test('16:9 を維持し、余白を除いたセル幅いっぱいになる', () {
      final size = computeStreamGridTileSize(maxWidth: 1000, columns: 2);
      expect(size.width, closeTo((1000 - kStreamGridSpacing) / 2, 1e-6));
      expect(size.width / size.height, closeTo(16 / 9, 1e-6));
      expect(size.width * 2 + kStreamGridSpacing, closeTo(1000, 1e-6));
    });

    test('1 列では maxHeight を渡しても縮小せず横幅いっぱいの 16:9 になる', () {
      final size = computeStreamGridTileSize(
        maxWidth: 670,
        columns: 1,
        streamCount: 3,
        maxHeight: 600,
      );
      expect(size.width, 670);
      expect(size.height, closeTo(670 * 9 / 16, 1e-6));
    });

    test('複数列で maxHeight がある場合は全行が画面内に収まるように縮小する', () {
      // 添付2相当: 1624 x 640 に 3 本（2 列 × 2 行）
      final size = computeStreamGridTileSize(
        maxWidth: 1624,
        columns: 2,
        streamCount: 3,
        maxHeight: 640,
      );
      final totalHeight = size.height * 2 + kStreamGridSpacing;
      expect(totalHeight, closeTo(640, 1e-6));
      expect(size.width / size.height, closeTo(16 / 9, 1e-6));
      expect(size.width, lessThan((1624 - kStreamGridSpacing) / 2));
    });

    test('極端に配信数が多い／高さが低い場合は最小フィット幅 200px を下回らない', () {
      final size = computeStreamGridTileSize(
        maxWidth: 1624,
        columns: 6,
        streamCount: 36,
        maxHeight: 640,
      );
      expect(size.width, closeTo(kStreamGridFitMinTileWidth, 1e-6));
      expect(size.width / size.height, closeTo(16 / 9, 1e-6));
    });
  });
}
