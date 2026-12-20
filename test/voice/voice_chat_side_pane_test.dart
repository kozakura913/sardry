// ボイス通話チャットサイドペインの状態遷移・幅クランプの単体テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/theme.dart';

void main() {
  group('clampVoiceChatPaneWidth', () {
    test('最小 280〜最大 520 にクランプされ NaN は既定値にフォールバックする', () {
      expect(clampVoiceChatPaneWidth(100), MvSize.voiceChatPaneMin);
      expect(clampVoiceChatPaneWidth(900), MvSize.voiceChatPaneMax);
      expect(clampVoiceChatPaneWidth(420), 420.0);
      expect(clampVoiceChatPaneWidth(double.nan), MvSize.voiceChatPane);
    });

    test('利用可能幅が狭い場合は maxAvailable で上限が制限され最小幅を下回らない', () {
      expect(clampVoiceChatPaneWidth(450, maxAvailable: 340), 340.0);
      expect(
        clampVoiceChatPaneWidth(450, maxAvailable: 200),
        MvSize.voiceChatPaneMin,
      );
      expect(clampVoiceChatPaneWidth(double.nan, maxAvailable: 310), 310.0);
    });
  });

  group('NavController voiceChatPane', () {
    test('初期状態は閉じており、トグルと幅変更が正しく反映される', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(navProvider).showVoiceChatPane, isFalse);
      expect(
        container.read(navProvider).voiceChatPaneWidth,
        MvSize.voiceChatPane,
      );

      final notifier = container.read(navProvider.notifier);
      notifier.toggleVoiceChatPane();
      expect(container.read(navProvider).showVoiceChatPane, isTrue);

      notifier.setVoiceChatPaneWidth(440);
      expect(container.read(navProvider).voiceChatPaneWidth, 440.0);

      notifier.setVoiceChatPaneWidth(999);
      expect(
        container.read(navProvider).voiceChatPaneWidth,
        MvSize.voiceChatPaneMax,
      );

      notifier.toggleVoiceChatPane();
      expect(container.read(navProvider).showVoiceChatPane, isFalse);
    });

    test('MainView.voice でスレッドを開くとサイドペインが開き、閉じるとスレッドがクリアされる', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(navProvider.notifier);
      notifier.openRoom('!voice:example.org', view: MainView.voice);
      expect(container.read(navProvider).showVoiceChatPane, isFalse);

      notifier.openThread(r'$root1');
      final opened = container.read(navProvider);
      expect(opened.showVoiceChatPane, isTrue);
      expect(opened.threadRootId, r'$root1');

      notifier.closeThread();
      final afterCloseThread = container.read(navProvider);
      expect(afterCloseThread.showVoiceChatPane, isTrue);
      expect(afterCloseThread.threadRootId, isNull);

      notifier.openThread(r'$root2');
      notifier.setVoiceChatPane(false);
      final afterClosePane = container.read(navProvider);
      expect(afterClosePane.showVoiceChatPane, isFalse);
      expect(afterClosePane.threadRootId, isNull);
      expect(afterClosePane.rightPanel, RightPanel.members);
    });

    test('全画面チャットでスレッドを開いたあと閉じた状態のボイス画面へ戻るとスレッドがクリアされる', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(navProvider.notifier);
      notifier.openRoom('!voice:example.org', view: MainView.chat);
      notifier.openThread(r'$root1');
      expect(container.read(navProvider).threadRootId, r'$root1');
      expect(container.read(navProvider).rightPanel, RightPanel.thread);

      notifier.setMainView(MainView.voice);
      final backToVoice = container.read(navProvider);
      expect(backToVoice.showVoiceChatPane, isFalse);
      expect(backToVoice.threadRootId, isNull);
      expect(backToVoice.rightPanel, RightPanel.members);
    });
  });
}
