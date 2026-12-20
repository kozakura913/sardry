import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/platform/desktop_connectivity.dart';

class _FakeConnectivityPlatform extends ConnectivityPlatform {
  int checkCalls = 0;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async {
    checkCalls++;
    return const [ConnectivityResult.wifi];
  }

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream<List<ConnectivityResult>>.empty();
}

void main() {
  late ConnectivityPlatform originalPlatform;

  setUp(() {
    originalPlatform = ConnectivityPlatform.instance;
  });

  tearDown(() {
    ConnectivityPlatform.instance = originalPlatform;
  });

  group('DesktopConnectivityPlatform', () {
    test('checkConnectivity は常に other を返す', () async {
      final platform = DesktopConnectivityPlatform();

      expect(await platform.checkConnectivity(), [ConnectivityResult.other]);
      expect(await platform.checkConnectivity(), [ConnectivityResult.other]);
    });

    test('onConnectivityChanged はイベントを発行せず完了する', () async {
      final platform = DesktopConnectivityPlatform();

      expect(await platform.onConnectivityChanged.toList(), isEmpty);
    });
  });

  group('installDesktopConnectivityPlatform', () {
    test('非モバイル環境では固定実装に差し替える', () {
      final fake = _FakeConnectivityPlatform();
      ConnectivityPlatform.instance = fake;

      installDesktopConnectivityPlatform(isMobile: false);

      expect(ConnectivityPlatform.instance, isA<DesktopConnectivityPlatform>());
      expect(identical(ConnectivityPlatform.instance, fake), isFalse);
    });

    test('モバイル環境では既存の実装を上書きしない', () {
      final fake = _FakeConnectivityPlatform();
      ConnectivityPlatform.instance = fake;

      installDesktopConnectivityPlatform(isMobile: true);

      expect(identical(ConnectivityPlatform.instance, fake), isTrue);
    });

    test('差し替え後は Connectivity 経由でも固定結果になる', () async {
      installDesktopConnectivityPlatform(isMobile: false);

      final connectivity = Connectivity();
      expect(await connectivity.checkConnectivity(), [
        ConnectivityResult.other,
      ]);
      expect(await connectivity.onConnectivityChanged.toList(), isEmpty);
    });
  });
}
