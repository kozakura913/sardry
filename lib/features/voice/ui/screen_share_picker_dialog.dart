// 画面共有のキャプチャ元を選ぶダイアログ。
//
// モニター（画面全体）とウィンドウをタブで切り替え、サムネイル付きの
// グリッドから 1 つ選ばせる。ダイアログ下部には開始前のクイック設定
// （解像度・フレームレート・ビットレート・システム音声）を置き、
// 変更はその場で [broadcastSettingsProvider] へ保存する。
//
// プラットフォーム分岐は持たない。画面共有が使えない環境では
// 呼び出し側（通話画面）がこのダイアログを開かない前提。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../broadcast_settings.dart';
import '../voice_controller.dart';
import '../voice_error_format.dart';
import '../voice_models.dart';
import '../voice_providers.dart';
import '../whip/whip_providers.dart';
import 'screen_share_whip_tab.dart';
import 'voice_settings_widgets.dart';

/// テスト差し替え用: Wayland 事前取得済みトラックのプレビュー描画ビルダー。
///
/// null のときは本番用の `lk.VideoTrackRenderer` を使う。
final screenShareNativePreviewBuilderProvider =
    Provider<Widget Function(lk.LocalVideoTrack track)?>((_) => null);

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
class ScreenSharePickerDialog extends ConsumerStatefulWidget {
  const ScreenSharePickerDialog({super.key, this.nativePreviewBuilder});

  /// テスト差し替え用: Wayland 事前取得済みトラックのプレビュー描画ビルダー。
  final Widget Function(lk.LocalVideoTrack track)? nativePreviewBuilder;

  @override
  ConsumerState<ScreenSharePickerDialog> createState() =>
      _ScreenSharePickerDialogState();
}

