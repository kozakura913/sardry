// ユーザー単位ノイズ除去（RNNoise）と全ユーザー既定値設定のテスト。

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/participant_audio_settings.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/rtc/matrix_rtc_session.dart';
import 'package:sardry/features/voice/ui/participant_tile.dart';
import 'package:sardry/features/voice/ui/voice_settings_page.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
    theme: buildAppTheme(AppBuiltinThemes.green.dark),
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
  setUpAll(sqfliteFfiInit);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AudioSettings.defaultRemoteNoiseSuppression', () {
    test('既定値は false で JSON 往復と型不正時のフォールバックができる', () {
      const defaults = AudioSettings();
      expect(defaults.defaultRemoteNoiseSuppression, isFalse);

      final enabled = defaults.copyWith(defaultRemoteNoiseSuppression: true);
      final restored = AudioSettings.fromJson(enabled.toJson());
      expect(restored.defaultRemoteNoiseSuppression, isTrue);

      final malformed = AudioSettings.fromJson({
        'defaultRemoteNoiseSuppression': 'yes',
      });
      expect(malformed.defaultRemoteNoiseSuppression, isFalse);
    });
  });

  group('ParticipantNoiseSuppressionStore', () {
    test('ユーザー単位オーバーライドを保存・復元できる', () async {
      const store = ParticipantNoiseSuppressionStore();
      expect(await store.load(), isEmpty);

      await store.save({'@alice:example.org': true, '@bob:example.org': false});
      expect(await store.load(), {
        '@alice:example.org': true,
        '@bob:example.org': false,
      });
    });

    test('壊れた JSON や型不正エントリは例外にせず無視する', () async {
      const store = ParticipantNoiseSuppressionStore();
      SharedPreferences.setMockInitialValues({
        'voice_participant_ns.v1': '{broken json',
      });
      expect(await store.load(), isEmpty);

      SharedPreferences.setMockInitialValues({
        'voice_participant_ns.v1': '{"users":{"@alice:example.org":true,"@bad:example.org":"on","":true}}',
      });
      expect(await store.load(), {'@alice:example.org': true});
    });
  });

  group('VoiceController ユーザー単位ノイズ除去と既定値', () {
    late Client client;

    setUp(() async {
      client = Client(
        'ns-test',
        database: await MatrixSdkDatabase.init(
          'ns_test_${DateTime.now().microsecondsSinceEpoch}',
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

    Future<Room> seedRoom() async {
      final now = DateTime.now().millisecondsSinceEpoch;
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
                    _member('@bob:example.org', 'Bob'),
                    _callMember('@alice:example.org', 'AAA', ts: now - 2000),
                    _callMember('@alice:example.org', 'AA2', ts: now - 1500),
                    _callMember('@bob:example.org', 'BBB', ts: now - 1000),
                  ],
                },
                'timeline': {'events': <Object?>[]},
              },
            },
          },
        }),
      );
      return client.getRoomById(const RoomId(_roomId))!;
    }

    test('既定値と個別オーバーライドの優先順位・永続化・復元が正しく動く', () async {
      final vc = VoiceController(client);
      addTearDown(vc.dispose);
      final room = await seedRoom();

      // 初期状態は全ユーザー false。
      expect(
        vc.roomParticipants(room).every((p) => !p.noiseSuppression),
        isTrue,
      );

      // Alice だけ ON にすると Alice の全デバイスが ON、Bob は OFF。
      await vc.setParticipantNoiseSuppression(
        '@alice:example.org',
        'AAA',
        true,
      );
      final afterAliceOn = vc.roomParticipants(room);
      expect(
        afterAliceOn
            .where((p) => p.userId == '@alice:example.org')
            .every((p) => p.noiseSuppression),
        isTrue,
      );
      expect(
        afterAliceOn
            .singleWhere((p) => p.userId == '@bob:example.org')
            .noiseSuppression,
        isFalse,
      );

      // 全ユーザー既定値を ON にすると Bob も ON になる。
      await vc.updateSettings(
        vc.settings.copyWith(defaultRemoteNoiseSuppression: true),
      );
      expect(
        vc.roomParticipants(room).every((p) => p.noiseSuppression),
        isTrue,
      );

      // 既定値 ON の状態で Bob だけ OFF に上書きできる。
      await vc.setParticipantNoiseSuppression('@bob:example.org', 'BBB', false);
      expect(
        vc
            .roomParticipants(room)
            .singleWhere((p) => p.userId == '@bob:example.org')
            .noiseSuppression,
        isFalse,
      );

      // dispose で保存フラッシュ → 別コントローラで復元できる。
      await vc.dispose();
      final vc2 = VoiceController(
        client,
        settings: const AudioSettings(defaultRemoteNoiseSuppression: true),
      );
      addTearDown(vc2.dispose);
      await vc2.restoreParticipantNoiseSuppressionPreferences();

      expect(
        vc2.effectiveParticipantNoiseSuppression('@alice:example.org'),
        isTrue,
      );
      expect(
        vc2.effectiveParticipantNoiseSuppression('@bob:example.org'),
        isFalse,
      );
    });
  });

  group('ParticipantTile ノイズ除去ポップオーバー＆アイコン非表示', () {
    late _MockVoiceController vc;

    setUp(() {
      vc = _MockVoiceController();
      when(() => vc.setParticipantVolume(any(), any(), any()))
          .thenAnswer((_) async {});
      when(() => vc.setParticipantNoiseSuppression(any(), any(), any()))
          .thenAnswer((_) async {});
    });

    testWidgets('右クリックからノイズ除去を ON/OFF でき、タイル本体にはアイコンを出さない', (tester) async {
      const participant = VoiceParticipant(
        userId: '@bob:example.org',
        deviceId: 'BBB',
        displayName: 'Bob',
        noiseSuppression: true,
      );
      await tester.pumpWidget(
        _wrapPopoverTest(participant: participant, controller: vc),
      );

      // タイル本体に余計なステータスアイコン（ミュート等以外）が出ていないこと。
      expect(find.byType(Icon), findsNothing);

      // 右クリックでポップオーバーを開き、ノイズ除去の初期値が true であることを確認。
      await tester.tap(
        find.byType(ParticipantTile),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();

      final nsTile = tester.widget<CheckboxListTile>(
        find.byKey(const Key('participantPopover.noiseSuppression')),
      );
      expect(nsTile.value, isTrue);

      // OFF → ON の切り替え。
      await tester.tap(
        find.byKey(const Key('participantPopover.noiseSuppression')),
      );
      await tester.pumpAndSettle();
      verify(
        () =>
            vc.setParticipantNoiseSuppression('@bob:example.org', 'BBB', false),
      ).called(1);

      await tester.tap(
        find.byKey(const Key('participantPopover.noiseSuppression')),
      );
      await tester.pumpAndSettle();
      verify(
        () =>
            vc.setParticipantNoiseSuppression('@bob:example.org', 'BBB', true),
      ).called(1);
    });
  });

  group('VoiceSettingsPage 他ユーザーのノイズ除去（既定）', () {
    late _MockVoiceController vc;

    setUp(() {
      vc = _MockVoiceController();
      when(() => vc.settings).thenReturn(const AudioSettings());
      when(() => vc.audioDevicesChanged)
          .thenAnswer((_) => const Stream.empty());
      when(() => vc.inputLevelDb).thenAnswer((_) => const Stream.empty());
      when(() => vc.listAudioDevices()).thenAnswer((_) async => const []);
      when(() => vc.startMicTest()).thenAnswer((_) async {});
      when(() => vc.stopMicTest()).thenAnswer((_) async {});
      when(() => vc.updateSettings(any())).thenAnswer((_) async {});
    });

    setUpAll(() {
      registerFallbackValue(const AudioSettings());
    });

    testWidgets('設定画面から全ユーザーのノイズ除去デフォルト値を切り替えられる', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [voiceControllerProvider.overrideWithValue(vc)],
          child: MaterialApp(
            theme: buildAppTheme(AppBuiltinThemes.green.dark),
            locale: const Locale('ja'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: VoiceSettingsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final toggleFinder = find.byKey(
        const Key('voiceSettings.defaultRemoteNoiseSuppression'),
      );
      await tester.scrollUntilVisible(toggleFinder, 200);
      expect(toggleFinder, findsOneWidget);

      final switchFinder = find.descendant(
        of: toggleFinder,
        matching: find.byType(Switch),
      );
      await tester.ensureVisible(switchFinder);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(switchFinder).value, isFalse);

      await tester.tap(switchFinder);
      await tester.pumpAndSettle();

      expect(tester.widget<Switch>(switchFinder).value, isTrue);
      verify(
        () => vc.updateSettings(
          any(
            that: isA<AudioSettings>().having(
              (s) => s.defaultRemoteNoiseSuppression,
              'defaultRemoteNoiseSuppression',
              isTrue,
            ),
          ),
        ),
      ).called(greaterThanOrEqualTo(1));
    });
  });
}
