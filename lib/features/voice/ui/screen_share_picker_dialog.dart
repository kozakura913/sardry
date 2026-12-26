// 画面共有のキャプチャ元を選ぶダイアログ。
//
// モニター（画面全体）とウィンドウをタブで切り替え、サムネイル付きの
// グリッドから 1 つ選ばせる。ダイアログ下部には開始前のクイック設定
// （解像度・フレームレート・ビットレート・コーデック・システム音声）を置き、
// 変更はその場で [broadcastSettingsProvider] へ保存する。
//
// プラットフォーム分岐は持たない。画面共有が使えない環境では
// 呼び出し側（通話画面）がこのダイアログを開かない前提。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../broadcast_settings.dart';
import '../voice_controller.dart';
import '../voice_models.dart';
import '../voice_providers.dart';
import '../whip/whip_providers.dart';
import 'screen_share_picker_controller.dart';
import 'screen_share_picker_sections.dart';
import 'screen_share_picker_state.dart';
import 'screen_share_whip_tab.dart';

export 'screen_share_picker_provider.dart';

/// [showScreenSharePickerDialog] の戻り値。
///
/// X11 / Windows では選んだソース（[source]）を返し、
/// Wayland（OS ネイティブポータル）では事前取得済みトラック（[prepared]）を返す。
/// 「OBS (WHIP)」タブでは共有開始の合図だけ返す（[whip] が true）。
class ScreenSharePickerResult {
  const ScreenSharePickerResult.source(VoiceScreenShareSource this.source)
    : prepared = null,
      whip = false;

  const ScreenSharePickerResult.prepared(PreparedScreenShare this.prepared)
    : source = null,
      whip = false;

  const ScreenSharePickerResult.whip()
    : source = null,
      prepared = null,
      whip = true;

  final VoiceScreenShareSource? source;
  final PreparedScreenShare? prepared;

  /// WHIP（OBS 入力）で共有を開始する合図。
  final bool whip;
}

/// 画面共有のキャプチャ元を選ばせる。
///
/// 共有を開始すると [ScreenSharePickerResult] を返す。
/// キャンセル・バリアタップ・Esc では null を返し、何も通知しない。
Future<ScreenSharePickerResult?> showScreenSharePickerDialog(
  BuildContext context, {
  Widget Function(lk.LocalVideoTrack track)? nativePreviewBuilder,
}) => showDialog<ScreenSharePickerResult>(
  context: context,
  builder: (_) =>
      ScreenSharePickerDialog(nativePreviewBuilder: nativePreviewBuilder),
);

/// [showScreenSharePickerDialog] の本体。
class ScreenSharePickerDialog extends ConsumerWidget {
  const ScreenSharePickerDialog({super.key, this.nativePreviewBuilder});

  /// テスト差し替え用: Wayland 事前取得済みトラックのプレビュー描画ビルダー。
  final Widget Function(lk.LocalVideoTrack track)? nativePreviewBuilder;

