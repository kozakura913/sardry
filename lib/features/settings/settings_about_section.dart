// 設定画面の About / アップデート節。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';
import '../../core/app_config.dart';
import '../update/update_banner.dart';
import '../update/update_checker.dart';
import '../update/update_providers.dart';

class SettingsAboutSection extends StatelessWidget {
  const SettingsAboutSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          AppConfig.appName,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(l10n.settingsAboutDescription, style: MvText.dim),
        const SizedBox(height: 16),
        const SettingsUpdateCard(),
        const SizedBox(height: 16),
        Text(l10n.settingsAboutLicense, style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 4),
        Text(l10n.settingsAboutCredits, style: MvText.dim),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () => showLicensePage(
            context: context,
            applicationName: AppConfig.appName,
          ),
          child: Text(l10n.settingsAboutOpenSourceLicenses),
        ),
      ],
    );
  }
}

/// このアプリのビルドと、新しいビルドの確認。
class SettingsUpdateCard extends ConsumerWidget {
  const SettingsUpdateCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final info = ref.watch(buildInfoProvider);
    final settings =
        ref.watch(updateSettingsProvider).value ?? const UpdateSettings();
    final status = ref.watch(updateCheckProvider);
    final latest = status.latest;
    final newer = latest != null && isNewerBuild(info, latest) ? latest : null;

    String statusText() {
      if (!info.isCiBuild) return l10n.settingsUpdateStatusDevBuild;
      if (!settings.enabled) return l10n.settingsUpdateStatusDisabled;
      if (status.checking) return l10n.settingsUpdateStatusChecking;
      if (status.error case final err?) {
        return l10n.settingsUpdateStatusFailed(formatUpdateError(err, l10n));
      }
      if (status.checkedAt == null) return l10n.settingsUpdateStatusUnchecked;
      if (newer != null) {
        return l10n.settingsUpdateStatusAvailable(
          newer.buildNumber,
          newer.shortSha,
        );
      }
      return l10n.settingsUpdateStatusUpToDate;
    }

    return MvCard(
      shadow: false,
      color: MvColors.cardRaised,
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      info.label(l10n),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(l10n.settingsUpdateDescription, style: MvText.handle),
                  ],
                ),
              ),
              Switch(
                value: settings.enabled,
                onChanged: info.isCiBuild
                    ? (v) => unawaited(
                        ref
                            .read(updateSettingsProvider.notifier)
                            .change((s) => s.copyWith(enabled: v)),
                      )
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(statusText(), style: MvText.dim),
          if (info.isCiBuild && settings.enabled) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: status.checking
                      ? null
                      : () => unawaited(
                          ref.read(updateCheckProvider.notifier).check(),
                        ),
                  child: Text(l10n.settingsUpdateCheckNow),
                ),
                if (newer != null)
                  FilledButton(
                    onPressed: () => unawaited(openBuildPage(newer)),
                    child: Text(l10n.updateOpenDownloadPage),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
