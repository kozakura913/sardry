// 画面共有ピッカーの各セクション（ヘッダー・タブ・ソース一覧・クイック設定・フッター）。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../broadcast_settings.dart';
import '../voice_controller.dart';
import '../voice_error_format.dart';
import '../voice_models.dart';
import 'screen_share_picker_provider.dart';
import 'screen_share_quality_controls.dart';
import 'source_card.dart';
import 'voice_settings_widgets.dart';

class NativePickerSection extends ConsumerWidget {
  const NativePickerSection({
    super.key,
    required this.prepared,
    required this.nativeError,
    required this.preparingNative,
    required this.nativePreviewBuilder,
    required this.onSelectNative,
  });

  final PreparedScreenShare? prepared;
  final Object? nativeError;
  final bool preparingNative;
  final Widget Function(lk.LocalVideoTrack track)? nativePreviewBuilder;
  final VoidCallback onSelectNative;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;

    final l10n = context.l10n;
    final prepared = this.prepared;
    final nativeError = this.nativeError;
    return MvCard(
      key: const Key('screenSharePicker.nativePickerHint'),
      shadow: false,
      color: colors.cardRaised,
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
                  color: colors.background,
                  child:
                      (nativePreviewBuilder ??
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
                color: colors.accentBright,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  prepared != null
                      ? l10n.voiceScreenShareNativeSelected
                      : l10n.voiceScreenShareNativePickerHint,
                  style: TextStyle(fontSize: 12, color: colors.textSoft),
                ),
              ),
            ],
          ),
          if (nativeError != null) ...[
            const SizedBox(height: 8),
            Text(
              formatVoiceError(nativeError, l10n),
              style: TextStyle(fontSize: 11.5, color: colors.danger),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('screenSharePicker.selectNativeButton'),
              onPressed: preparingNative ? null : onSelectNative,
              icon: preparingNative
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
}

class PickerHeader extends StatelessWidget {
  const PickerHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 10, 6),
      child: Row(
        children: [
          Icon(
            Icons.screen_share_outlined,
            size: 18,
            color: colors.accentBright,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.voiceScreenSharePickerTitle,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: colors.textStrong,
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
  }
}

class PickerTabs extends StatelessWidget {
  const PickerTabs({
    super.key,
    required this.windowsTab,
    required this.loading,
    required this.onTabSelected,
    required this.onReload,
    this.showSourceTabs = true,
    this.whipSupported = false,
    this.whipTab = false,
    this.onWhipTabSelected,
  });

  final bool windowsTab;
  final bool loading;
  final ValueChanged<bool> onTabSelected;
  final VoidCallback onReload;

  /// キャプチャ元のタブを出すか（OS ネイティブポータルでは出さない）。
  final bool showSourceTabs;

  /// OBS (WHIP) タブを出すか（WHIP 入力に対応しているときだけ出す）。
  final bool whipSupported;

  /// OBS (WHIP) タブを選択中か。
  final bool whipTab;

  final VoidCallback? onWhipTabSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: colors.input,
                borderRadius: MvRadius.brPill,
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: [
                  if (showSourceTabs) ...[
                    PickerTab(
                      tabKey: const Key('screenSharePicker.tabScreen'),
                      label: l10n.voiceScreenShareTabScreens,
                      icon: Icons.monitor_outlined,
                      selected: !windowsTab && !whipTab,
                      onTap: () => onTabSelected(false),
                    ),
                    PickerTab(
                      tabKey: const Key('screenSharePicker.tabWindow'),
                      label: l10n.voiceScreenShareTabWindows,
                      icon: Icons.web_asset_outlined,
                      selected: windowsTab && !whipTab,
                      onTap: () => onTabSelected(true),
                    ),
                  ],
                  if (whipSupported)
                    PickerTab(
                      tabKey: const Key('screenSharePicker.tabWhip'),
                      label: l10n.voiceWhipTab,
                      icon: Icons.cast_outlined,
                      selected: whipTab,
                      onTap: () => onWhipTabSelected?.call(),
                    ),
                ],
              ),
            ),
          ),
          // OBS (WHIP) タブを開いている間はリロードボタンを出さない。
          if (!whipTab) ...[
            const SizedBox(width: 8),
            Opacity(
              opacity: loading ? 0.4 : 1,
              child: MvRoundButton(
                key: const Key('screenSharePicker.reloadButton'),
                icon: Icons.refresh,
                tooltip: l10n.voiceScreenShareReload,
                onPressed: loading ? null : onReload,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class PickerTab extends StatelessWidget {
  const PickerTab({
    super.key,
    required this.tabKey,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final Key tabKey;
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: tabKey,
              onTap: onTap,
              borderRadius: MvRadius.brPill,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  gradient: selected ? colors.accentGradient : null,
                  borderRadius: MvRadius.brPill,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      size: 14,
                      color: selected ? colors.onAccent : colors.textMuted,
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
                          color: selected ? colors.onAccent : colors.textMuted,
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
  }
}

class SourceArea extends StatelessWidget {
  const SourceArea({
    super.key,
    required this.loading,
    required this.error,
    required this.windowsTab,
    required this.visible,
    required this.selectedId,
    required this.onRetry,
    required this.onSourceTap,
  });

  final bool loading;
  final Object? error;
  final bool windowsTab;
  final List<VoiceScreenShareSource> visible;
  final String? selectedId;
  final VoidCallback onRetry;
  final ValueChanged<VoiceScreenShareSource> onSourceTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final l10n = context.l10n;
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Column(
          children: [
            Icon(Icons.error_outline, size: 28, color: colors.danger),
            const SizedBox(height: 8),
            Text(
              // 取得失敗の詳細は listScreenShareSources 側でログに残している。
              l10n.voiceScreenShareSourcesError,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: colors.textMuted),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              key: const Key('screenSharePicker.retryButton'),
              onPressed: onRetry,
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
              windowsTab ? Icons.web_asset_outlined : Icons.monitor_outlined,
              size: 30,
              color: colors.textDim,
            ),
            const SizedBox(height: 8),
            Text(
              windowsTab
                  ? l10n.voiceScreenShareEmptyWindows
                  : l10n.voiceScreenShareEmptyScreens,
              key: Key(
                windowsTab
                    ? 'screenSharePicker.emptyWindows'
                    : 'screenSharePicker.emptyScreens',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: colors.textMuted),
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
            return SourceCard(
              // 並び替え・再読み込みでも同位置の要素を使い回さない。
              key: ValueKey(source.id),
              testKey: Key('screenSharePicker.source.${source.id}'),
              source: source,
              selected: selectedId == source.id,
              onTap: () => onSourceTap(source),
            );
          },
        );
      },
    );
  }
}

class QuickSettings extends StatelessWidget {
  const QuickSettings({
    super.key,
    required this.settings,
    required this.onResolutionChanged,
    required this.onFpsChanged,
    required this.onBitrateChanged,
    required this.onCodecChanged,
    required this.onAudioChanged,
  });

  final BroadcastSettings settings;
  final ValueChanged<ScreenShareResolution> onResolutionChanged;
  final ValueChanged<int> onFpsChanged;
  final ValueChanged<int> onBitrateChanged;
  final ValueChanged<ScreenShareCodec> onCodecChanged;
  final ValueChanged<bool> onAudioChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.tune, size: 15, color: colors.textMuted),
            const SizedBox(width: 6),
            Text(l10n.voiceScreenShareQuickSettingsTitle, style: text.section),
          ],
        ),
        const SizedBox(height: 12),
        ScreenShareQualityControls(
          keyPrefix: 'screenSharePicker',
          settings: settings,
          onResolutionChanged: onResolutionChanged,
          onFpsChanged: onFpsChanged,
          onBitrateChanged: onBitrateChanged,
          labelStyle: text.dim,
          sliderHeaderPadding: const EdgeInsets.symmetric(horizontal: 2),
        ),
        const SizedBox(height: 14),
        ScreenShareCodecControls(
          keyPrefix: 'screenSharePicker',
          value: settings.screenShareCodec,
          onChanged: onCodecChanged,
          labelStyle: text.dim,
        ),
        const SizedBox(height: 12),
        KeyedSubtree(
          key: const Key('screenSharePicker.audioToggle'),
          child: VoiceSettingsToggleCard(
            title: l10n.voiceScreenShareAudioTitle,
            sub: l10n.voiceScreenShareAudioSub,
            value: settings.screenShareAudioEnabled,
            onChanged: onAudioChanged,
          ),
        ),
      ],
    );
  }
}

class PickerFooter extends StatelessWidget {
  const PickerFooter({super.key, required this.onStart});

  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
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
            onPressed: onStart,
            child: Text(l10n.voiceScreenShareStartAction),
          ),
        ],
      ),
    );
  }
}
