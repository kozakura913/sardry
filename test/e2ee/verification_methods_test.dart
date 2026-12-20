import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/e2ee/verification_dialog.dart';
import 'package:sardry/features/e2ee/verification_methods.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

class _MockKeyVerification extends Mock implements KeyVerification {}

void main() {
  group('isSasOnlyVerification', () {
    test('SAS のみなら true', () {
      expect(isSasOnlyVerification({EventTypes.Sas}), isTrue);
      expect(isSasOnlyVerification([EventTypes.Sas, EventTypes.Sas]), isTrue);
    });

    test('SAS 以外の方式が含まれるなら false', () {
      expect(
        isSasOnlyVerification({EventTypes.Sas, EventTypes.QRShow}),
        isFalse,
      );
      expect(
        isSasOnlyVerification({EventTypes.Sas, EventTypes.Reciprocate}),
        isFalse,
      );
      expect(isSasOnlyVerification({EventTypes.QRShow}), isFalse);
    });

    test('空、または SAS を含まないなら false', () {
      expect(isSasOnlyVerification(const <String>[]), isFalse);
      expect(isSasOnlyVerification({EventTypes.QRScan}), isFalse);
    });
  });

  group('VerificationDialog の方式選択', () {
    late _MockKeyVerification v;
    final l10n = lookupAppLocalizations(const Locale('ja'));

    setUp(() {
      v = _MockKeyVerification();
      when(() => v.canceled).thenReturn(false);
      when(() => v.state).thenReturn(KeyVerificationState.askChoice);
      when(() => v.startedVerification).thenReturn(false);
    });

    Future<void> pumpDialog(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: VerificationDialog(verification: v)),
        ),
      );
    }

    testWidgets('承諾側で SAS のみのときは絵文字ボタンを出さず開始を待つ', (tester) async {
      when(() => v.possibleMethods).thenReturn([EventTypes.Sas]);

      await pumpDialog(tester);

      expect(find.text(l10n.e2eeVerifyWaitingTitle), findsOneWidget);
      expect(find.text(l10n.e2eeVerifyWaitingStartBody), findsOneWidget);
      expect(find.text(l10n.e2eeVerifyEmojiAction), findsNothing);
      expect(find.text(l10n.commonCancel), findsOneWidget);
    });

    testWidgets('開始側で SAS のみのときは絵文字ボタンを表示して start を送る', (tester) async {
      when(() => v.startedVerification).thenReturn(true);
      when(() => v.possibleMethods).thenReturn([EventTypes.Sas]);
      when(() => v.continueVerification(EventTypes.Sas))
          .thenAnswer((_) async {});

      await pumpDialog(tester);

      expect(find.text(l10n.e2eeVerifyEmojiAction), findsOneWidget);
      await tester.tap(find.text(l10n.e2eeVerifyEmojiAction));
      await tester.pumpAndSettle();

      verifyInOrder([
        () => v.startedVerification = true,
        () => v.continueVerification(EventTypes.Sas),
      ]);
    });

    testWidgets('SAS 以外の方式があるときは選択でき、開始側として扱う', (tester) async {
      when(() => v.possibleMethods)
          .thenReturn([EventTypes.Sas, EventTypes.QRShow]);
      when(() => v.continueVerification(EventTypes.Sas))
          .thenAnswer((_) async {});

      await pumpDialog(tester);

      expect(find.text(l10n.e2eeVerifyEmojiAction), findsOneWidget);
      await tester.tap(find.text(l10n.e2eeVerifyEmojiAction));
      await tester.pumpAndSettle();

      verifyInOrder([
        () => v.startedVerification = true,
        () => v.continueVerification(EventTypes.Sas),
      ]);
    });
  });
}
