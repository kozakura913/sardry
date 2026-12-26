// チャット入力の設定（shared_preferences に保存）。

import 'dart:convert';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/logging.dart';
import '../../l10n/generated/app_localizations.dart';

part 'chat_settings.freezed.dart';

/// メッセージ送信に使うキー操作。
enum SendKeyMode {
  enter,
  ctrlEnter,
  shiftEnter;

  String label(AppLocalizations l10n) => switch (this) {
    SendKeyMode.enter => l10n.sendKeyEnterLabel,
    SendKeyMode.ctrlEnter => l10n.sendKeyCtrlEnterLabel,
    SendKeyMode.shiftEnter => l10n.sendKeyShiftEnterLabel,
  };

  String description(AppLocalizations l10n) => switch (this) {
    SendKeyMode.enter => l10n.sendKeyEnterDescription,
    SendKeyMode.ctrlEnter => l10n.sendKeyCtrlEnterDescription,
    SendKeyMode.shiftEnter => l10n.sendKeyShiftEnterDescription,
  };

  String get shortcutLabel => switch (this) {
    SendKeyMode.enter => 'Enter',
    SendKeyMode.ctrlEnter =>
      defaultTargetPlatform == TargetPlatform.macOS
          ? 'Cmd+Enter'
          : 'Ctrl+Enter',
    SendKeyMode.shiftEnter => 'Shift+Enter',
  };

  static SendKeyMode fromName(Object? raw) {
    if (raw is String) {
      for (final m in values) {
        if (m.name == raw) return m;
      }
    }
    return SendKeyMode.enter;
  }
}

/// キーイベントが現在の送信キー設定の組み合わせに合致するかを判定する（KeyDown / KeyRepeat 両対応）。
///
/// IME 変換中（[isComposing] が true）や Alt 併用時は一致しない。
/// モバイル（[isMobile] が true）では Enter を改行として扱うため、
/// 送信キー設定や修飾キーにかかわらず常に一致しない。
bool matchesSendKeyEvent({
  required KeyEvent event,
  required SendKeyMode mode,
  required bool isComposing,
  required bool shift,
  required bool ctrl,
  required bool alt,
  bool isMobile = false,
}) {
  if (isMobile ||
      (event is! KeyDownEvent && event is! KeyRepeatEvent) ||
      isComposing ||
      alt) {
    return false;
  }
  final isEnter =
      event.logicalKey == LogicalKeyboardKey.enter ||
      event.logicalKey == LogicalKeyboardKey.numpadEnter;
  if (!isEnter) return false;
  return switch (mode) {
    SendKeyMode.enter => !shift && !ctrl,
    SendKeyMode.ctrlEnter => ctrl && !shift,
    SendKeyMode.shiftEnter => shift && !ctrl,
  };
}

/// キーイベントで実際に送信を発火すべきかを判定する（KeyDownEvent のみ）。
///
/// モバイル（[isMobile] が true）では常に送信しない。
bool shouldSendOnKeyEvent({
  required KeyEvent event,
  required SendKeyMode mode,
  required bool isComposing,
  required bool shift,
  required bool ctrl,
  required bool alt,
  bool isMobile = false,
}) =>
    event is KeyDownEvent &&
    matchesSendKeyEvent(
      event: event,
      mode: mode,
      isComposing: isComposing,
      shift: shift,
      ctrl: ctrl,
      alt: alt,
      isMobile: isMobile,
    );

@freezed
class ChatSettings with _$ChatSettings {
  const ChatSettings({this.sendKeyMode = SendKeyMode.enter});

  factory ChatSettings.fromJson(Map<String, Object?> j) =>
      ChatSettings(sendKeyMode: SendKeyMode.fromName(j['sendKeyMode']));

  final SendKeyMode sendKeyMode;

  Map<String, Object?> toJson() => {'sendKeyMode': sendKeyMode.name};
}

const _prefsKey = 'chat_settings.v1';

class ChatSettingsNotifier extends AsyncNotifier<ChatSettings> {
  @override
  Future<ChatSettings> build() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return const ChatSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const ChatSettings();
      return ChatSettings.fromJson(decoded.cast<String, Object?>());
    } on FormatException {
      return const ChatSettings();
    }
  }

  Future<void> change(ChatSettings Function(ChatSettings) f) async {
    final current = state.hasValue
        ? state.requireValue
        : await future.catchError((Object _) => const ChatSettings());
    if (!ref.mounted) return;
    final next = f(current);
    state = AsyncData(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(next.toJson()));
    } catch (e, s) {
      log('chat').warning('チャット設定の保存に失敗しました', e, s);
    }
  }
}

final chatSettingsProvider =
    AsyncNotifierProvider<ChatSettingsNotifier, ChatSettings>(
      ChatSettingsNotifier.new,
    );
