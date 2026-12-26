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

  test('DesktopConnectivityPlatform は常に other を返し、イベントを発行しない', () async {
    final platform = DesktopConnectivityPlatform();

    expect(await platform.checkConnectivity(), [ConnectivityResult.other]);
    expect(await platform.checkConnectivity(), [ConnectivityResult.other]);
    expect(await platform.onConnectivityChanged.toList(), isEmpty);
  });

  test('installDesktopConnectivityPlatform は非モバイルだけ固定実装に差し替える', () async {
    final fake = _FakeConnectivityPlatform();
    ConnectivityPlatform.instance = fake;
    installDesktopConnectivityPlatform(isMobile: false);

    expect(ConnectivityPlatform.instance, isA<DesktopConnectivityPlatform>());
    expect(identical(ConnectivityPlatform.instance, fake), isFalse);

    final connectivity = Connectivity();
    expect(await connectivity.checkConnectivity(), [ConnectivityResult.other]);
    expect(await connectivity.onConnectivityChanged.toList(), isEmpty);

    ConnectivityPlatform.instance = fake;
    installDesktopConnectivityPlatform(isMobile: true);
    expect(identical(ConnectivityPlatform.instance, fake), isTrue);
  });
}
