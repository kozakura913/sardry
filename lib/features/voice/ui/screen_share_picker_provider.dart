// 画面共有ピッカーのテスト差し替え用プロバイダー。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:material_ui/material_ui.dart';

/// テスト差し替え用: Wayland 事前取得済みトラックのプレビュー描画ビルダー。
///
/// null のときは本番用の `lk.VideoTrackRenderer` を使う。
final screenShareNativePreviewBuilderProvider =
    Provider<Widget Function(lk.LocalVideoTrack track)?>((_) => null);