class _ScreenSharePickerDialogState
    extends ConsumerState<ScreenSharePickerDialog> {
  /// 取得済みのキャプチャ元（未取得なら null）。
  List<VoiceScreenShareSource>? _sources;

  /// 直近の取得失敗。null なら失敗していない。
  Object? _error;

  bool _loading = true;

  /// ウィンドウタブを選択中か（false ならモニター）。
  bool _windowsTab = false;

  /// OBS (WHIP) タブを選択中か。選択中は WHIP サーバーを起動する。
  bool _whipTab = false;

  /// WHIP ランタイム。dispose から ref を使えないのでタブを開いたときに
  /// 確保しておく (初回は _setWhipTab で初期化する)。
  late final WhipRuntime _whipRuntime = ref.read(whipRuntimeProvider.notifier);

  VoiceScreenShareSource? _selected;

  /// Wayland（OS ネイティブポータル）で事前取得済みの画面共有。
  PreparedScreenShare? _prepared;

  /// OS ポータルで画面選択中か。
  bool _preparingNative = false;

  /// OS ポータルでの画面選択に失敗したときのエラー。
  Object? _nativeError;

  /// スライダーのドラッグ中だけ使う表示用の値。null なら設定値を表示する。
  double? _draggingFps;
  double? _draggingBitrate;

  /// 古い取得結果が新しい結果を上書きしないための世代番号。
  int _loadToken = 0;

  /// 事前取得（OS ポータル）中に解像度・音声設定が変更された場合に旧設定トラックを
  /// 破棄するための世代番号。
  int _prepareToken = 0;

  late final VoiceController _controller;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(voiceControllerProvider);
    // Wayland（OS ネイティブポータル）では Flutter 側でソース列挙を行わない。
    if (!ref.read(voiceScreenShareNativePickerProvider)) {
      unawaited(_load());
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    if (_whipTab) {
      // WHIP タブを開いたまま閉じた。共有中・共有開始待ちでなければ
      // ランタイム側で待受けとセッションが止まる (共有中は維持される)。
      // dispose では ref を使えないので、開いたときに確保した実体を使う。
      unawaited(_whipRuntime.closeTab());
    }
    final prepared = _prepared;
    _prepared = null;
    if (prepared != null) {
      unawaited(_controller.discardPreparedScreenShare(prepared));
    }
    super.dispose();
  }

  /// OS のネイティブポータルを開いて画面共有トラックを事前取得する。
  Future<void> _selectNativeScreen() async {
    if (_preparingNative) return;
    final previous = _prepared;
    setState(() {
      _preparingNative = true;
      _nativeError = null;
      _prepared = null;
    });
    if (previous != null) {
      await _controller.discardPreparedScreenShare(previous);
      if (!mounted) return;
    }
    final token = ++_prepareToken;
    final initialSettings =
        ref.read(broadcastSettingsProvider).value ?? const BroadcastSettings();
    try {
      final prepared = await _controller.prepareScreenShare();
      final currentSettings =
          ref.read(broadcastSettingsProvider).value ??
          const BroadcastSettings();
      final stale =
          token != _prepareToken ||
          currentSettings.screenShareResolution !=
              initialSettings.screenShareResolution ||
          currentSettings.screenShareAudioEnabled !=
              initialSettings.screenShareAudioEnabled;
      if (!mounted || stale) {
        await _controller.discardPreparedScreenShare(prepared);
        if (mounted) {
          setState(() => _preparingNative = false);
        }
        return;
      }
      // プレビュー表示中に OS 側で共有が終了されたら選択を解除する。
      try {
        final mediaTrack = prepared.videoTrack.mediaStreamTrack;
        final prevEnded = mediaTrack.onEnded;
        mediaTrack.onEnded = () {
          prevEnded?.call();
          if (!mounted || !identical(_prepared, prepared)) return;
          setState(() => _prepared = null);
          unawaited(_controller.discardPreparedScreenShare(prepared));
        };
      } on Object {
        // 終了検知が使えない環境でも共有自体は続行できる。
      }
      setState(() {
        _prepared = prepared;
        _preparingNative = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _nativeError = token == _prepareToken ? e : null;
        _preparingNative = false;
      });
    }
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    // 初回は initState から呼ばれるので、まだ build されていないうちは
    // setState せずにフィールドだけ整える。
    if (_loading) {
      _error = null;
    } else {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final sources = await ref
          .read(voiceControllerProvider)
          .listScreenShareSources();
      if (!mounted || token != _loadToken) return;
      setState(() {
        _sources = sources;
        _loading = false;
        // 再読み込みで閉じられたソースは選択を解除する。残っていれば維持する。
        final selected = _selected;
        if (selected != null) {
          _selected = _sourceById(sources, selected.id);
        }
      });
    } on Object catch (e) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _error = e;
        _loading = false;
        // 取得に失敗したら、以前の選択を残さない（開始ボタンも無効になる）。
        _selected = null;
      });
    }
  }

  static VoiceScreenShareSource? _sourceById(
    List<VoiceScreenShareSource> sources,
    String id,
  ) {
    for (final source in sources) {
      if (source.id == id) return source;
    }
    return null;
  }

  void _update(
    BroadcastSettings Function(BroadcastSettings) change, {
    bool invalidatesPrepared = false,
  }) {
    unawaited(ref.read(broadcastSettingsProvider.notifier).change(change));
    // 解像度・システム音声はキャプチャ開始時の制約のため、事前取得中または
    // 事前取得後に変更された場合は旧設定のキャプチャを無効化・破棄する。
    if (invalidatesPrepared) {
      ++_prepareToken;
      if (_prepared != null) {
        final previous = _prepared!;
        setState(() => _prepared = null);
        unawaited(_controller.discardPreparedScreenShare(previous));
      }
    }
  }

  /// タブを切り替える。WHIP タブの開閉にあわせてサーバーを起動・停止する。
  void _setWhipTab(bool select) {
    if (_whipTab == select) return;
    _whipTab = select;
    final notifier = _whipRuntime;
    if (select) {
      unawaited(notifier.openTab());
    } else {
      unawaited(notifier.closeTab());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final nativePicker = ref.watch(voiceScreenShareNativePickerProvider);
    final whipSupported = ref.watch(whipInputSupportedProvider).value == true;
    final settings =
        ref.watch(broadcastSettingsProvider).value ?? const BroadcastSettings();

    final sources = _sources ?? const <VoiceScreenShareSource>[];
    final visible = <VoiceScreenShareSource>[
      for (final source in sources)
        if (source.isWindow == _windowsTab) source,
    ];

    // 開始できるのは、OS ネイティブポータル利用時は事前取得済みのとき、
    // それ以外は読み込みも失敗もしておらず選択中ソースがいま表示中のタブにあるとき。
    // WHIP タブはセッションが配信中のとき。
    ScreenSharePickerResult? readyResult;
    if (_whipTab) {
      if (ref.watch(whipRuntimeProvider).canStartShare) {
        readyResult = const ScreenSharePickerResult.whip();
      }
    } else if (nativePicker) {
      final prepared = _prepared;
      if (!_preparingNative && prepared != null) {
        readyResult = ScreenSharePickerResult.prepared(prepared);
      }
    } else {
      final selected = _selected;
      if (!_loading && _error == null && selected != null) {
        for (final source in visible) {
          if (source.id == selected.id) {
            readyResult = ScreenSharePickerResult.source(source);
            break;
          }
        }
      }
    }

    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;
    final fps = (_draggingFps ?? settings.screenShareFps.toDouble()).clamp(
      kMinScreenShareFps.toDouble(),
      kMaxScreenShareFps.toDouble(),
    );
    final bitrate =
        (_draggingBitrate ?? settings.screenShareBitrateKbps.toDouble()).clamp(
          kMinScreenShareBitrateKbps.toDouble(),
          kMaxScreenShareBitrateKbps.toDouble(),
        );

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      backgroundColor: MvColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: MvRadius.brCard,
        side: BorderSide(color: MvColors.border),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: nativePicker ? 520 : 760,
          maxHeight: maxHeight,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(l10n),
            if (!nativePicker || whipSupported) _buildTabs(l10n, whipSupported),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                children: [
                  if (_whipTab)
                    const ScreenShareWhipTab()
                  else if (nativePicker)
                    _buildNativePickerSection(l10n)
                  else ...[
                    _buildSourceArea(l10n, visible),
                    const SizedBox(height: 18),
                    const Divider(height: 1),
                  ],
                  if (!_whipTab) ...[
                    const SizedBox(height: 14),
                    _buildQuickSettings(l10n, settings, fps, bitrate),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            _buildFooter(l10n, readyResult),
          ],
        ),
      ),
    );
  }

  Widget _buildNativePickerSection(AppLocalizations l10n) {
    final prepared = _prepared;
    final nativeError = _nativeError;
    return MvCard(
      key: const Key('screenSharePicker.nativePickerHint'),
      shadow: false,
      color: MvColors.cardRaised,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (prepared != null) ...[
            ClipRRect(
              borderRadius: MvRadius.brLg,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: ColoredBox(
                  color: MvColors.background,
                  child:
                      (widget.nativePreviewBuilder ??
                              ref.watch(
                                screenShareNativePreviewBuilderProvider,
                              ))
                          ?.call(prepared.videoTrack) ??
                      lk.VideoTrackRenderer(
                        prepared.videoTrack,
                        fit: lk.VideoViewFit.contain,
                      ),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Icon(
                prepared != null
                    ? Icons.check_circle_outline
                    : Icons.screen_share_outlined,
                size: 16,
                color: MvColors.accentBright,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  prepared != null
                      ? l10n.voiceScreenShareNativeSelected
                      : l10n.voiceScreenShareNativePickerHint,
                  style: const TextStyle(
                    fontSize: 12,
                    color: MvColors.textSoft,
                  ),
                ),
              ),
            ],
          ),
          if (nativeError != null) ...[
            const SizedBox(height: 8),
            Text(
              formatVoiceError(nativeError, l10n),
              style: const TextStyle(fontSize: 11.5, color: MvColors.danger),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('screenSharePicker.selectNativeButton'),
              onPressed: _preparingNative
                  ? null
                  : () => unawaited(_selectNativeScreen()),
              icon: _preparingNative
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      prepared != null
                          ? Icons.refresh
                          : Icons.screen_share_outlined,
                      size: 16,
                    ),
              label: Text(
                prepared != null
                    ? l10n.voiceScreenShareReselectNativeAction
                    : l10n.voiceScreenShareSelectNativeAction,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(AppLocalizations l10n) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 10, 6),
    child: Row(
      children: [
        const Icon(
          Icons.screen_share_outlined,
          size: 18,
          color: MvColors.accentBright,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            l10n.voiceScreenSharePickerTitle,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: MvColors.textStrong,
            ),
          ),
        ),
        IconButton(
          key: const Key('screenSharePicker.closeButton'),
          tooltip: l10n.commonClose,
          icon: const Icon(Icons.close, size: 18),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );

  Widget _buildTabs(AppLocalizations l10n, bool whipSupported) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
    child: Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: MvColors.input,
              borderRadius: MvRadius.brPill,
              border: Border.all(color: MvColors.border),
            ),
            child: Row(
              children: [
                _buildTab(
                  key: const Key('screenSharePicker.tabScreen'),
                  label: l10n.voiceScreenShareTabScreens,
                  icon: Icons.monitor_outlined,
                  selected: !_windowsTab && !_whipTab,
                  onTap: () {
                    if (_whipTab) _setWhipTab(false);
                    if (!_windowsTab) return;
                    setState(() {
                      _windowsTab = false;
                      // 表示していないタブの選択を持ち越さない。
                      _selected = null;
                    });
                  },
                ),
                if (!ref.watch(voiceScreenShareNativePickerProvider))
                  _buildTab(
                    key: const Key('screenSharePicker.tabWindow'),
                    label: l10n.voiceScreenShareTabWindows,
                    icon: Icons.web_asset_outlined,
                    selected: _windowsTab && !_whipTab,
                    onTap: () {
                      if (_whipTab) _setWhipTab(false);
                      if (_windowsTab) return;
                      setState(() {
                        _windowsTab = true;
                        _selected = null;
                      });
                    },
                  ),
                if (whipSupported)
                  _buildTab(
                    key: const Key('screenSharePicker.tabWhip'),
                    label: l10n.voiceWhipTab,
                    icon: Icons.cast_outlined,
                    selected: _whipTab,
                    onTap: () {
                      if (_whipTab) return;
                      setState(() => _setWhipTab(true));
                    },
                  ),
              ],
            ),
          ),
        ),
        if (!_whipTab) ...[
          const SizedBox(width: 8),
          Opacity(
            opacity: _loading ? 0.4 : 1,
            child: MvRoundButton(
              key: const Key('screenSharePicker.reloadButton'),
              icon: Icons.refresh,
              tooltip: l10n.voiceScreenShareReload,
              onPressed: _loading ? null : () => unawaited(_load()),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _buildTab({
    required Key key,
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) => Expanded(
    child: Semantics(
      button: true,
      selected: selected,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: key,
            onTap: onTap,
            borderRadius: MvRadius.brPill,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                gradient: selected ? MvColors.accentGradient : null,
                borderRadius: MvRadius.brPill,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 14,
                    color: selected ? MvColors.onAccent : MvColors.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? MvColors.onAccent
                            : MvColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildSourceArea(
    AppLocalizations l10n,
    List<VoiceScreenShareSource> visible,
  ) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Column(
          children: [
            const Icon(Icons.error_outline, size: 28, color: MvColors.danger),
            const SizedBox(height: 8),
            Text(
              // 取得失敗の詳細は listScreenShareSources 側でログに残している。
              l10n.voiceScreenShareSourcesError,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: MvColors.textMuted),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              key: const Key('screenSharePicker.retryButton'),
              onPressed: () => unawaited(_load()),
              child: Text(l10n.voiceScreenShareRetry),
            ),
          ],
        ),
      );
    }
    if (visible.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Column(
          children: [
            Icon(
              _windowsTab ? Icons.web_asset_outlined : Icons.monitor_outlined,
              size: 30,
              color: MvColors.textDim,
            ),
            const SizedBox(height: 8),
            Text(
              _windowsTab
                  ? l10n.voiceScreenShareEmptyWindows
                  : l10n.voiceScreenShareEmptyScreens,
              key: Key(
                _windowsTab
                    ? 'screenSharePicker.emptyWindows'
                    : 'screenSharePicker.emptyScreens',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: MvColors.textMuted),
            ),
          ],
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final columns = constraints.maxWidth >= 600 ? 3 : 2;
        final tileWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        // 16:9 のサムネイル + 2 行までのソース名。
        final tileHeight = (tileWidth * 9 / 16 + 52).clamp(140.0, 260.0);
        return GridView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: gap,
            crossAxisSpacing: gap,
            mainAxisExtent: tileHeight,
          ),
          itemCount: visible.length,
          itemBuilder: (context, index) {
            final source = visible[index];
            return _SourceCard(
              // 並び替え・再読み込みでも同位置の要素を使い回さない。
              key: ValueKey(source.id),
              testKey: Key('screenSharePicker.source.${source.id}'),
              source: source,
              selected: _selected?.id == source.id,
              onTap: () => setState(() => _selected = source),
            );
          },
        );
      },
    );
  }

  Widget _buildQuickSettings(
    AppLocalizations l10n,
    BroadcastSettings settings,
    double fps,
    double bitrate,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Icon(Icons.tune, size: 15, color: MvColors.textMuted),
          const SizedBox(width: 6),
          Text(l10n.voiceScreenShareQuickSettingsTitle, style: MvText.section),
        ],
      ),
      const SizedBox(height: 12),
      Text(l10n.voiceScreenShareResolutionTitle, style: MvText.dim),
      const SizedBox(height: 6),
      ScreenShareResolutionChips(
        keyPrefix: 'screenSharePicker',
        value: settings.screenShareResolution,
        onChanged: (resolution) => _update(
          (s) => s.copyWith(screenShareResolution: resolution),
          invalidatesPrepared: resolution != settings.screenShareResolution,
        ),
      ),
      const SizedBox(height: 14),
      ScreenShareSettingSlider(
        sliderKey: const Key('screenSharePicker.fpsSlider'),
        title: l10n.voiceScreenShareFpsTitle,
        titleStyle: MvText.dim,
        headerPadding: const EdgeInsets.symmetric(horizontal: 2),
        formatValue: l10n.voiceScreenShareFpsValue,
        min: kMinScreenShareFps,
        max: kMaxScreenShareFps,
        divisions: kMaxScreenShareFps - kMinScreenShareFps,
        value: fps,
        clampValue: clampScreenShareFps,
        onChanged: (v) => setState(() => _draggingFps = v),
        onChangeEnd: (next) {
          setState(() => _draggingFps = null);
          _update((s) => s.copyWith(screenShareFps: next));
        },
      ),
      const SizedBox(height: 4),
      ScreenShareSettingSlider(
        sliderKey: const Key('screenSharePicker.bitrateSlider'),
        title: l10n.voiceScreenShareBitrateTitle,
        titleStyle: MvText.dim,
        headerPadding: const EdgeInsets.symmetric(horizontal: 2),
        formatValue: l10n.voiceScreenShareBitrateValue,
        min: kMinScreenShareBitrateKbps,
        max: kMaxScreenShareBitrateKbps,
        // 100 kbps 刻み。
        divisions:
            (kMaxScreenShareBitrateKbps - kMinScreenShareBitrateKbps) ~/ 100,
        value: bitrate,
        clampValue: clampScreenShareBitrateKbps,
        onChanged: (v) => setState(() => _draggingBitrate = v),
        onChangeEnd: (next) {
          setState(() => _draggingBitrate = null);
          _update((s) => s.copyWith(screenShareBitrateKbps: next));
        },
      ),
      const SizedBox(height: 10),
      KeyedSubtree(
        key: const Key('screenSharePicker.audioToggle'),
        child: VoiceSettingsToggleCard(
          title: l10n.voiceScreenShareAudioTitle,
          sub: l10n.voiceScreenShareAudioSub,
          value: settings.screenShareAudioEnabled,
          onChanged: (v) => _update(
            (s) => s.copyWith(screenShareAudioEnabled: v),
            invalidatesPrepared: v != settings.screenShareAudioEnabled,
          ),
        ),
      ),
    ],
  );

  Widget _buildFooter(AppLocalizations l10n, ScreenSharePickerResult? result) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              key: const Key('screenSharePicker.cancelButton'),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.commonCancel),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('screenSharePicker.startButton'),
              onPressed: result == null
                  ? null
                  : () {
                      // 呼び出し側へ所有権を渡すため、dispose で破棄しないよう手放す。
                      if (result.prepared != null) {
                        _prepared = null;
                      }
                      if (result.whip) {
                        // ダイアログを閉じたあともセッションと待受けを残す
                        // (共有が始まれば共有終了まで維持される)。
                        ref.read(whipRuntimeProvider.notifier).beginHandoff();
                      }
                      Navigator.of(context).pop(result);
                    },
              child: Text(l10n.voiceScreenShareStartAction),
            ),
          ],
        ),
      );
}

