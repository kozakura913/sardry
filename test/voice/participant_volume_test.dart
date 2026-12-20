// 参加者ごとの音量（0〜200% ゲイン調整）の単体テストおよびウィジェットテスト。

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/rtc/matrix_rtc_session.dart';
import 'package:sardry/features/voice/ui/participant_tile.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MockVoiceController extends Mock implements VoiceController {}

const _roomId = '!voice:example.org';

Map<String, Object?> _member(String userId, String name) => {
  'type': 'm.room.member',
  'state_key': userId,
  'sender': userId,
  'event_id': '\$m_$userId',
  'origin_server_ts': 1,
  'content': {'membership': 'join', 'displayname': name},
};

Map<String, Object?> _callMember(
  String userId,
  String deviceId, {
  required int ts,
}) => {
  'type': kCallMemberEventType,
  'state_key': '_${userId}_${deviceId}_m.call',
  'sender': userId,
  'event_id': '\$c_${userId}_$deviceId$ts',
  'origin_server_ts': ts,
  'content': buildSessionMembershipContent(
    userId: userId,
    deviceId: deviceId,
    transports: [
      RtcTransport.livekit(
        livekitServiceUrl: 'https://livekit-jwt.call.matrix.org',
      ),
    ],
    expires: 600000,
  ),
};

Widget _wrapPopoverTest({
  required VoiceParticipant participant,
  required VoiceController controller,
}) => ProviderScope(
  overrides: [voiceControllerProvider.overrideWithValue(controller)],
  child: MaterialApp(
    theme: buildMvTheme(),
    locale: const Locale('ja'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 200,
          height: 180,
          child: ParticipantTile(participant: participant),
        ),
      ),
    ),
  ),
);

