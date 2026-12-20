// ルーム / スレッドごとのプロバイダーが使われなくなったら破棄されること（Issue #19）のテスト。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/composer_state.dart';
import 'package:sardry/features/chat/composer_ui_state.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';

class _MockEvent extends Mock implements Event {}

class _MockClient extends Mock implements Client {}

class _MockVoiceController extends Mock implements VoiceController {}

/// 1 回のイベントループを回して Riverpod の破棄処理を走らせる。
Future<void> _pump() => Future<void>.delayed(Duration.zero);

void main() {
  const key = '!room:example.org';

  group('composerTargetProvider', () {
    test('誰も見ておらず空なら破棄される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final sub = container.listen(composerTargetProvider(key), (_, _) {});

      expect(container.read(composerTargetProvider(key).exists), isTrue);
      sub.close();
      await _pump();

      expect(container.read(composerTargetProvider(key).exists), isFalse);
    });

    test('返信先が設定されている間はルームを離れても残り、解除後に破棄される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ev = _MockEvent();

      final sub = container.listen(composerTargetProvider(key), (_, _) {});
      container.read(composerTargetProvider(key).notifier).reply(ev);
      sub.close(); // 別のルームへ移動してコンポーザが消えた
      await _pump();

      expect(container.read(composerTargetProvider(key).exists), isTrue);
      expect(container.read(composerTargetProvider(key)).replyTo, ev);

      // 戻ってきて返信を取り消し、再び離れる
      final sub2 = container.listen(composerTargetProvider(key), (_, _) {});
      container.read(composerTargetProvider(key).notifier).clear();
      sub2.close();
      await _pump();

      expect(container.read(composerTargetProvider(key).exists), isFalse);
    });

    test('リスナーなしで reply しても保持される（メッセージ操作メニューからの返信）', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ev = _MockEvent();

      container.read(composerTargetProvider(key).notifier).edit(ev);
      await _pump();

      expect(container.read(composerTargetProvider(key)).editing, ev);
    });

    test('invalidate すると空に戻り、見ていなければ破棄される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(composerTargetProvider(key).notifier).reply(_MockEvent());
      await _pump();

      container.invalidate(composerTargetProvider);
      expect(container.read(composerTargetProvider(key)).isEmpty, isTrue);
      await _pump();

      expect(container.read(composerTargetProvider(key).exists), isFalse);
    });

    test('同じ Event を再指定しても通知される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ev = _MockEvent();
      final sub = container.listen(composerTargetProvider(key), (_, _) {});
      addTearDown(sub.close);
      container.read(composerTargetProvider(key).notifier).reply(ev);

      var notified = 0;
      final sub2 = container.listen(
        composerTargetProvider(key),
        (_, _) => notified++,
      );
      addTearDown(sub2.close);
      container.read(composerTargetProvider(key).notifier).reply(ev);

      expect(notified, 1);
    });
  });

  group('composerUiProvider', () {
    test('同じ候補リストでも通知される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final sub = container.listen(composerUiProvider(key), (_, _) {});
      addTearDown(sub.close);

      var notified = 0;
      final sub2 = container.listen(
        composerUiProvider(key),
        (_, _) => notified++,
      );
      addTearDown(sub2.close);
      container
          .read(composerUiProvider(key).notifier)
          .setMentionCandidates(const []);

      expect(notified, 1);
    });
  });

  test('roomVoiceParticipantsProvider は誰も見なくなったら購読を解除する', () async {
    final client = _MockClient();
    when(() => client.getRoomById(any())).thenReturn(null);
    final roomChanged = StreamController<String>.broadcast();
    final stateChanged = StreamController<VoiceCallState>.broadcast();
    addTearDown(roomChanged.close);
    addTearDown(stateChanged.close);
    final voice = _MockVoiceController();
    when(() => voice.state).thenReturn(const VoiceCallState());
    when(() => voice.roomParticipantsChanged)
        .thenAnswer((_) => roomChanged.stream);
    when(() => voice.stateStream).thenAnswer((_) => stateChanged.stream);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        voiceControllerProvider.overrideWithValue(voice),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(roomVoiceParticipantsProvider(key), (_, _) {});
    await _pump();
    expect(roomChanged.hasListener, isTrue);
    expect(stateChanged.hasListener, isTrue);

    sub.close();
    await _pump();

    expect(container.read(roomVoiceParticipantsProvider(key).exists), isFalse);
    expect(roomChanged.hasListener, isFalse);
    expect(stateChanged.hasListener, isFalse);
  });
}
