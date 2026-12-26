// 画面共有ピッカーの UI 状態。
//
// ソース取得状態と OS ネイティブポータルの状態を sealed union で表し、
// タブ・選択中ソースをまとめた不変状態を持つ。

import 'package:freezed_annotation/freezed_annotation.dart';

import '../voice_controller.dart';
import '../voice_models.dart';

part 'screen_share_picker_state.freezed.dart';

/// 画面共有キャプチャ元の取得状態。
@freezed
sealed class ScreenShareSourcesState with _$ScreenShareSourcesState {
  /// 取得中。
  const factory ScreenShareSourcesState.loading() = ScreenShareSourcesLoading;

  /// 取得済み。
  const factory ScreenShareSourcesState.ready(
    List<VoiceScreenShareSource> sources,
  ) = ScreenShareSourcesReady;

  /// 取得に失敗した。
  const factory ScreenShareSourcesState.failed(Object error) =
      ScreenShareSourcesFailed;
}

extension ScreenShareSourcesStateX on ScreenShareSourcesState {
  bool get isLoading => this is ScreenShareSourcesLoading;

  List<VoiceScreenShareSource> get sources => switch (this) {
    ScreenShareSourcesReady(:final sources) => sources,
    _ => const <VoiceScreenShareSource>[],
  };

  Object? get error => switch (this) {
    ScreenShareSourcesFailed(:final error) => error,
    _ => null,
  };
}

/// OS ネイティブポータル（Wayland など）の事前取得状態。
@freezed
sealed class NativeScreenShareState with _$NativeScreenShareState {
  /// 未選択。
  const factory NativeScreenShareState.idle() = NativeScreenShareIdle;

  /// OS ポータルで選択中。
  const factory NativeScreenShareState.preparing() = NativeScreenSharePreparing;

  /// 事前取得済み。
  const factory NativeScreenShareState.ready(PreparedScreenShare prepared) =
      NativeScreenShareReady;

  /// 事前取得に失敗した。
  const factory NativeScreenShareState.failed(Object error) =
      NativeScreenShareFailed;
}

extension NativeScreenShareStateX on NativeScreenShareState {
  bool get isPreparing => this is NativeScreenSharePreparing;

  PreparedScreenShare? get prepared => switch (this) {
    NativeScreenShareReady(:final prepared) => prepared,
    _ => null,
  };

  Object? get error => switch (this) {
    NativeScreenShareFailed(:final error) => error,
    _ => null,
  };
}

/// 画面共有ピッカーのローカル UI 状態。
@freezed
class ScreenSharePickerState with _$ScreenSharePickerState {
  const ScreenSharePickerState({
    required this.sourcesState,
    required this.nativeState,
    this.windowsTab = false,
    this.whipTab = false,
    this.selected,
  });

  /// キャプチャ元の取得状態。
  final ScreenShareSourcesState sourcesState;

  /// OS ネイティブポータルの状態。
  final NativeScreenShareState nativeState;

  /// ウィンドウタブを選択中か（false ならモニター）。
  final bool windowsTab;

  /// OBS (WHIP) タブを選択中か。開いている間だけ WHIP サーバーが待ち受ける。
  final bool whipTab;

  /// 選択中のキャプチャ元。
  final VoiceScreenShareSource? selected;
}
