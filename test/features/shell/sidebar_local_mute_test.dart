// サイドバーのボイスルーム参加者にローカルミュートを表示するウィジェットテスト（#119）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/app/widgets/mv_avatar.dart';
import 'package:sardry/features/shell/room_sidebar.dart';
import 'package:sardry/features/spaces/space_tree.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

const _roomId = '!voice:example.org';
const _localMute = 'ローカルミュート（自分だけ消音）';

Color? _iconColor(WidgetTester tester, IconData icon) =>
    tester.widget<Icon>(find.byIcon(icon)).color;

bool _hasSpeakingRing(WidgetTester tester) => find
    .byWidgetPredicate((widget) {
      if (widget is! DecoratedBox) return false;
      final decoration = widget.decoration;
      if (decoration is! ShapeDecoration) return false;
      final shape = decoration.shape;
      final side = switch (shape) {
        CircleBorder(:final side) => side,
        RoundedRectangleBorder(:final side) => side,
        _ => null,
      };
      return side?.color == AppBuiltinThemes.green.dark.accentBright &&
          side?.width == 2;
    })
    .evaluate()
    .isNotEmpty;

Future<void> _pump(
  WidgetTester tester,
  List<VoiceParticipant> participants, {
  VoiceCallState call = const VoiceCallState(),
}) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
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

Finder _liveBadgeFinder() => find.ancestor(
  of: find.text('LIVE'),
  matching: find.byWidgetPredicate((widget) {
    if (widget is! Container) return false;
    final decoration = widget.decoration;
    return decoration is BoxDecoration &&
        decoration.color == AppBuiltinThemes.green.dark.danger;
  }),
);

VoiceVideoStream _stream(
  String name, {
  VoiceVideoSource source = VoiceVideoSource.camera,
  bool isLocal = false,
  String deviceId = 'DEV',
}) => VoiceVideoStream(
  streamId: '@$name:example.org|$deviceId|${source.name}',
  userId: '@$name:example.org',
  deviceId: deviceId,
  displayName: name,
  source: source,
  isLocal: isLocal,
);

VoiceCallState _activeCall(List<VoiceVideoStream> streams) => VoiceCallState(
  roomId: _roomId,
  status: VoiceConnectionStatus.connected,
  videoStreams: streams,
);

VoiceParticipant _p(
  String name, {
  double volume = kDefaultParticipantVolume,
  bool isLocal = false,
  bool isSpeaking = false,
  bool isMuted = false,
  bool isDeafened = false,
}) => VoiceParticipant(
  userId: '@$name:example.org',
  deviceId: 'DEV',
  displayName: name,
  volume: volume,
  isLocal: isLocal,
  isSpeaking: isSpeaking,
  isMuted: isMuted,
  isDeafened: isDeafened,
);

