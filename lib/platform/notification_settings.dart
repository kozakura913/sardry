// 通知の設定（shared_preferences に保存）。

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/logging.dart';

part 'notification_settings.freezed.dart';

@freezed
class NotificationSettings with _$NotificationSettings {
  const NotificationSettings({
    this.enabled = true,
    this.mentionsAndDmsOnly = true,
    this.playSound = true,
    this.closeToTray = true,
  });

  /// 保存済み JSON から復元する。bool 以外の値が入っているフィールドは既定値（true）を使う。
  factory NotificationSettings.fromJson(Map<String, Object?> j) {
    bool flag(String key) {
      final v = j[key];
      if (v is bool) return v;
      if (v != null) {
        log('notifications')
            .fine('通知設定の $key の型が不正なため既定値を使います: ${v.runtimeType}');
      }
      return true;
    }

    return NotificationSettings(
      enabled: flag('enabled'),
      mentionsAndDmsOnly: flag('mentionsAndDmsOnly'),
      playSound: flag('playSound'),
      closeToTray: flag('closeToTray'),
    );
  }

  /// デスクトップ通知・Android 通知を出す。
  final bool enabled;

  /// グループではメンションだけ通知する（DM は常に通知）。
  final bool mentionsAndDmsOnly;
  final bool playSound;

  /// デスクトップ: ウィンドウを閉じてもトレイに残る。
  final bool closeToTray;

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'mentionsAndDmsOnly': mentionsAndDmsOnly,
    'playSound': playSound,
    'closeToTray': closeToTray,
  };
}

const _prefsKey = 'notification_settings.v1';

class NotificationSettingsNotifier extends AsyncNotifier<NotificationSettings> {
  @override
  Future<NotificationSettings> build() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return const NotificationSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        log('notifications').warning('保存された通知設定が JSON オブジェクトではないため既定値を使います');
        return const NotificationSettings();
      }
      return NotificationSettings.fromJson(decoded.cast<String, Object?>());
    } on FormatException catch (e) {
      log('notifications').warning('保存された通知設定の JSON が壊れているため既定値を使います', e);
      return const NotificationSettings();
    }
  }

  Future<void> change(
    NotificationSettings Function(NotificationSettings) f,
  ) async {
    final next = f(state.value ?? const NotificationSettings());
    state = AsyncData(next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(next.toJson()));
  }
}

final notificationSettingsProvider =
    AsyncNotifierProvider<NotificationSettingsNotifier, NotificationSettings>(
      NotificationSettingsNotifier.new,
    );
