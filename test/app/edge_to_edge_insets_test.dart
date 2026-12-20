// Android 15 以降の edge-to-edge 対応（システムナビゲーションバーの下に
// コンテンツが隠れないこと）の回帰テスト。
//
// 明示 padding の ListView は MediaQuery の bottom inset を自動では使わないため、
// 最下部の項目がナビゲーションバーに隠れないことを実際のレイアウトで検証する。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/ui/voice_settings_page.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockVoiceController extends Mock implements VoiceController {}

class _FakeAudioSettings extends Fake implements AudioSettings {}

/// システムナビゲーションバーの下端 inset（論理ピクセル）。
const _bottomInset = 48.0;

const _devicePixelRatio = 1.0;

/// スマートフォン相当の物理サイズ。
const _physicalSize = Size(400, 800);

/// MediaQuery やレイアウト比較に使う論理サイズ。
final _logicalSize = _physicalSize / _devicePixelRatio;

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeAudioSettings());
  });

  late _MockVoiceController mockController;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockController = _MockVoiceController();
    when(() => mockController.audioDevicesChanged)
        .thenAnswer((_) => const Stream<void>.empty());
    when(() => mockController.inputLevelDb)
        .thenAnswer((_) => const Stream<double>.empty());
    when(() => mockController.listAudioDevices())
        .thenAnswer((_) async => const []);
    when(() => mockController.startMicTest()).thenAnswer((_) async {});
    when(() => mockController.stopMicTest()).thenAnswer((_) async {});
    when(() => mockController.updateSettings(any())).thenAnswer((_) async {});
  });

  /// ナビゲーションバーの inset を持つスマートフォン相当のビューポートにする。
  void useInsetViewport(WidgetTester tester) {
    tester.view.physicalSize = _physicalSize;
    tester.view.devicePixelRatio = _devicePixelRatio;
    // 実機では padding と viewPadding の両方にナビゲーションバー分が入る。
    const navBarInset = FakeViewPadding(bottom: _bottomInset);
    tester.view.padding = navBarInset;
    tester.view.viewPadding = navBarInset;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
  }

  ProviderContainer useContainer() {
    final container = ProviderContainer(
      overrides: [voiceControllerProvider.overrideWithValue(mockController)],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// 音声設定の本文（ListView）のスクロール位置。
  ScrollPosition bodyScrollPosition(WidgetTester tester) {
    final scrollable = find.descendant(
      of: find.byType(VoiceSettingsPage),
      matching: find.byType(Scrollable),
    );
    expect(scrollable, findsOneWidget);
    return tester.state<ScrollableState>(scrollable).position;
  }

  /// 最下部までスクロールし、最下部の項目がナビゲーションバーより上に
  /// 収まっていることを検証する。
  Future<void> expectJoinMuteAboveInset(WidgetTester tester) async {
    final scrollable = find.descendant(
      of: find.byType(VoiceSettingsPage),
      matching: find.byType(Scrollable),
    );

    // ListView は未構築の項目の高さを概算するため、1 回の大きなドラッグでは
    // 最大スクロール量が後から伸びて途中で止まることがある。末端に達するまで
    // ドラッグを繰り返す。
    for (var i = 0; i < 20; i++) {
      final position = bodyScrollPosition(tester);
      if ((position.maxScrollExtent - position.pixels).abs() <= 0.5) break;
      await tester.drag(scrollable, const Offset(0, -400));
      await tester.pumpAndSettle();
    }

    // 末端まで到達していること（途中で止まったまま判定しない）。
    final position = bodyScrollPosition(tester);
    expect(
      position.pixels,
      moreOrLessEquals(position.maxScrollExtent, epsilon: 0.5),
      reason: '最下部までスクロールできていること',
    );

    final dropdown = find.byKey(const Key('voiceSettings.joinMuteMode'));
    expect(dropdown, findsOneWidget);
    expect(find.text('通話参加時の初期状態'), findsOneWidget);

    final bottom = tester.getBottomLeft(dropdown).dy;
    final safeBottom = _logicalSize.height - _bottomInset;

    // ナビゲーションバーに隠れていないこと。
    expect(
      bottom,
      lessThanOrEqualTo(safeBottom),
      reason: '最下部の項目がシステムナビゲーションバーに隠れてはいけない',
    );
    // リスト末尾の項目なので、セーフエリアの下端付近にあること。
    // （上にスクロールし過ぎた状態で偶然通ることがないようにする）
    expect(
      bottom,
      greaterThan(safeBottom - 60),
      reason: '最下部の項目はセーフエリアの下端付近に表示されるはず',
    );
  }

  testWidgets('openSettings(voice) で開いた音声設定の最下部がナビゲーションバーに隠れない', (
    tester,
  ) async {
    useInsetViewport(tester);
    final container = useContainer();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  key: const Key('test.openVoiceSettings'),
                  onPressed: () =>
                      openSettings(context, section: SettingsSection.voice),
                  child: const Text('音声設定を開く'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // 実際の遷移（openSettings）でルートを開く。
    await tester.tap(find.byKey(const Key('test.openVoiceSettings')));
    await tester.pumpAndSettle();
    expect(find.byType(VoiceSettingsPage), findsOneWidget);

    await expectJoinMuteAboveInset(tester);
  });

  testWidgets('狭い画面の設定から開いた音声ページでも最下部がナビゲーションバーに隠れない', (tester) async {
    useInsetViewport(tester);
    final container = useContainer();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  key: const Key('test.openSettings'),
                  onPressed: () => openSettings(context),
                  child: const Text('設定を開く'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('test.openSettings')));
    await tester.pumpAndSettle();

    // 幅 760 未満なのでメニューのみが表示される。
    expect(find.text('音声'), findsOneWidget);
    await tester.tap(find.text('音声'));
    await tester.pumpAndSettle();

    expect(find.byType(VoiceSettingsPage), findsOneWidget);
    await expectJoinMuteAboveInset(tester);
  });
}
