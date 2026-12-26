// 参加者ごとの音量（0〜200% ゲイン調整）の単体テストおよびウィジェットテスト。

import 'dart:collection';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/controller/voice_audio_control_controller.dart';
import 'package:sardry/features/voice/controller/voice_audio_preferences.dart';
import 'package:sardry/features/voice/controller/voice_mic_meter_controller.dart';
import 'package:sardry/features/voice/participant_audio_settings.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/rtc/matrix_rtc_session.dart';
import 'package:sardry/features/voice/stream_audio_settings.dart';
import 'package:sardry/features/voice/ui/participant_tile.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MockVoiceController extends Mock implements VoiceController {}

class _FakeMicMeterController extends Fake implements VoiceMicMeterController {}

class _FakeMediaStreamTrack extends Fake implements rtc.MediaStreamTrack {
  _FakeMediaStreamTrack(this.id);

  @override
  final String id;

  @override
  bool enabled = true;
}

class _FakeRemoteAudioTrack extends Fake implements lk.RemoteAudioTrack {
  _FakeRemoteAudioTrack(this._mediaStreamTrack);

  final _FakeMediaStreamTrack _mediaStreamTrack;

  @override
  rtc.MediaStreamTrack get mediaStreamTrack => _mediaStreamTrack;

  @override
  Future<void> disable() async {}

  @override
  Future<void> enable() async {}
}

class _FakeRemoteAudioPublication extends Fake
    implements lk.RemoteTrackPublication<lk.RemoteAudioTrack> {
  _FakeRemoteAudioPublication({required this.source, required this.track});

  @override
  final lk.TrackSource source;

  @override
  final lk.RemoteAudioTrack? track;
}

class _FakeRemoteParticipant extends Fake implements lk.RemoteParticipant {
  _FakeRemoteParticipant({
    required this.identity,
    required this.audioTrackPublications,
  });

  @override
  final String identity;

  @override
  final List<lk.RemoteTrackPublication<lk.RemoteAudioTrack>>
  audioTrackPublications;
}

class _FakeRoom extends Fake implements lk.Room {
  _FakeRoom(Map<String, lk.RemoteParticipant> participants)
    : remoteParticipants = UnmodifiableMapView(participants);

  @override
  final UnmodifiableMapView<String, lk.RemoteParticipant> remoteParticipants;
}

class _InMemoryStreamAudioSettingsStore extends StreamAudioSettingsStore {
  Map<String, StreamAudioSettings> saved = const {};

  @override
  Future<Map<String, StreamAudioSettings>> load() async => saved;

  @override
  Future<void> save(Map<String, StreamAudioSettings> settings) async {
    saved = Map<String, StreamAudioSettings>.from(settings);
  }
}

