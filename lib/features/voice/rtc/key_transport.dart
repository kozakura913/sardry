// メディア E2EE の鍵配送・ローテーション管理の公開エントリ。
//
// 実装は rtc_key_transport.dart（暗号化 to-device の送受信）と
// rtc_encryption_manager.dart（鍵の生成・配布・ローテーション）に分かれている。
// 既存の import パスを維持するための互換 barrel。

export 'rtc_encryption_manager.dart';
export 'rtc_key_transport.dart';
