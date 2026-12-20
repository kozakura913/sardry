// 認証ゲート（SardryApp）のウィジェットテスト用の共通モックとヘルパー。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/e2ee/key_backup.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/ptt_service.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';

class MockClient extends Mock implements Client {}

class MockEvent extends Mock implements Event {}

class MockVoiceController extends Mock implements VoiceController {}

class MockPttService extends Mock implements PttService {}

class FakeDb extends Fake implements DatabaseApi {}

class FakeAudioSettings extends Fake implements AudioSettings {}

class FakeBroadcastSettings extends Fake implements BroadcastSettings {}

const readyCrypto = CryptoSetupInfo(
  status: CryptoSetupStatus.ready,
  hasSsss: false,
  hasKeyBackup: false,
  hasOtherDevices: false,
);

void registerAuthGateFallbacks() {
  registerFallbackValue(FakeAudioSettings());
  registerFallbackValue(FakeBroadcastSettings());
}

MockClient mockClient(Client realClient) {
  final client = MockClient();
  when(() => client.isLogged()).thenReturn(true);
  when(() => client.onUiaRequest).thenReturn(realClient.onUiaRequest);
  when(() => client.onKeyVerificationRequest)
      .thenReturn(realClient.onKeyVerificationRequest);
  when(() => client.onSync).thenReturn(realClient.onSync);
  when(() => client.onRoomState).thenReturn(realClient.onRoomState);
  when(() => client.onLoginStateChanged)
      .thenReturn(realClient.onLoginStateChanged);
  when(() => client.rooms).thenReturn([]);
  when(() => client.userID).thenReturn(const UserId('@a:example.org'));
  when(() => client.homeserver).thenReturn(Uri.parse('https://example.org'));
  when(() => client.encryption).thenReturn(null);
  when(() => client.encryptionEnabled).thenReturn(false);
  when(() => client.fetchOwnProfile()).thenAnswer(
    (_) async =>
        Profile(userId: const UserId('@a:example.org'), displayName: 'A'),
  );
  return client;
}

MockPttService mockPttService() {
  final ptt = MockPttService();
  when(
    () => ptt.configure(
      keyName: any(named: 'keyName'),
      enabled: any(named: 'enabled'),
    ),
  ).thenAnswer((_) async {});
  when(() => ptt.dispose()).thenAnswer((_) async {});
  return ptt;
}

MockVoiceController mockVoice() {
  final voice = MockVoiceController();
  when(() => voice.state).thenReturn(const VoiceCallState());
  when(() => voice.stateStream).thenAnswer((_) => const Stream.empty());
  when(() => voice.settings).thenReturn(const AudioSettings());
  when(() => voice.broadcastSettings).thenReturn(const BroadcastSettings());
  when(() => voice.autoWatchVideoStreams).thenReturn(false);
  when(() => voice.updateSettings(any())).thenAnswer((_) async {});
  when(() => voice.updateBroadcastSettings(any())).thenAnswer((_) async {});
  when(() => voice.dispose()).thenAnswer((_) async {});
  return voice;
}

/// 認証ゲートのテスト用に ProviderContainer を組み立てる。
ProviderContainer createAuthGateContainer({
  required MockClient client,
  required LoginState initialLoginState,
  StreamController<LoginState>? loginController,
  Future<CryptoSetupInfo> Function()? loadCrypto,
  VoiceController Function()? createVoice,
  MockPttService? pttService,
}) {
  final ptt = pttService ?? mockPttService();
  return ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(client),
      loginStateProvider.overrideWith((ref) async* {
        yield initialLoginState;
        final stream = loginController?.stream;
        if (stream != null) yield* stream;
      }),
      cryptoSetupInfoProvider.overrideWith(
        (ref) => loadCrypto?.call() ?? Future.value(readyCrypto),
      ),
      voiceControllerProvider.overrideWith((ref) {
        final voice = createVoice?.call() ?? mockVoice();
        ref.onDispose(() => unawaited(voice.dispose()));
        return voice;
      }),
      pttServiceProvider.overrideWith((ref) {
        ref.onDispose(() => unawaited(ptt.dispose()));
        return ptt;
      }),
    ],
  );
}
