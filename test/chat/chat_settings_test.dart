// ChatSettings の永続化および送信キー判定（Issue #9・送信キー設定）の単体テスト。

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/chat/chat_settings.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  KeyDownEvent keyDown(LogicalKeyboardKey key) => KeyDownEvent(
    physicalKey: PhysicalKeyboardKey.enter,
    logicalKey: key,
    timeStamp: Duration.zero,
  );

  KeyRepeatEvent keyRepeat(LogicalKeyboardKey key) => KeyRepeatEvent(
    physicalKey: PhysicalKeyboardKey.enter,
    logicalKey: key,
    timeStamp: Duration.zero,
  );

  KeyUpEvent keyUp(LogicalKeyboardKey key) => KeyUpEvent(
    physicalKey: PhysicalKeyboardKey.enter,
    logicalKey: key,
    timeStamp: Duration.zero,
  );

  group('ChatSettings JSON / SharedPreferences', () {
    test('JSON で往復でき、未知の値は enter にフォールバックする', () {
      for (final mode in SendKeyMode.values) {
        final s = ChatSettings(sendKeyMode: mode);
        final restored = ChatSettings.fromJson(s.toJson());
        expect(restored.sendKeyMode, mode);
      }

      expect(
        ChatSettings.fromJson(const {'sendKeyMode': 'unknown'}).sendKeyMode,
        SendKeyMode.enter,
      );
      expect(ChatSettings.fromJson(const {}).sendKeyMode, SendKeyMode.enter);
    });

    test('ChatSettingsNotifier が SharedPreferences へ保存・復元する', () async {
      SharedPreferences.setMockInitialValues({});

      final c1 = ProviderContainer();
      addTearDown(c1.dispose);
      expect(
        (await c1.read(chatSettingsProvider.future)).sendKeyMode,
        SendKeyMode.enter,
      );

      await c1
          .read(chatSettingsProvider.notifier)
          .change((s) => s.copyWith(sendKeyMode: SendKeyMode.ctrlEnter));
      expect(
        c1.read(chatSettingsProvider).value?.sendKeyMode,
        SendKeyMode.ctrlEnter,
      );

      final c2 = ProviderContainer();
      addTearDown(c2.dispose);
      expect(
        (await c2.read(chatSettingsProvider.future)).sendKeyMode,
        SendKeyMode.ctrlEnter,
      );
    });

    test('壊れた JSON や Map 以外の JSON が保存されていても既定値にフォールバックする', () async {
      SharedPreferences.setMockInitialValues({'chat_settings.v1': '{broken'});
      final c1 = ProviderContainer();
      addTearDown(c1.dispose);
      expect(
        (await c1.read(chatSettingsProvider.future)).sendKeyMode,
        SendKeyMode.enter,
      );

      SharedPreferences.setMockInitialValues({'chat_settings.v1': '[1, 2]'});
      final c2 = ProviderContainer();
      addTearDown(c2.dispose);
      expect(
        (await c2.read(chatSettingsProvider.future)).sendKeyMode,
        SendKeyMode.enter,
      );
    });
  });

  group('SendKeyMode の表示文言', () {
    final l10n = lookupAppLocalizations(const Locale('ja'));

    test('label はロケールの文言を返す', () {
      expect(SendKeyMode.enter.label(l10n), 'Enter で送信');
      expect(SendKeyMode.ctrlEnter.label(l10n), 'Ctrl+Enter で送信');
      expect(SendKeyMode.shiftEnter.label(l10n), 'Shift+Enter で送信');
    });

    test('description はロケールの文言を返す', () {
      expect(
        SendKeyMode.enter.description(l10n),
        'Enter で送信、Shift+Enter で改行（既定）',
      );
      expect(
        SendKeyMode.ctrlEnter.description(l10n),
        'Ctrl+Enter（macOS では Cmd+Enter）で送信、Enter で改行',
      );
      expect(
        SendKeyMode.shiftEnter.description(l10n),
        'Shift+Enter で送信、Enter で改行',
      );
    });

    test('shortcutLabel は翻訳しないキー名を返す', () {
      expect(SendKeyMode.enter.shortcutLabel, 'Enter');
      expect(SendKeyMode.shiftEnter.shortcutLabel, 'Shift+Enter');
    });
  });

  group('shouldSendOnKeyEvent', () {
    test('IME 変換中 (isComposing == true) はどのモードでも送信しない', () {
      final enter = keyDown(LogicalKeyboardKey.enter);
      for (final mode in SendKeyMode.values) {
        expect(
          shouldSendOnKeyEvent(
            event: enter,
            mode: mode,
            isComposing: true,
            shift: mode == SendKeyMode.shiftEnter,
            ctrl: mode == SendKeyMode.ctrlEnter,
            alt: false,
          ),
          isFalse,
        );
      }
    });

    test('KeyRepeatEvent / KeyUpEvent / Alt 併用 / Enter 以外では送信しない', () {
      expect(
        shouldSendOnKeyEvent(
          event: keyRepeat(LogicalKeyboardKey.enter),
          mode: SendKeyMode.enter,
          isComposing: false,
          shift: false,
          ctrl: false,
          alt: false,
        ),
        isFalse,
      );
      expect(
        matchesSendKeyEvent(
          event: keyRepeat(LogicalKeyboardKey.enter),
          mode: SendKeyMode.enter,
          isComposing: false,
          shift: false,
          ctrl: false,
          alt: false,
        ),
        isTrue,
      );
      expect(
        shouldSendOnKeyEvent(
          event: keyUp(LogicalKeyboardKey.enter),
          mode: SendKeyMode.enter,
          isComposing: false,
          shift: false,
          ctrl: false,
          alt: false,
        ),
        isFalse,
      );
      expect(
        shouldSendOnKeyEvent(
          event: keyDown(LogicalKeyboardKey.enter),
          mode: SendKeyMode.enter,
          isComposing: false,
          shift: false,
          ctrl: false,
          alt: true,
        ),
        isFalse,
      );
      expect(
        shouldSendOnKeyEvent(
          event: keyDown(LogicalKeyboardKey.keyA),
          mode: SendKeyMode.enter,
          isComposing: false,
          shift: false,
          ctrl: false,
          alt: false,
        ),
        isFalse,
      );
    });

    test('SendKeyMode.enter: 修飾なしの Enter / NumpadEnter のみ送信する', () {
      for (final key in [
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.numpadEnter,
      ]) {
        expect(
          shouldSendOnKeyEvent(
            event: keyDown(key),
            mode: SendKeyMode.enter,
            isComposing: false,
            shift: false,
            ctrl: false,
            alt: false,
          ),
          isTrue,
        );
        expect(
          shouldSendOnKeyEvent(
            event: keyDown(key),
            mode: SendKeyMode.enter,
            isComposing: false,
            shift: true,
            ctrl: false,
            alt: false,
          ),
          isFalse,
        );
        expect(
          shouldSendOnKeyEvent(
            event: keyDown(key),
            mode: SendKeyMode.enter,
            isComposing: false,
            shift: false,
            ctrl: true,
            alt: false,
          ),
          isFalse,
        );
      }
    });

    test('SendKeyMode.ctrlEnter: Ctrl+Enter / Ctrl+NumpadEnter のみ送信し Enter / Shift+Enter は送信しない', () {
      for (final key in [
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.numpadEnter,
      ]) {
        final enter = keyDown(key);
        expect(
          shouldSendOnKeyEvent(
            event: enter,
            mode: SendKeyMode.ctrlEnter,
            isComposing: false,
            shift: false,
            ctrl: true,
            alt: false,
          ),
          isTrue,
        );
        expect(
          shouldSendOnKeyEvent(
            event: enter,
            mode: SendKeyMode.ctrlEnter,
            isComposing: false,
            shift: false,
            ctrl: false,
            alt: false,
          ),
          isFalse,
        );
        expect(
          shouldSendOnKeyEvent(
            event: enter,
            mode: SendKeyMode.ctrlEnter,
            isComposing: false,
            shift: true,
            ctrl: false,
            alt: false,
          ),
          isFalse,
        );
        expect(
          shouldSendOnKeyEvent(
            event: enter,
            mode: SendKeyMode.ctrlEnter,
            isComposing: false,
            shift: true,
            ctrl: true,
            alt: false,
          ),
          isFalse,
        );
      }
    });

    test('SendKeyMode.shiftEnter: Shift+Enter / Shift+NumpadEnter のみ送信し Enter / Ctrl+Enter は送信しない', () {
      for (final key in [
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.numpadEnter,
      ]) {
        final enter = keyDown(key);
        expect(
          shouldSendOnKeyEvent(
            event: enter,
            mode: SendKeyMode.shiftEnter,
            isComposing: false,
            shift: true,
            ctrl: false,
            alt: false,
          ),
          isTrue,
        );
        expect(
          shouldSendOnKeyEvent(
            event: enter,
            mode: SendKeyMode.shiftEnter,
            isComposing: false,
            shift: false,
            ctrl: false,
            alt: false,
          ),
          isFalse,
        );
        expect(
          shouldSendOnKeyEvent(
            event: enter,
            mode: SendKeyMode.shiftEnter,
            isComposing: false,
            shift: false,
            ctrl: true,
            alt: false,
          ),
          isFalse,
        );
        expect(
          shouldSendOnKeyEvent(
            event: enter,
            mode: SendKeyMode.shiftEnter,
            isComposing: false,
            shift: true,
            ctrl: true,
            alt: false,
          ),
          isFalse,
        );
      }
    });

    test(
      'モバイル (isMobile == true) では全モード・全キー・全修飾キー・KeyDown/KeyRepeat で送信しない',
      () {
        for (final mode in SendKeyMode.values) {
          for (final key in [
            LogicalKeyboardKey.enter,
            LogicalKeyboardKey.numpadEnter,
          ]) {
            for (final event in [keyDown(key), keyRepeat(key)]) {
              for (final shift in [false, true]) {
                for (final ctrl in [false, true]) {
                  for (final alt in [false, true]) {
                    expect(
                      matchesSendKeyEvent(
                        event: event,
                        mode: mode,
                        isComposing: false,
                        shift: shift,
                        ctrl: ctrl,
                        alt: alt,
                        isMobile: true,
                      ),
                      isFalse,
                      reason:
                          'mode=$mode key=$key event=${event.runtimeType} '
                          'shift=$shift ctrl=$ctrl alt=$alt',
                    );
                    expect(
                      shouldSendOnKeyEvent(
                        event: event,
                        mode: mode,
                        isComposing: false,
                        shift: shift,
                        ctrl: ctrl,
                        alt: alt,
                        isMobile: true,
                      ),
                      isFalse,
                      reason:
                          'mode=$mode key=$key event=${event.runtimeType} '
                          'shift=$shift ctrl=$ctrl alt=$alt',
                    );
                  }
                }
              }
            }
          }
        }
      },
    );
  });
}