void main() {
  group('clampParticipantVolume', () {
    test('0.0〜2.0 の範囲にクランプされ NaN は既定値にフォールバックする', () {
      expect(clampParticipantVolume(-0.5), kMinParticipantVolume);
      expect(clampParticipantVolume(0.0), 0.0);
      expect(clampParticipantVolume(1.0), kDefaultParticipantVolume);
      expect(clampParticipantVolume(1.5), 1.5);
      expect(clampParticipantVolume(2.0), kMaxParticipantVolume);
      expect(clampParticipantVolume(3.5), kMaxParticipantVolume);
      expect(clampParticipantVolume(double.nan), kDefaultParticipantVolume);
    });
  });

  group('VoiceController.setParticipantVolume', () {
    late Client client;

    setUpAll(sqfliteFfiInit);

    setUp(() async {
      client = Client(
        'volume-test',
        database: await MatrixSdkDatabase.init(
          'volume_test_${DateTime.now().microsecondsSinceEpoch}',
          database: await databaseFactoryFfi.openDatabase(
            ':memory:',
            options: OpenDatabaseOptions(singleInstance: false),
          ),
          sqfliteFactory: databaseFactoryFfi,
        ),
      );
    });

    tearDown(() async {
      await client.dispose(closeDatabase: true);
    });

    test('0〜200% のゲイン値を保持し範囲外は 0.0〜2.0 にクランプする', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final vc = VoiceController(client);
      addTearDown(vc.dispose);

      await client.handleSync(
        SyncUpdate.fromJson({
          'next_batch': '1',
          'rooms': {
            'join': {
              _roomId: {
                'state': {
                  'events': [
                    {
                      'type': 'm.room.create',
                      'state_key': '',
                      'sender': '@alice:example.org',
                      'event_id': r'$create',
                      'origin_server_ts': 1,
                      'content': {'type': kCallRoomType, 'room_version': '10'},
                    },
                    _member('@alice:example.org', 'Alice'),
                    _callMember('@alice:example.org', 'AAA', ts: now - 1000),
                  ],
                },
                'timeline': {'events': <Object?>[]},
              },
            },
          },
        }),
      );

      final room = client.getRoomById(const RoomId(_roomId))!;
      expect(vc.roomParticipants(room).single.volume, 1.0);

      await vc.setParticipantVolume('@alice:example.org', 'AAA', 1.5);
      expect(vc.roomParticipants(room).single.volume, 1.5);

      await vc.setParticipantVolume('@alice:example.org', 'AAA', 2.0);
      expect(vc.roomParticipants(room).single.volume, 2.0);

      await vc.setParticipantVolume('@alice:example.org', 'AAA', 2.5);
      expect(vc.roomParticipants(room).single.volume, 2.0);

      await vc.setParticipantVolume('@alice:example.org', 'AAA', -0.2);
      expect(vc.roomParticipants(room).single.volume, 0.0);
    });
  });

  group('ParticipantTile 音量ポップオーバー', () {
    late _MockVoiceController vc;

    setUp(() {
      vc = _MockVoiceController();
      when(() => vc.setParticipantVolume(any(), any(), any()))
          .thenAnswer((_) async {});
      when(() => vc.setParticipantNoiseSuppression(any(), any(), any()))
          .thenAnswer((_) async {});
    });

    const remoteParticipant = VoiceParticipant(
      userId: '@bob:example.org',
      deviceId: 'BBB',
      displayName: 'Bob',
      volume: 1.5,
    );

    testWidgets('0〜200% のスライダー表示・ゲイン調整・100% リセットができる', (tester) async {
      await tester.pumpWidget(
        _wrapPopoverTest(participant: remoteParticipant, controller: vc),
      );

      await tester.tap(
        find.byType(ParticipantTile),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();

      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.min, 0.0);
      expect(slider.max, 2.0);
      expect(slider.value, 1.5);
      expect(find.text('150%'), findsOneWidget);

      // スライダーの右端（200%）をタップ。
      final sliderRect = tester.getRect(find.byType(Slider));
      await tester.tapAt(Offset(sliderRect.right - 2, sliderRect.center.dy));
      await tester.pumpAndSettle();

      expect(find.text('200%'), findsNWidgets(2)); // 現在値 + 目盛りラベル
      verify(() => vc.setParticipantVolume('@bob:example.org', 'BBB', 2.0))
          .called(1);

      // 目盛りの 100% をタップして等倍にリセット。
      await tester.tap(find.text('100%'));
      await tester.pumpAndSettle();

      expect(tester.widget<Slider>(find.byType(Slider)).value, 1.0);
      verify(() => vc.setParticipantVolume('@bob:example.org', 'BBB', 1.0))
          .called(1);
    });

    testWidgets('ローカルミュート ON/OFF で 100% 超のゲイン値が保持される', (tester) async {
      await tester.pumpWidget(
        _wrapPopoverTest(participant: remoteParticipant, controller: vc),
      );

      await tester.tap(
        find.byType(ParticipantTile),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();

      // ミュート ON → 0.0 を適用。
      await tester.tap(find.text('ローカルミュート（自分だけ消音）'));
      await tester.pumpAndSettle();
      verify(() => vc.setParticipantVolume('@bob:example.org', 'BBB', 0.0))
          .called(1);

      // ミュート OFF → 元の 1.5 に復帰。
      await tester.tap(find.text('ローカルミュート（自分だけ消音）'));
      await tester.pumpAndSettle();
      verify(() => vc.setParticipantVolume('@bob:example.org', 'BBB', 1.5))
          .called(1);
    });

    testWidgets('初期音量 0.0 はミュート扱いになりスライダー・100% リセットが無効', (tester) async {
      const mutedParticipant = VoiceParticipant(
        userId: '@bob:example.org',
        deviceId: 'BBB',
        displayName: 'Bob',
        volume: 0.0,
      );
      await tester.pumpWidget(
        _wrapPopoverTest(participant: mutedParticipant, controller: vc),
      );

      await tester.tap(
        find.byType(ParticipantTile),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();

      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.onChanged, isNull);
      expect(slider.value, kDefaultParticipantVolume);

      await tester.tap(find.text('100%').last);
      await tester.pumpAndSettle();
      verifyNever(() => vc.setParticipantVolume(any(), any(), any()));
    });

    testWidgets('範囲外の初期音量でもクランプされ 100% 超では警告色になる', (tester) async {
      const overMaxParticipant = VoiceParticipant(
        userId: '@bob:example.org',
        deviceId: 'BBB',
        displayName: 'Bob',
        volume: 3.0,
      );
      await tester.pumpWidget(
        _wrapPopoverTest(participant: overMaxParticipant, controller: vc),
      );

      await tester.tap(
        find.byType(ParticipantTile),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();

      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.value, kMaxParticipantVolume);
      expect(slider.activeColor, MvColors.warning);
    });

    testWidgets('狭い画面サイズでもポップオーバー表示がクラッシュしない', (tester) async {
      tester.view.physicalSize = const Size(250, 170);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapPopoverTest(participant: remoteParticipant, controller: vc),
      );

      await tester.tap(
        find.byType(ParticipantTile),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();

      expect(find.byType(Slider), findsOneWidget);
    });
  });
}