class _InMemoryParticipantNoiseSuppressionStore
    extends ParticipantNoiseSuppressionStore {
  Map<String, bool> saved = const {};

  @override
  Future<Map<String, bool>> load() async => saved;

  @override
  Future<void> save(Map<String, bool> overrides) async {
    saved = Map<String, bool>.from(overrides);
  }
}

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

  group('participantVolumeToLinearGain', () {
    test('減衰域は 3 乗カーブ、ブースト域は線形に変換し境界外はクランプする', () {
      expect(participantVolumeToLinearGain(-0.5), 0.0);
      expect(participantVolumeToLinearGain(0.0), 0.0);
      expect(participantVolumeToLinearGain(0.1), closeTo(0.001, 1e-9));
      expect(participantVolumeToLinearGain(0.25), closeTo(0.015625, 1e-9));
      expect(participantVolumeToLinearGain(0.5), closeTo(0.125, 1e-9));
      expect(participantVolumeToLinearGain(1.0), 1.0);
      expect(participantVolumeToLinearGain(1.5), 1.5);
      expect(participantVolumeToLinearGain(2.0), 2.0);
      expect(participantVolumeToLinearGain(3.0), 2.0);
      expect(participantVolumeToLinearGain(double.infinity), 2.0);
      expect(participantVolumeToLinearGain(double.negativeInfinity), 0.0);
      expect(participantVolumeToLinearGain(double.nan), 1.0);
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

    test('リモート音声適用時に知覚音量をリニアゲインへ変換して渡す', () async {
      final appliedVolumes = <double>[];
      final appliedNsVolumes = <({bool enabled, double volume})>[];
      final vc = VoiceController(
        client,
        settings: const AudioSettings(joinMuteMode: VoiceJoinMuteMode.none),
        applyRemoteVolume: (volume, _) async => appliedVolumes.add(volume),
        applyRemoteNoiseSuppression: (enabled, _, {double volume = 1.0}) async {
          appliedNsVolumes.add((enabled: enabled, volume: volume));
          return enabled;
        },
      );
      addTearDown(vc.dispose);

      // マイク音声（50% = 0.5 → リニア 0.125）、RNNoise OFF。
      await vc.setParticipantVolume('@bob:example.org', 'BBB', 0.5);
      final micTrack = _FakeRemoteAudioTrack(_FakeMediaStreamTrack('mic'));
      await vc.applyRemoteAudioForTest(
        '@bob:example.org:BBB',
        micTrack,
        source: lk.TrackSource.microphone,
      );
      expect(appliedNsVolumes, [(enabled: false, volume: 0.125)]);
      expect(appliedVolumes, [0.125]);

      // マイク音声（150% = 1.5 → リニア 1.5）、RNNoise ON。
      appliedVolumes.clear();
      appliedNsVolumes.clear();
      await vc.setParticipantVolume('@bob:example.org', 'BBB', 1.5);
      await vc.setParticipantNoiseSuppression('@bob:example.org', 'BBB', true);
      await vc.applyRemoteAudioForTest(
        '@bob:example.org:BBB',
        micTrack,
        source: lk.TrackSource.microphone,
      );
      expect(appliedNsVolumes, [(enabled: true, volume: 1.5)]);
      expect(appliedVolumes, isEmpty);

      // ルーム内の実トラックに対して setParticipantVolume / setStreamAudioVolume /
      // setParticipantNoiseSuppression が直接リニアゲインを適用し、
      // 永続化には知覚音量がそのまま保存されることを検証する。
      final directVolumes = <({String? trackId, double volume})>[];
      final directNs = <({String? trackId, bool enabled, double volume})>[];
      const streamId = '@bob:example.org|BBB|screenShare';
      final streamStore = _InMemoryStreamAudioSettingsStore();
      final nsStore = _InMemoryParticipantNoiseSuppressionStore();
      final roomMicTrack = _FakeRemoteAudioTrack(
        _FakeMediaStreamTrack('room-mic'),
      );
      final roomScreenTrack = _FakeRemoteAudioTrack(
        _FakeMediaStreamTrack('room-screen'),
      );
      final fakeRoom = _FakeRoom({
        '@bob:example.org:BBB': _FakeRemoteParticipant(
          identity: '@bob:example.org:BBB',
          audioTrackPublications: [
            _FakeRemoteAudioPublication(
              source: lk.TrackSource.microphone,
              track: roomMicTrack,
            ),
            _FakeRemoteAudioPublication(
              source: lk.TrackSource.screenShareAudio,
              track: roomScreenTrack,
            ),
          ],
        ),
      });
      final prefs = VoiceAudioPreferences(
        streamAudioSettingsStore: streamStore,
        participantNoiseSuppressionStore: nsStore,
        applyStreamAudioToRooms: (_) async {},
        syncTrackSubscriptions: () {},
        rebuildParticipants: () {},
        isDeafened: () => false,
        applyNoiseSuppressionToUserRooms: (_) async {},
      );
      final audioControl = VoiceAudioControlController(
        audioPreferences: prefs,
        micMeter: _FakeMicMeterController(),
        deafenedAttribute: 'deafened',
        settings: () =>
            const AudioSettings(joinMuteMode: VoiceJoinMuteMode.none),
        state: () => const VoiceCallState(),
        emit: (_) {},
        allLkRooms: () => [fakeRoom],
        lkRoom: () => fakeRoom,
        micTrack: () => null,
        keyForIdentity: (id) => id.replaceFirst(':BBB', '|BBB'),
        watchedStreamIds: () => const {streamId},
        generation: () => 0,
        applyOwnKeyIndex: () async {},
        syncTrackSubscriptions: () {},
        rebuildParticipants: () {},
        applyRemoteVolume: (volume, track) async =>
            directVolumes.add((trackId: track.id, volume: volume)),
        applyRemoteNoiseSuppression:
            (enabled, track, {double volume = 1.0}) async {
              directNs.add((
                trackId: track.id,
                enabled: enabled,
                volume: volume,
              ));
              return enabled;
            },
      );

      // setParticipantVolume はマイクのみにリニアゲインを適用し、配信音声へは影響しない。
      await audioControl.setParticipantVolume('@bob:example.org', 'BBB', 0.5);
      await audioControl.setParticipantVolume('@bob:example.org', 'BBB', 1.5);
      await audioControl.setParticipantVolume('@bob:example.org', 'BBB', 0.0);
      expect(directVolumes, [
        (trackId: 'room-mic', volume: 0.125),
        (trackId: 'room-mic', volume: 1.5),
        (trackId: 'room-mic', volume: 0.0),
      ]);

      // ノイズ除去切替時も変換済みリニアゲインで再適用される。
      directVolumes.clear();
      directNs.clear();
      await audioControl.setParticipantVolume('@bob:example.org', 'BBB', 0.5);
      directVolumes.clear();
      await audioControl.setParticipantNoiseSuppression(
        '@bob:example.org',
        'BBB',
        true,
      );
      expect(directNs, [(trackId: 'room-mic', enabled: true, volume: 0.125)]);
      expect(directVolumes, isEmpty);

      // setStreamAudioVolume は配信音声のみにリニアゲインを適用し、知覚音量を永続化する。
      directVolumes.clear();
      await audioControl.setStreamAudioVolume(streamId, 0.5);
      await prefs.flushStreamAudioSave();
      expect(directVolumes, [(trackId: 'room-screen', volume: 0.125)]);
      expect(streamStore.saved[streamId]?.volume, 0.5);

      directVolumes.clear();
      await audioControl.setStreamAudioVolume(streamId, 1.5);
      await prefs.flushStreamAudioSave();
      expect(directVolumes, [(trackId: 'room-screen', volume: 1.5)]);
      expect(streamStore.saved[streamId]?.volume, 1.5);
      await prefs.flushParticipantNoiseSuppressionSave();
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
      expect(slider.activeColor, AppBuiltinThemes.green.dark.warning);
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
