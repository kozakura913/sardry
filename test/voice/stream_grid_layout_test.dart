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

    test('狭い幅では最小タイル幅に収まる列数に制限する', () {
      // 幅 400px は 1 列、700px は 2 列。
      expect(computeStreamGridColumns(4, maxWidth: 400), 1);
      expect(computeStreamGridColumns(4, maxWidth: 700), 2);
      expect(computeStreamGridColumns(4, maxWidth: 1000), 2);
      expect(computeStreamGridColumns(5, maxWidth: 700), 2);
      expect(computeStreamGridColumns(5, maxWidth: 1000), 3);
      expect(computeStreamGridColumns(10, maxWidth: 700), 2);
      expect(computeStreamGridColumns(10, maxWidth: 1000), 3);
      expect(computeStreamGridColumns(10, maxWidth: 1400), 4);
    });

    test('列数制限はタイル間の余白を含めて最小タイル幅を満たす', () {
      // 2 列にするには 320 * 2 + 12 = 652px 必要。
      expect(computeStreamGridColumns(4, maxWidth: 640), 1);
      expect(computeStreamGridColumns(4, maxWidth: 651), 1);
      expect(computeStreamGridColumns(4, maxWidth: 652), 2);
      // 3 列にするには 320 * 3 + 12 * 2 = 984px 必要。
      expect(computeStreamGridColumns(5, maxWidth: 983), 2);
      expect(computeStreamGridColumns(5, maxWidth: 984), 3);
      final columns = computeStreamGridColumns(4, maxWidth: 640);
      final size = computeStreamGridTileSize(maxWidth: 640, columns: columns);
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

    test('1 列では横幅いっぱいの 16:9 になる', () {
      final size = computeStreamGridTileSize(maxWidth: 400, columns: 1);
      expect(size.width, 400);
      expect(size.height, closeTo(400 * 9 / 16, 1e-6));
    });
  });
}
