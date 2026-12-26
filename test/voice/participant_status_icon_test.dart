// ParticipantTile のステータスアイコン（ミュート・ローカルミュート・発話中）の配色テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/voice/ui/participant_tile.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

Widget _wrap(VoiceParticipant participant) => ProviderScope(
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

BoxDecoration _iconBadgeDecoration(WidgetTester tester, IconData icon) {
  final container = tester.widget<Container>(
    find
        .ancestor(of: find.byIcon(icon), matching: find.byType(Container))
        .first,
  );
  return container.decoration! as BoxDecoration;
}

Color get _neutralBadgeBackground =>
    AppBuiltinThemes.green.dark.background.withValues(alpha: 0.85);

void main() {
  group('ParticipantTile ステータスアイコン', () {
    testWidgets('ミュート中の参加者は textSoft の mic_off を中立背景で表示する', (tester) async {
      const participant = VoiceParticipant(
        userId: '@bob:example.org',
        deviceId: 'BBB',
        displayName: 'Bob',
        isMuted: true,
      );
      await tester.pumpWidget(_wrap(participant));

      final icon = tester.widget<Icon>(find.byIcon(Icons.mic_off));
      expect(icon.color, AppBuiltinThemes.green.dark.textSoft);
      expect(icon.color, isNot(AppBuiltinThemes.green.dark.danger));
      final decoration = _iconBadgeDecoration(tester, Icons.mic_off);
      expect(decoration.color, _neutralBadgeBackground);
      expect(
        decoration.color,
        isNot(AppBuiltinThemes.green.dark.dangerSurface),
      );
      expect(decoration.shape, BoxShape.circle);
    });

    testWidgets('スピーカーミュート中の参加者は textSoft の headset_off を中立背景で表示する', (
      tester,
    ) async {
      const participant = VoiceParticipant(
        userId: '@bob:example.org',
        deviceId: 'BBB',
        displayName: 'Bob',
        isDeafened: true,
      );
      await tester.pumpWidget(_wrap(participant));

      final icon = tester.widget<Icon>(find.byIcon(Icons.headset_off));
      expect(icon.color, AppBuiltinThemes.green.dark.textSoft);
      expect(icon.color, isNot(AppBuiltinThemes.green.dark.danger));
      final decoration = _iconBadgeDecoration(tester, Icons.headset_off);
      expect(decoration.color, _neutralBadgeBackground);
      expect(
        decoration.color,
        isNot(AppBuiltinThemes.green.dark.dangerSurface),
      );
      expect(decoration.shape, BoxShape.circle);
    });

    testWidgets(
      'ローカルミュート（音量 0）の参加者は danger の volume_off を dangerSurface で表示する',
      (tester) async {
        const participant = VoiceParticipant(
          userId: '@bob:example.org',
          deviceId: 'BBB',
          displayName: 'Bob',
          volume: 0,
        );
        await tester.pumpWidget(_wrap(participant));

        final icon = tester.widget<Icon>(find.byIcon(Icons.volume_off));
        expect(icon.color, AppBuiltinThemes.green.dark.danger);
        final decoration = _iconBadgeDecoration(tester, Icons.volume_off);
        expect(decoration.color, AppBuiltinThemes.green.dark.dangerSurface);
        expect(decoration.shape, BoxShape.circle);
      },
    );

    testWidgets('発話中の非ミュート参加者は accentBright の graphic_eq を表示する', (
      tester,
    ) async {
      const participant = VoiceParticipant(
        userId: '@bob:example.org',
        deviceId: 'BBB',
        displayName: 'Bob',
        isSpeaking: true,
      );
      await tester.pumpWidget(_wrap(participant));

      final icon = tester.widget<Icon>(find.byIcon(Icons.graphic_eq));
      expect(icon.color, AppBuiltinThemes.green.dark.accentBright);
      expect(find.byIcon(Icons.mic_off), findsNothing);
      expect(find.byIcon(Icons.volume_off), findsNothing);
    });

    testWidgets('ミュートかつローカルミュートの参加者は両方のアイコンを表示する', (tester) async {
      const participant = VoiceParticipant(
        userId: '@bob:example.org',
        deviceId: 'BBB',
        displayName: 'Bob',
        isMuted: true,
        volume: 0,
      );
      await tester.pumpWidget(_wrap(participant));

      expect(find.byIcon(Icons.mic_off), findsOneWidget);
      expect(find.byIcon(Icons.volume_off), findsOneWidget);
      final muteIcon = tester.widget<Icon>(find.byIcon(Icons.mic_off));
      expect(muteIcon.color, AppBuiltinThemes.green.dark.textSoft);
      final muteDecoration = _iconBadgeDecoration(tester, Icons.mic_off);
      expect(muteDecoration.color, _neutralBadgeBackground);
      final localIcon = tester.widget<Icon>(find.byIcon(Icons.volume_off));
      expect(localIcon.color, AppBuiltinThemes.green.dark.danger);
      final localDecoration = _iconBadgeDecoration(tester, Icons.volume_off);
      expect(localDecoration.color, AppBuiltinThemes.green.dark.dangerSurface);
      final localRect = tester.getRect(find.byIcon(Icons.volume_off));
      final muteRect = tester.getRect(find.byIcon(Icons.mic_off));
      expect(localRect.right, lessThan(muteRect.left));
    });

    testWidgets('スピーカーミュートかつローカルミュートの参加者は両方のアイコンを表示する', (tester) async {
      const participant = VoiceParticipant(
        userId: '@bob:example.org',
        deviceId: 'BBB',
        displayName: 'Bob',
        isDeafened: true,
        volume: 0,
      );
      await tester.pumpWidget(_wrap(participant));

      expect(find.byIcon(Icons.headset_off), findsOneWidget);
      expect(find.byIcon(Icons.volume_off), findsOneWidget);
      final headsetIcon = tester.widget<Icon>(find.byIcon(Icons.headset_off));
      expect(headsetIcon.color, AppBuiltinThemes.green.dark.textSoft);
      final headsetDecoration = _iconBadgeDecoration(tester, Icons.headset_off);
      expect(headsetDecoration.color, _neutralBadgeBackground);
      final localIcon = tester.widget<Icon>(find.byIcon(Icons.volume_off));
      expect(localIcon.color, AppBuiltinThemes.green.dark.danger);
    });

    testWidgets('自分自身の参加者にはローカルミュート表示を出さない', (tester) async {
      const participant = VoiceParticipant(
        userId: '@me:example.org',
        deviceId: 'BBB',
        displayName: 'Me',
        isLocal: true,
        isMuted: true,
        volume: 0,
      );
      await tester.pumpWidget(_wrap(participant));

      expect(find.byIcon(Icons.mic_off), findsOneWidget);
      expect(find.byIcon(Icons.volume_off), findsNothing);
    });
  });
}