  void _start(
    BuildContext context,
    WidgetRef ref,
    ScreenSharePickerResult result,
  ) {
    // 呼び出し側へ所有権を渡すため、dispose で破棄しないよう手放す。
    final prepared = result.prepared;
    if (prepared != null) {
      ref
          .read(screenSharePickerControllerProvider.notifier)
          .releasePrepared(prepared);
    }
    if (result.whip) {
      // ダイアログを閉じたあともセッションと待受けを残す
      // (共有が始まれば共有終了まで維持される)。
      ref.read(whipRuntimeProvider.notifier).beginHandoff();
    }
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;

    final nativePicker = ref.watch(voiceScreenShareNativePickerProvider);
    final whipSupported = ref.watch(whipInputSupportedProvider).value == true;
    final settings =
        ref.watch(broadcastSettingsProvider).value ?? const BroadcastSettings();
    final picker = ref.watch(screenSharePickerControllerProvider);
    final controller = ref.read(screenSharePickerControllerProvider.notifier);

    final sourcesState = picker.sourcesState;
    final sources = sourcesState.sources;
    final loading = sourcesState.isLoading;
    final error = sourcesState.error;
    final nativeState = picker.nativeState;
    final prepared = nativeState.prepared;
    final nativeError = nativeState.error;
    final preparingNative = nativeState.isPreparing;
    final windowsTab = picker.windowsTab;
    final whipTab = picker.whipTab;
    final selected = picker.selected;

    final visible = <VoiceScreenShareSource>[
      for (final source in sources)
        if (source.isWindow == windowsTab) source,
    ];

    // 開始できるのは、OS ネイティブポータル利用時は事前取得済みのとき、
    // それ以外は読み込みも失敗もしておらず選択中ソースがいま表示中のタブにあるとき。
    // WHIP タブはセッションが配信中のとき。
    ScreenSharePickerResult? readyResult;
    if (whipTab) {
      if (ref.watch(whipRuntimeProvider).canStartShare) {
        readyResult = const ScreenSharePickerResult.whip();
      }
    } else if (nativePicker) {
      if (!preparingNative && prepared != null) {
        readyResult = ScreenSharePickerResult.prepared(prepared);
      }
    } else {
      if (!loading && error == null && selected != null) {
        for (final source in visible) {
          if (source.id == selected.id) {
            readyResult = ScreenSharePickerResult.source(source);
            break;
          }
        }
      }
    }

    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      backgroundColor: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: MvRadius.brCard,
        side: BorderSide(color: colors.border),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: nativePicker ? 520 : 760,
          maxHeight: maxHeight,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const PickerHeader(),
            if (!nativePicker || whipSupported)
              PickerTabs(
                windowsTab: windowsTab,
                loading: loading,
                onTabSelected: controller.selectTab,
                onReload: () => unawaited(controller.load()),
                showSourceTabs: !nativePicker,
                whipSupported: whipSupported,
                whipTab: whipTab,
                onWhipTabSelected: () => controller.selectWhipTab(true),
              ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                children: [
                  if (whipTab)
                    const ScreenShareWhipTab()
                  else if (nativePicker)
                    NativePickerSection(
                      prepared: prepared,
                      nativeError: nativeError,
                      preparingNative: preparingNative,
                      nativePreviewBuilder: nativePreviewBuilder,
                      onSelectNative: () =>
                          unawaited(controller.selectNativeScreen()),
                    )
                  else ...[
                    SourceArea(
                      loading: loading,
                      error: error,
                      windowsTab: windowsTab,
                      visible: visible,
                      selectedId: selected?.id,
                      onRetry: () => unawaited(controller.load()),
                      onSourceTap: controller.selectSource,
                    ),
                    const SizedBox(height: 18),
                    const Divider(height: 1),
                  ],
                  if (!whipTab) ...[
                    const SizedBox(height: 14),
                    QuickSettings(
                      settings: settings,
                      onResolutionChanged: (resolution) =>
                          controller.updateBroadcastSettings(
                            (s) =>
                                s.copyWith(screenShareResolution: resolution),
                            invalidatesPrepared:
                                resolution != settings.screenShareResolution,
                          ),
                      onFpsChanged: (fps) => controller.updateBroadcastSettings(
                        (s) => s.copyWith(screenShareFps: fps),
                      ),
                      onBitrateChanged: (bitrate) =>
                          controller.updateBroadcastSettings(
                            (s) => s.copyWith(screenShareBitrateKbps: bitrate),
                          ),
                      onCodecChanged: (codec) =>
                          controller.updateBroadcastSettings(
                            (s) => s.copyWith(screenShareCodec: codec),
                          ),
                      onAudioChanged: (v) => controller.updateBroadcastSettings(
                        (s) => s.copyWith(screenShareAudioEnabled: v),
                        invalidatesPrepared:
                            v != settings.screenShareAudioEnabled,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            PickerFooter(
              onStart: readyResult == null
                  ? null
                  : () => _start(context, ref, readyResult!),
            ),
          ],
        ),
      ),
    );
  }
}