/// サムネイル付きのキャプチャ元カード。
class _SourceCard extends StatelessWidget {
  const _SourceCard({
    super.key,
    required this.testKey,
    required this.source,
    required this.selected,
    required this.onTap,
  });

  /// テストから掴むためのキー（ソース ID 由来）。
  final Key testKey;

  final VoiceScreenShareSource source;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final thumbnail = source.thumbnail;
    return Semantics(
      key: testKey,
      button: true,
      selected: selected,
      label: source.name,
      // カード内の Text と二重に読み上げない（ラベルはこのノードだけ）。
      excludeSemantics: true,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: MvRadius.brLg,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: selected ? MvColors.accentSurface : MvColors.cardRaised,
                borderRadius: MvRadius.brLg,
                border: Border.all(
                  color: selected ? MvColors.accentBright : MvColors.border,
                  width: selected ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: thumbnail == null || thumbnail.isEmpty
                        ? _placeholder()
                        : Image.memory(
                            thumbnail,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => _placeholder(),
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 5, 8, 7),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(
                            source.isWindow
                                ? Icons.web_asset_outlined
                                : Icons.monitor_outlined,
                            size: 12,
                            color: selected
                                ? MvColors.accentText
                                : MvColors.textDim,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            source.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? MvColors.textStrong
                                  : MvColors.textSoft,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _placeholder() => Container(
    color: MvColors.input,
    alignment: Alignment.center,
    child: Icon(
      source.isWindow ? Icons.web_asset_outlined : Icons.monitor_outlined,
      size: 30,
      color: MvColors.textDim,
    ),
  );
}