void main() {
  testWidgets('ローカルミュートした相手にだけアイコンを出す', (tester) async {
    await _pump(tester, [_p('alice', volume: 0), _p('bob')]);

    expect(find.byTooltip(_localMute), findsOneWidget);
    expect(find.byIcon(Icons.volume_off), findsOneWidget);
    expect(
      _iconColor(tester, Icons.volume_off),
      AppBuiltinThemes.green.dark.danger,
    );
  });

  testWidgets('ローカルミュートした相手が発話中でもアイコンを出し、発話中タグは出さない', (tester) async {
    await _pump(tester, [_p('alice', volume: 0, isSpeaking: true)]);

    expect(find.byIcon(Icons.volume_off), findsOneWidget);
    expect(find.text('発話中'), findsNothing);
  });

  testWidgets('ローカルミュートしていない相手が発話中でも発話中タグは出さない', (tester) async {
    await _pump(tester, [_p('bob', isSpeaking: true)]);

    expect(find.text('発話中'), findsNothing);
    expect(find.byIcon(Icons.volume_off), findsNothing);
    // 発話中の表示は名前の太字とアバターの縁取りで行う。
    final name = tester.widget<Text>(find.text('bob'));
    expect(name.style?.fontWeight, FontWeight.w600);
    expect(_hasSpeakingRing(tester), isTrue);
  });

  testWidgets('発話中の相手でもミュート・スピーカーミュートのアイコンは出す', (tester) async {
    await _pump(tester, [
      _p('alice', isSpeaking: true, isMuted: true),
      _p('carol', isSpeaking: true, isDeafened: true),
    ]);

    expect(find.text('発話中'), findsNothing);
    expect(find.byIcon(Icons.mic_off), findsOneWidget);
    expect(find.byIcon(Icons.headset_off), findsOneWidget);
    expect(
      _iconColor(tester, Icons.mic_off),
      AppBuiltinThemes.green.dark.textSoft,
    );
    expect(
      _iconColor(tester, Icons.headset_off),
      AppBuiltinThemes.green.dark.textSoft,
    );
  });

  testWidgets('ローカルミュートかつ発話中でもマイクミュートアイコンを並べて出す', (tester) async {
    await _pump(tester, [
      _p('alice', volume: 0, isSpeaking: true, isMuted: true),
    ]);

    expect(find.byIcon(Icons.volume_off), findsOneWidget);
    expect(find.byIcon(Icons.mic_off), findsOneWidget);
    expect(
      _iconColor(tester, Icons.volume_off),
      AppBuiltinThemes.green.dark.danger,
    );
    expect(
      _iconColor(tester, Icons.mic_off),
      AppBuiltinThemes.green.dark.textSoft,
    );
    expect(find.text('発話中'), findsNothing);
  });

  testWidgets('相手のマイクミュート・スピーカーミュートと並べて出す', (tester) async {
    await _pump(tester, [
      _p('alice', volume: 0, isMuted: true),
      _p('carol', volume: 0, isDeafened: true),
    ]);

    expect(find.byIcon(Icons.volume_off), findsNWidgets(2));
    expect(find.byIcon(Icons.mic_off), findsOneWidget);
    expect(find.byIcon(Icons.headset_off), findsOneWidget);
  });

  testWidgets('自分自身には出さない', (tester) async {
    await _pump(tester, [_p('me', volume: 0, isLocal: true)]);

    expect(find.byIcon(Icons.volume_off), findsNothing);
  });

  testWidgets('自分自身のミュート・スピーカーミュートは灰色で出す', (tester) async {
    await _pump(tester, [
      _p('me', volume: 0, isLocal: true, isMuted: true),
      _p('me2', volume: 0, isLocal: true, isDeafened: true),
    ]);

    expect(find.byIcon(Icons.volume_off), findsNothing);
    expect(find.byIcon(Icons.mic_off), findsOneWidget);
    expect(find.byIcon(Icons.headset_off), findsOneWidget);
    expect(
      _iconColor(tester, Icons.mic_off),
      AppBuiltinThemes.green.dark.textSoft,
    );
    expect(
      _iconColor(tester, Icons.headset_off),
      AppBuiltinThemes.green.dark.textSoft,
    );
  });

  testWidgets('発話中でもアバターのサイズと参加者行の高さは変わらない', (tester) async {
    await _pump(tester, [_p('bob')]);
    expect(_hasSpeakingRing(tester), isFalse);
    final idleAvatarSize = tester.getSize(find.byType(MvAvatar));
    final idleTileSize = tester.getSize(find.byType(VoiceRoomTile));
    final idleNameTop = tester.getTopLeft(find.text('bob')).dy;

    await _pump(tester, [_p('bob', isSpeaking: true)]);
    expect(_hasSpeakingRing(tester), isTrue);
    final speakingAvatarSize = tester.getSize(find.byType(MvAvatar));
    final speakingTileSize = tester.getSize(find.byType(VoiceRoomTile));
    final speakingNameTop = tester.getTopLeft(find.text('bob')).dy;

    expect(idleAvatarSize, const Size(22, 22));
    expect(speakingAvatarSize, idleAvatarSize);
    expect(speakingTileSize, idleTileSize);
    expect(speakingNameTop, idleNameTop);
  });

  testWidgets('カメラ配信中の参加者に赤い LIVE バッジを出す', (tester) async {
    await _pump(tester, [
      _p('alice', isSpeaking: true),
    ], call: _activeCall([_stream('alice')]));

    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('発話中'), findsNothing);
    final badge = _liveBadgeFinder();
    expect(badge, findsOneWidget);
    final text = tester.widget<Text>(find.text('LIVE'));
    expect(
      text.style?.color,
      buildAppTheme(AppBuiltinThemes.green.dark).colorScheme.onError,
    );
    expect(text.style?.fontWeight, FontWeight.w800);
    expect(tester.getSize(badge).height, lessThanOrEqualTo(22));
  });

  testWidgets('画面共有中の参加者にも LIVE バッジを出す', (tester) async {
    await _pump(
      tester,
      [_p('alice')],
      call: _activeCall([
        _stream('alice', source: VoiceVideoSource.screenShare),
      ]),
    );

    expect(find.text('LIVE'), findsOneWidget);
  });

  testWidgets('自分自身の配信にも LIVE バッジを出す', (tester) async {
    await _pump(tester, [
      _p('me', isLocal: true),
    ], call: _activeCall([_stream('me', isLocal: true)]));

    expect(find.text('LIVE'), findsOneWidget);
  });

  testWidgets('配信していない参加者には LIVE バッジを出さない', (tester) async {
    await _pump(tester, [
      _p('alice'),
      _p('bob'),
    ], call: _activeCall([_stream('alice')]));

    expect(find.text('LIVE'), findsOneWidget);
    expect(
      find.descendant(
        of: find.ancestor(of: find.text('bob'), matching: find.byType(Row)),
        matching: find.text('LIVE'),
      ),
      findsNothing,
    );
  });

  testWidgets('別ルームの配信では LIVE バッジを出さない', (tester) async {
    await _pump(
      tester,
      [_p('alice')],
      call: const VoiceCallState(
        roomId: '!other:example.org',
        status: VoiceConnectionStatus.connected,
        videoStreams: [
          VoiceVideoStream(
            streamId: '@alice:example.org|DEV|camera',
            userId: '@alice:example.org',
            deviceId: 'DEV',
            displayName: 'alice',
            source: VoiceVideoSource.camera,
          ),
        ],
      ),
    );

    expect(find.text('LIVE'), findsNothing);
  });

  testWidgets('配信中の相手でもローカルミュート・ミュートのアイコンを並べて出す', (tester) async {
    await _pump(tester, [
      _p('alice', volume: 0, isMuted: true),
      _p('carol', isDeafened: true),
    ], call: _activeCall([_stream('alice'), _stream('carol')]));

    expect(find.text('LIVE'), findsNWidgets(2));
    expect(find.byIcon(Icons.volume_off), findsOneWidget);
    expect(find.byIcon(Icons.mic_off), findsOneWidget);
    expect(find.byIcon(Icons.headset_off), findsOneWidget);
    expect(
      _iconColor(tester, Icons.volume_off),
      AppBuiltinThemes.green.dark.danger,
    );
    expect(
      _iconColor(tester, Icons.mic_off),
      AppBuiltinThemes.green.dark.textSoft,
    );
    expect(
      _iconColor(tester, Icons.headset_off),
      AppBuiltinThemes.green.dark.textSoft,
    );
    // バッジとアイコンが重ならないよう間隔が空いている。
    final badgeRect = tester.getRect(_liveBadgeFinder().first);
    final iconRect = tester.getRect(find.byIcon(Icons.volume_off));
    expect(iconRect.left - badgeRect.right, greaterThanOrEqualTo(4));
  });

  testWidgets('同じユーザーでも別デバイスの配信では LIVE バッジを出さない', (tester) async {
    await _pump(tester, [
      _p('alice'),
    ], call: _activeCall([_stream('alice', deviceId: 'OTHER')]));

    expect(find.text('LIVE'), findsNothing);
  });

  testWidgets('通話に接続していなければ LIVE バッジを出さない', (tester) async {
    await _pump(
      tester,
      [_p('alice')],
      call: VoiceCallState(
        roomId: _roomId,
        status: VoiceConnectionStatus.disconnected,
        videoStreams: [_stream('alice')],
      ),
    );

    expect(find.text('LIVE'), findsNothing);
  });

  testWidgets('LIVE バッジを出しても参加者行の高さは変わらない', (tester) async {
    await _pump(tester, [_p('alice')], call: _activeCall(const []));
    final idleTileSize = tester.getSize(find.byType(VoiceRoomTile));
    final idleNameTop = tester.getTopLeft(find.text('alice')).dy;

    await _pump(tester, [_p('alice')], call: _activeCall([_stream('alice')]));
    expect(find.text('LIVE'), findsOneWidget);
    final liveTileSize = tester.getSize(find.byType(VoiceRoomTile));
    final liveNameTop = tester.getTopLeft(find.text('alice')).dy;

    expect(liveTileSize, idleTileSize);
    expect(liveNameTop, idleNameTop);
  });

  testWidgets('参加者の並びが変わっても VoiceParticipantRow に参加者キーが付与される', (tester) async {
    final alice = _p('alice');
    final bob = _p('bob');
    final controller = StreamController<List<VoiceParticipant>>();
    addTearDown(controller.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          voiceCallStateProvider.overrideWith(
            (ref) => Stream.value(const VoiceCallState()),
          ),
          roomVoiceParticipantsProvider(_roomId)
              .overrideWith((ref) => controller.stream),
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

    controller.add([alice]);
    await tester.pumpAndSettle();
    final aliceElementBefore = tester.element(find.byKey(ValueKey(alice.key)));

    controller.add([bob, alice]);
    await tester.pumpAndSettle();
    final bobElement = tester.element(find.byKey(ValueKey(bob.key)));
    final aliceElementAfter = tester.element(find.byKey(ValueKey(alice.key)));

    expect(aliceElementAfter, same(aliceElementBefore));
    expect(bobElement, isNot(same(aliceElementBefore)));

    // 先頭参加者が退出しても残る参加者の Element は維持される。
    controller.add([alice]);
    await tester.pumpAndSettle();
    final aliceElementAfterLeave = tester.element(
      find.byKey(ValueKey(alice.key)),
    );
    expect(aliceElementAfterLeave, same(aliceElementBefore));
  });
}
