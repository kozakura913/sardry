// 配信の視聴状態（watchedStreamIds）の管理と移行・prune のユニットテスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/voice/controller/voice_track_subscriptions.dart';

void main() {
  VoiceTrackSubscriptionController createController() =>
      VoiceTrackSubscriptionController(
        allRooms: () => const [],
        keyForIdentity: (identity) => identity,
        isDeafened: () => false,
        isStreamAudioMuted: (_) => false,
      );

  group('VoiceTrackSubscriptionController 視聴状態', () {
    test('addLocalWatch / removeLocalWatch / clearWatched で視聴状態を更新する', () {
      final controller = createController();
      controller.addLocalWatch('a|screenShare');
      controller.addLocalWatch('b|camera');
      expect(controller.watchedStreamIds, {'a|screenShare', 'b|camera'});

      controller.removeLocalWatch('a|screenShare');
      expect(controller.watchedStreamIds, {'b|camera'});

      controller.clearWatched();
      expect(controller.watchedStreamIds, isEmpty);
    });

    test('migrateWatchedIds はハッシュ化 ID を正規キーへ移行する', () {
      final controller = createController();
      controller.addLocalWatch('hashA|screenShare');
      controller.addLocalWatch('keep|camera');

      controller.migrateWatchedIds({'hashA': '@alice:example.org|DEV1'});

      expect(controller.watchedStreamIds, {
        '@alice:example.org|DEV1|screenShare',
        'keep|camera',
      });
    });

    test('pruneToActive は存在しない配信だけを削除し、変化の有無を返す', () {
      final controller = createController();
      controller.addLocalWatch('a|screenShare');
      controller.addLocalWatch('b|camera');

      expect(controller.pruneToActive({'a|screenShare', 'b|camera'}), isFalse);
      expect(controller.watchedStreamIds, {'a|screenShare', 'b|camera'});

      expect(controller.pruneToActive({'a|screenShare'}), isTrue);
      expect(controller.watchedStreamIds, {'a|screenShare'});
    });

    test('minimizeStream / restoreMinimizedStream は視聴中の配信だけを最小化・復元する', () {
      final controller = createController();
      controller.minimizeStream('a|screenShare');
      expect(controller.minimizedStreamIds, isEmpty);

      controller.addLocalWatch('a|screenShare');
      controller.addLocalWatch('b|camera');
      controller.minimizeStream('a|screenShare');
      expect(controller.watchedStreamIds, {'a|screenShare', 'b|camera'});
      expect(controller.minimizedStreamIds, {'a|screenShare'});

      controller.restoreMinimizedStream('a|screenShare');
      expect(controller.watchedStreamIds, {'a|screenShare', 'b|camera'});
      expect(controller.minimizedStreamIds, isEmpty);

      // 視聴していない配信の復元は何もしない。
      controller.restoreMinimizedStream('c|screenShare');
      expect(controller.minimizedStreamIds, isEmpty);
    });

    test('removeLocalWatch / clearWatched は最小化状態も解除する', () {
      final controller = createController();
      controller.addLocalWatch('a|screenShare');
      controller.addLocalWatch('b|camera');
      controller.minimizeStream('a|screenShare');
      controller.minimizeStream('b|camera');

      controller.removeLocalWatch('a|screenShare');
      expect(controller.watchedStreamIds, {'b|camera'});
      expect(controller.minimizedStreamIds, {'b|camera'});

      controller.clearWatched();
      expect(controller.watchedStreamIds, isEmpty);
      expect(controller.minimizedStreamIds, isEmpty);
    });

    test('migrateWatchedIds は最小化中の配信 ID も同じ対応で移行する', () {
      final controller = createController();
      controller.addLocalWatch('hashA|screenShare');
      controller.addLocalWatch('keep|camera');
      controller.minimizeStream('hashA|screenShare');

      controller.migrateWatchedIds({'hashA': '@alice:example.org|DEV1'});

      expect(controller.watchedStreamIds, {
        '@alice:example.org|DEV1|screenShare',
        'keep|camera',
      });
      expect(controller.minimizedStreamIds, {
        '@alice:example.org|DEV1|screenShare',
      });
    });

    test('pruneToActive は終了した配信を最小化状態からも削除し、変化を返す', () {
      final controller = createController();
      controller.addLocalWatch('a|screenShare');
      controller.addLocalWatch('b|camera');
      controller.minimizeStream('a|screenShare');

      // 視聴状態が変わらない場合は false。
      expect(controller.pruneToActive({'a|screenShare', 'b|camera'}), isFalse);

      // 最小化中の配信だけが終了しても true を返す。
      expect(controller.pruneToActive({'b|camera'}), isTrue);
      expect(controller.watchedStreamIds, {'b|camera'});
      expect(controller.minimizedStreamIds, isEmpty);
    });
  });

  group('VoiceTrackSubscriptionController 自動視聴ベースライン', () {
    test('ベースライン未確立（参加完了前）の間は autoWatch: true でも自動視聴しない', () {
      final controller = createController();
      controller.recordActiveStreams({'a|screenShare'}, autoWatch: true);
      expect(controller.watchedStreamIds, isEmpty);
    });

    test('参加前から存在する配信（seedStreamBaseline）は自動視聴せず、新規配信のみ自動視聴する', () {
      final controller = createController();
      controller.seedStreamBaseline({'existing|screenShare'});

      controller.recordActiveStreams({'existing|screenShare'}, autoWatch: true);
      expect(controller.watchedStreamIds, isEmpty);

      controller.recordActiveStreams({
        'existing|screenShare',
        'new|camera',
      }, autoWatch: true);
      expect(controller.watchedStreamIds, {'new|camera'});
    });

    test('autoWatch: false では新規配信を自動視聴せず、途中から true にしても既存配信は開かない', () {
      final controller = createController();
      controller.seedStreamBaseline(const []);

      controller.recordActiveStreams({'a|screenShare'}, autoWatch: false);
      expect(controller.watchedStreamIds, isEmpty);

      // 設定を ON に切り替えても既に開始済みの a|screenShare は開かない。
      controller.recordActiveStreams({'a|screenShare'}, autoWatch: true);
      expect(controller.watchedStreamIds, isEmpty);

      // 切替後に新しく開始された配信は自動視聴する。
      controller.recordActiveStreams({
        'a|screenShare',
        'b|camera',
      }, autoWatch: true);
      expect(controller.watchedStreamIds, {'b|camera'});
    });

    test('手動で視聴停止した配信は同一配信中に再視聴されないが、終了後に再開始されたら再び自動視聴する', () {
      final controller = createController();
      controller.seedStreamBaseline(const []);

      controller.recordActiveStreams({'a|screenShare'}, autoWatch: true);
      expect(controller.watchedStreamIds, {'a|screenShare'});

      controller.removeLocalWatch('a|screenShare');
      controller.recordActiveStreams({'a|screenShare'}, autoWatch: true);
      expect(controller.watchedStreamIds, isEmpty);

      // 配信が一度終了するとベースラインからも外れる。
      controller.pruneToActive(const {});
      controller.recordActiveStreams(const {}, autoWatch: true);

      // 同じ配信者が再開始したら再び自動視聴する。
      controller.recordActiveStreams({'a|screenShare'}, autoWatch: true);
      expect(controller.watchedStreamIds, {'a|screenShare'});
    });

    test('migrateWatchedIds は認識済みベースラインも移行し、参加前配信や手動停止済み配信を再視聴しない', () {
      final controller = createController();
      controller.seedStreamBaseline({'hashExisting|screenShare'});

      controller.recordActiveStreams({
        'hashExisting|screenShare',
        'hashManualStop|camera',
      }, autoWatch: true);
      expect(controller.watchedStreamIds, {'hashManualStop|camera'});

      controller.removeLocalWatch('hashManualStop|camera');

      controller.migrateWatchedIds({
        'hashExisting': '@alice:example.org|DEV1',
        'hashManualStop': '@bob:example.org|DEV2',
      });
      controller.recordActiveStreams({
        '@alice:example.org|DEV1|screenShare',
        '@bob:example.org|DEV2|camera',
      }, autoWatch: true);
      expect(controller.watchedStreamIds, isEmpty);
    });

    test('clearWatched はベースラインもリセットする', () {
      final controller = createController();
      controller.seedStreamBaseline(const []);
      controller.recordActiveStreams({'a|screenShare'}, autoWatch: true);
      expect(controller.watchedStreamIds, {'a|screenShare'});

      controller.clearWatched();
      expect(controller.watchedStreamIds, isEmpty);

      // リセット後は再びベースライン未確立になり、自動視聴しない。
      controller.recordActiveStreams({'b|camera'}, autoWatch: true);
      expect(controller.watchedStreamIds, isEmpty);
    });

    test('silentStreamIds に含まれる配信は自動視聴せずベースラインへ静かに登録し、他の新規配信は自動視聴する', () {
      final controller = createController();
      controller.seedStreamBaseline(const []);

      controller.recordActiveStreams(
        {'subSfu|screenShare', 'primary|camera'},
        autoWatch: true,
        silentStreamIds: {'subSfu|screenShare'},
      );
      expect(controller.watchedStreamIds, {'primary|camera'});

      // 次の更新で silentStreamIds から外れても既にベースライン登録済みなので自動視聴しない。
      controller.recordActiveStreams({
        'subSfu|screenShare',
        'primary|camera',
      }, autoWatch: true);
      expect(controller.watchedStreamIds, {'primary|camera'});
    });
  });
}
