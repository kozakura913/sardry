// 新しいビルドがあるときに画面上部に出すバナー。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/l10n.dart';
import '../../app/responsive.dart';
import '../../app/theme.dart';
import 'update_checker.dart';
import 'update_providers.dart';

/// Nightly のリリースのページ（成果物のダウンロード先）を開く。
Future<void> openBuildPage(RemoteBuild build) =>
    launchUrl(build.pageUrl, mode: LaunchMode.externalApplication);

/// [child] の上に、新しいビルドがあればバナーを出す。
///
/// バナーが画面の一番上に来るので、バナーがステータスバーなどを避け、
/// [child] からは上の余白を外す。
class UpdateBannerHost extends ConsumerWidget {
  const UpdateBannerHost({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.watch(availableUpdateProvider);
    if (update == null) return child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UpdateBanner(update: update),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: child,
          ),
        ),
      ],
    );
  }
}

class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key, required this.update});
  final RemoteBuild update;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;

    final l10n = context.l10n;
    final title = update.title;
    final compact = isCompactLayout(context);
    return Material(
      color: colors.accentSurface,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          child: Row(
            children: [
              Icon(
                Icons.system_update_alt,
                size: 18,
                color: colors.accentBright,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: l10n.updateBannerAvailable(update.buildNumber),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: colors.textStrong,
                        ),
                      ),
                      if (title != null && !compact)
                        TextSpan(
                          text: '  $title',
                          style: TextStyle(color: colors.textSoft),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => unawaited(openBuildPage(update)),
                child: Text(
                  compact
                      ? l10n.updateBannerOpenCompact
                      : l10n.updateOpenDownloadPage,
                ),
              ),
              IconButton(
                tooltip: l10n.updateBannerDismissTooltip,
                iconSize: 18,
                icon: const Icon(Icons.close),
                onPressed: () => unawaited(
                  ref
                      .read(updateSettingsProvider.notifier)
                      .dismiss(update.buildNumber),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
