// ルーム名変更の同期追従テスト（VoiceRoomView・VoiceStatusBar・Issue #61）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/shell/voice_status_bar.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/ui/voice_room_view.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockVoiceController extends Mock implements VoiceController {}

class _FixedAudioSettingsNotifier extends AudioSettingsNotifier {
  @override
  Future<AudioSettings> build() async => const AudioSettings();
}

void main() {
  const roomId = '!voice:example.org';

  late _MockClient client;
  late _MockRoom room;
  late _MockVoiceController voiceController;
  late StreamController<int> syncTicks;

  setUpAll(() {
    registerFallbackValue(const RoomId(roomId));
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = _MockClient();
    room = _MockRoom();
    voiceController = _MockVoiceController();
    syncTicks = StreamController<int>.broadcast();

    when(() => room.id).thenReturn(const RoomId(roomId));
    when(() => room.membership).thenReturn(Membership.join);
    when(() => room.isUnread).thenReturn(false);
    when(() => room.hasNewMessages).thenReturn(false);
    when(() => room.notificationCount).thenReturn(0);
    when(() => room.isDirectChat).thenReturn(false);
    when(() => room.highlightCount).thenReturn(0);
    when(() => client.getRoomById(const RoomId(roomId))).thenReturn(room);
  });

  tearDown(() async {
    await syncTicks.close();
  });

  testWidgets('VoiceRoomView は syncTick でルーム名変更を即座に反映する', (tester) async {
    var currentName = '旧ボイスルーム';
    when(() => room.getLocalizedDisplayname()).thenAnswer((_) => currentName);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        syncTickProvider.overrideWith((ref) => syncTicks.stream),
        voiceControllerProvider.overrideWithValue(voiceController),
        voiceCallStateProvider.overrideWith(
          (ref) => Stream.value(const VoiceCallState()),
        ),
        roomVoiceParticipantsProvider(roomId)
            .overrideWith((ref) => Stream.value(const <VoiceParticipant>[])),
        audioSettingsProvider.overrideWith(_FixedAudioSettingsNotifier.new),
        broadcastSettingsProvider.overrideWith(BroadcastSettingsNotifier.new),
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: VoiceRoomView(roomId: roomId)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('旧ボイスルーム'), findsOneWidget);

    currentName = '新ボイスルーム';
    syncTicks.add(1);
    await tester.pumpAndSettle();

    expect(find.text('新ボイスルーム'), findsOneWidget);
    expect(find.text('旧ボイスルーム'), findsNothing);
  });

  testWidgets('VoiceStatusBar は syncTick で通話中ルーム名変更を即座に反映する', (tester) async {
    var currentName = '旧通話ルーム';
    when(() => room.getLocalizedDisplayname()).thenAnswer((_) => currentName);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        syncTickProvider.overrideWith((ref) => syncTicks.stream),
        voiceControllerProvider.overrideWithValue(voiceController),
        voiceCallStateProvider.overrideWith(
          (ref) => Stream.value(
            const VoiceCallState(
              status: VoiceConnectionStatus.connected,
              roomId: roomId,
            ),
          ),
        ),
        audioSettingsProvider.overrideWith(_FixedAudioSettingsNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: VoiceStatusBar()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('旧通話ルーム ・ LiveKit'), findsOneWidget);

    currentName = '新通話ルーム';
    syncTicks.add(1);
    await tester.pumpAndSettle();

    expect(find.text('新通話ルーム ・ LiveKit'), findsOneWidget);
    expect(find.text('旧通話ルーム ・ LiveKit'), findsNothing);
  });
}
