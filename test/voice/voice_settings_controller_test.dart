// VoiceSettingsController のデバイス列挙・検索と失敗時フォールバックのテスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/controller/voice_audio_output_controller.dart';
import 'package:sardry/features/voice/controller/voice_mic_meter_controller.dart';
import 'package:sardry/features/voice/controller/voice_settings_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';

VoiceSettingsController _createController({
  Future<List<lk.MediaDevice>> Function()? audioInputs,
  Future<List<lk.MediaDevice>> Function()? audioOutputs,
  Future<List<lk.MediaDevice>> Function()? enumerateAudioDevices,
  bool Function()? isAudioBackendAvailable,
}) {
  const settings = AudioSettings();
  return VoiceSettingsController(
    settings: () => settings,
    setSettings: (_) {},
    broadcastSettings: () => const BroadcastSettings(),
    setBroadcastSettings: (_) {},
    micMeter: VoiceMicMeterController(
      settings: () => settings,
      isNeeded: () => false,
      isTransmitting: () => false,
      onTransmitStateChanged: () {},
      onSpeakingChanged: () {},
    ),
    state: () => const VoiceCallState(),
    emit: (_) {},
    isSelfMuted: () => false,
    isDeafened: () => false,
    isGateOpen: () => true,
    lkRoom: () => null,
    micTrack: () => null,
    allLkRooms: () => const [],
    applyOwnKeyIndex: () async {},
    applyTransmit: () async {},
    applyNoiseSuppressionToAllRooms: () async {},
    rebuildParticipants: () {},
    activeOrStartingCameraFacing: () => null,
    setCameraEnabled: (_) async {},
    cameraActive: () => false,
    applyCameraEncoding: (_) async {},
    screenShareSharing: () => false,
    applyScreenShareEncoding: (_) async {},
    audioOutput: VoiceAudioOutputController(
      findDevice: (_, {required input}) async => null,
    ),
    audioInputs: audioInputs,
    audioOutputs: audioOutputs,
    enumerateAudioDevices: enumerateAudioDevices,
    isAudioBackendAvailable: isAudioBackendAvailable ?? () => true,
  );
}

void main() {
  test('listAudioDevices は入出力デバイスだけを変換して返す', () async {
    final controller = _createController(
      enumerateAudioDevices: () async => const [
        lk.MediaDevice('mic-1', '内蔵マイク', 'audioinput', 'g1'),
        lk.MediaDevice('speaker-1', 'スピーカー', 'audiooutput', null),
        lk.MediaDevice('cam-1', 'カメラ', 'videoinput', 'g2'),
      ],
    );

    final devices = await controller.listAudioDevices();
    expect(devices.map((d) => d.id), ['mic-1', 'speaker-1']);
    expect(devices.map((d) => d.isInput), [true, false]);
    expect(devices.first.label, '内蔵マイク');
  });

  test('listAudioDevices は列挙が例外でも空リストにフォールバックする', () async {
    final controller = _createController(
      enumerateAudioDevices: () async => throw StateError('denied'),
    );

    expect(await controller.listAudioDevices(), isEmpty);
  });

  test('findDevice は入力・出力それぞれから一致するデバイスを返す', () async {
    const mic = lk.MediaDevice('mic-1', '内蔵マイク', 'audioinput', null);
    const speaker = lk.MediaDevice('speaker-1', 'スピーカー', 'audiooutput', null);
    final controller = _createController(
      audioInputs: () async => const [mic],
      audioOutputs: () async => const [speaker],
    );

    expect(await controller.findDevice('mic-1', input: true), mic);
    expect(await controller.findDevice('speaker-1', input: false), speaker);
    expect(await controller.findDevice('unknown', input: true), isNull);
  });

  test('findDevice は検索が例外でも null にフォールバックする', () async {
    final controller = _createController(
      audioInputs: () async => throw StateError('denied'),
      audioOutputs: () async => throw StateError('denied'),
    );

    expect(await controller.findDevice('mic-1', input: true), isNull);
    expect(await controller.findDevice('speaker-1', input: false), isNull);
  });
}
