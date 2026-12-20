import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/platform/notification_settings.dart';
import 'package:sardry/platform/notifications.dart';

void main() {
  bool check(
    NotificationSettings s, {
    bool self = false,
    bool dm = false,
    bool highlight = false,
    bool visible = false,
  }) => shouldNotify(
    settings: s,
    fromSelf: self,
    isDirect: dm,
    isHighlight: highlight,
    roomIsOpenAndFocused: visible,
  );

  test('既定: DM とメンションだけ通知する', () {
    const s = NotificationSettings();
    expect(check(s, dm: true), isTrue);
    expect(check(s, highlight: true), isTrue);
    expect(check(s), isFalse);
  });

  test('自分の発言・表示中のルーム・無効時は通知しない', () {
    const s = NotificationSettings();
    expect(check(s, dm: true, self: true), isFalse);
    expect(check(s, dm: true, visible: true), isFalse);
    expect(
      check(const NotificationSettings(enabled: false), dm: true),
      isFalse,
    );
  });

  test('すべて通知する設定ではグループの発言も通知する', () {
    expect(
      check(const NotificationSettings(mentionsAndDmsOnly: false)),
      isTrue,
    );
  });

  test('設定は JSON で往復できる', () {
    const s = NotificationSettings(
      enabled: false,
      mentionsAndDmsOnly: false,
      playSound: false,
      closeToTray: false,
    );
    final r = NotificationSettings.fromJson(s.toJson());
    expect(
      [r.enabled, r.mentionsAndDmsOnly, r.playSound, r.closeToTray],
      [false, false, false, false],
    );
    expect(NotificationSettings.fromJson(const {}).enabled, isTrue);
  });
}
