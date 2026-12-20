// 配信音声の音量ポップオーバーのウィジェットテスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/features/voice/ui/video_stream_tile.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

const _mutedStream = VoiceVideoStream(
  streamId: '@alice:example.org|DEV1|screenShare',
  userId: '@alice:example.org',
  deviceId: 'DEV1',
  displayName: 'Alice',
  source: VoiceVideoSource.screenShare,
  hasAudio: true,
  isAudioMuted: true,
  audioVolume: 1.5,
);

Future<void> _open(
  WidgetTester tester, {
  required List<double> volumes,
  required List<bool> mutes,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ja'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showStreamAudioVolumePopover(
              context,
              stream: _mutedStream,
              position: const Offset(20, 20),
              onVolumeChanged: volumes.add,
              onMuteChanged: mutes.add,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('ミュート中も配信音声の音量スライダーを操作できる（#85）', (tester) async {
    final volumes = <double>[];
    final mutes = <bool>[];
    await _open(tester, volumes: volumes, mutes: mutes);

    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.onChanged, isNotNull);

    await tester.drag(find.byType(Slider), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(volumes, isNotEmpty);
    expect(volumes.last, lessThan(1.5));
    // 音量を変えてもミュートは解除しない。
    expect(mutes, isEmpty);
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
  });

  testWidgets('ミュート中も「100%」で音量を戻せる', (tester) async {
    final volumes = <double>[];
    final mutes = <bool>[];
    await _open(tester, volumes: volumes, mutes: mutes);

    expect(find.text('150%'), findsOneWidget);
    await tester.tap(find.text('100%'));
    await tester.pumpAndSettle();
    expect(volumes, [1.0]);
    expect(mutes, isEmpty);
  });
}
