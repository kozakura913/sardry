// 左サイドバーのボイスチャット参加者右クリック（長押し）メニューのウィジェットテスト。

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/shell/room_sidebar.dart';
import 'package:sardry/features/shell/voice_participant_row.dart';
import 'package:sardry/features/spaces/space_tree.dart';
import 'package:sardry/features/voice/ui/participant_volume_popover.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

class _MockVoiceController extends Mock implements VoiceController {}

const _roomId = '!voice:example.org';
const _otherRoomId = '!other-voice:example.org';

VoiceParticipant _p(
  String name, {
  String deviceId = 'DEV',
  double volume = kDefaultParticipantVolume,
  bool isLocal = false,
  bool noiseSuppression = false,
}) => VoiceParticipant(
  userId: '@$name:example.org',
  deviceId: deviceId,
  displayName: name,
  volume: volume,
  isLocal: isLocal,
  noiseSuppression: noiseSuppression,
);

Future<void> _pump(
  WidgetTester tester, {
  required VoiceController controller,
  required List<VoiceParticipant> participants,
  required VoiceCallState call,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        voiceControllerProvider.overrideWithValue(controller),
        voiceCallStateProvider.overrideWith((ref) => Stream.value(call)),
        roomVoiceParticipantsProvider(_roomId)
            .overrideWith((ref) => Stream.value(participants)),
      ],
      child: MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: SizedBox(
            width: 240,
            child: VoiceRoomTile(
              entry: RoomEntry(
                roomId: _roomId,
                name: '雑談ボイス',
                kind: RoomKind.voice,
                joined: true,
              ),
              selected: false,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  late _MockVoiceController vc;

  setUp(() {
    vc = _MockVoiceController();
    when(() => vc.setParticipantVolume(any(), any(), any()))
        .thenAnswer((_) async {});
    when(() => vc.setParticipantNoiseSuppression(any(), any(), any()))
        .thenAnswer((_) async {});
  });

  const activeCall = VoiceCallState(
    roomId: _roomId,
    status: VoiceConnectionStatus.connected,
  );

  testWidgets('参加中ルームのリモート参加者を右クリックすると音量・ミュート・ノイズ除去を調整できる', (tester) async {
    await _pump(
      tester,
      controller: vc,
      participants: [_p('alice', volume: 1.5)],
      call: activeCall,
    );

    await tester.tap(
      find.byType(VoiceParticipantRow),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();

    expect(find.byType(ParticipantVolumePopover), findsOneWidget);
    expect(find.text('150%'), findsOneWidget);

    // スライダーの右端（200%）をタップ。
    final sliderRect = tester.getRect(find.byType(Slider));
    await tester.tapAt(Offset(sliderRect.right - 2, sliderRect.center.dy));
    await tester.pumpAndSettle();
    verify(() => vc.setParticipantVolume('@alice:example.org', 'DEV', 2.0))
        .called(1);

    // 100% リセット。
    await tester.tap(find.text('100%'));
    await tester.pumpAndSettle();
    verify(() => vc.setParticipantVolume('@alice:example.org', 'DEV', 1.0))
        .called(1);

    // ローカルミュート ON/OFF。
    await tester.tap(find.text('ローカルミュート（自分だけ消音）'));
    await tester.pumpAndSettle();
    verify(() => vc.setParticipantVolume('@alice:example.org', 'DEV', 0.0))
        .called(1);

    await tester.tap(find.text('ローカルミュート（自分だけ消音）'));
    await tester.pumpAndSettle();
    verify(() => vc.setParticipantVolume('@alice:example.org', 'DEV', 1.0))
        .called(1);

    // ノイズ除去 ON。
    await tester.tap(
      find.byKey(const Key('participantPopover.noiseSuppression')),
    );
    await tester.pumpAndSettle();
    verify(
      () =>
          vc.setParticipantNoiseSuppression('@alice:example.org', 'DEV', true),
    ).called(1);
  });

  testWidgets('参加中ルームのリモート参加者を長押ししても同じポップオーバーが開く', (tester) async {
    await _pump(
      tester,
      controller: vc,
      participants: [_p('alice')],
      call: activeCall,
    );

    await tester.longPress(find.byType(VoiceParticipantRow));
    await tester.pumpAndSettle();

    expect(find.byType(ParticipantVolumePopover), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
  });

  testWidgets('行の右端余白を右クリックしてもポップオーバーが開く', (tester) async {
    await _pump(
      tester,
      controller: vc,
      participants: [_p('alice')],
      call: activeCall,
    );

    final rowRect = tester.getRect(find.byType(VoiceParticipantRow));
    await tester.tapAt(
      Offset(rowRect.right - 6, rowRect.center.dy),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();

    expect(find.byType(ParticipantVolumePopover), findsOneWidget);
  });

  testWidgets('自分自身の行は右クリック・長押ししてもポップオーバーが開かない', (tester) async {
    await _pump(
      tester,
      controller: vc,
      participants: [_p('me', isLocal: true)],
      call: activeCall,
    );

    await tester.tap(
      find.byType(VoiceParticipantRow),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.byType(ParticipantVolumePopover), findsNothing);

    await tester.longPress(find.byType(VoiceParticipantRow));
    await tester.pumpAndSettle();
    expect(find.byType(ParticipantVolumePopover), findsNothing);
  });

  testWidgets('未参加ルーム（未接続）のリモート参加者は右クリック・長押ししても開かない', (tester) async {
    await _pump(
      tester,
      controller: vc,
      participants: [_p('alice')],
      call: const VoiceCallState(),
    );

    await tester.tap(
      find.byType(VoiceParticipantRow),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.byType(ParticipantVolumePopover), findsNothing);

    await tester.longPress(find.byType(VoiceParticipantRow));
    await tester.pumpAndSettle();
    expect(find.byType(ParticipantVolumePopover), findsNothing);
  });

  testWidgets('別ルーム通話中の未参加ルームのリモート参加者は右クリックしても開かない', (tester) async {
    await _pump(
      tester,
      controller: vc,
      participants: [_p('alice')],
      call: const VoiceCallState(
        roomId: _otherRoomId,
        status: VoiceConnectionStatus.connected,
      ),
    );

    await tester.tap(
      find.byType(VoiceParticipantRow),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.byType(ParticipantVolumePopover), findsNothing);
  });

  testWidgets('複数参加者（同一ユーザー別デバイス含む）では右クリックした行の対象に適用される', (tester) async {
    await _pump(
      tester,
      controller: vc,
      participants: [
        _p('alice', deviceId: 'DEV1'),
        _p('alice', deviceId: 'DEV2'),
        _p('bob', deviceId: 'DEV3'),
      ],
      call: activeCall,
    );

    // 2 行目（alice / DEV2）を右クリックしてローカルミュートする。
    await tester.tap(
      find.byType(VoiceParticipantRow).at(1),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.byType(ParticipantVolumePopover), findsOneWidget);

    await tester.tap(find.text('ローカルミュート（自分だけ消音）'));
    await tester.pumpAndSettle();
    verify(() => vc.setParticipantVolume('@alice:example.org', 'DEV2', 0.0))
        .called(1);
    verifyNever(
      () => vc.setParticipantVolume('@alice:example.org', 'DEV1', any()),
    );
    verifyNever(
      () => vc.setParticipantVolume('@bob:example.org', 'DEV3', any()),
    );
  });

  testWidgets('reconnecting では開き、failed では開かない', (tester) async {
    await _pump(
      tester,
      controller: vc,
      participants: [_p('alice')],
      call: const VoiceCallState(
        roomId: _roomId,
        status: VoiceConnectionStatus.reconnecting,
      ),
    );

    await tester.tap(
      find.byType(VoiceParticipantRow),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.byType(ParticipantVolumePopover), findsOneWidget);

    // ダイアログを閉じて failed 状態で再描画。
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    await _pump(
      tester,
      controller: vc,
      participants: [_p('alice')],
      call: const VoiceCallState(
        roomId: _roomId,
        status: VoiceConnectionStatus.failed,
      ),
    );

    await tester.tap(
      find.byType(VoiceParticipantRow),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.byType(ParticipantVolumePopover), findsNothing);
  });

  testWidgets('モバイル Drawer 内・セーフエリアありでも長押しで画面内にポップオーバーが開く', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);

    final scaffoldKey = GlobalKey<ScaffoldState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          voiceControllerProvider.overrideWithValue(vc),
          voiceCallStateProvider.overrideWith(
            (ref) => Stream.value(activeCall),
          ),
          roomVoiceParticipantsProvider(_roomId)
              .overrideWith((ref) => Stream.value([_p('alice')])),
        ],
        child: MaterialApp(
          theme: buildAppTheme(AppBuiltinThemes.green.dark),
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            key: scaffoldKey,
            drawer: const Drawer(
              child: SafeArea(
                child: VoiceRoomTile(
                  entry: RoomEntry(
                    roomId: _roomId,
                    name: '雑談ボイス',
                    kind: RoomKind.voice,
                    joined: true,
                  ),
                  selected: false,
                ),
              ),
            ),
            body: const SizedBox.shrink(),
          ),
        ),
      ),
    );
    scaffoldKey.currentState!.openDrawer();
    await tester.pumpAndSettle();

    await tester.longPress(find.byType(VoiceParticipantRow));
    await tester.pumpAndSettle();

    expect(find.byType(ParticipantVolumePopover), findsOneWidget);
    final rect = tester.getRect(find.byType(ParticipantVolumePopover));
    expect(rect.left, greaterThanOrEqualTo(8.0));
    expect(rect.top, greaterThanOrEqualTo(44.0 + 8.0));
    expect(rect.right, lessThanOrEqualTo(390.0));
    expect(rect.bottom, lessThanOrEqualTo(844.0 - 34.0));
  });
}
