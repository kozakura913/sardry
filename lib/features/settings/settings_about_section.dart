// 設定画面の About / アップデート節。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';
import '../../core/app_cache.dart';
import '../../core/app_config.dart';
import '../../core/logging.dart';
import '../chat/attachments.dart';
import '../update/update_banner.dart';
import '../update/update_checker.dart';
import '../update/update_providers.dart';

class SettingsAboutSection extends ConsumerStatefulWidget {
  const SettingsAboutSection({super.key});

  @override
  ConsumerState<SettingsAboutSection> createState() =>
      _SettingsAboutSectionState();
}

class _SettingsAboutSectionState extends ConsumerState<SettingsAboutSection> {
  int? _usageBytes;
  bool _calculating = false;
  bool _clearing = false;

  bool get _busy => _calculating || _clearing;

  Future<void> _calculateUsage() async {
    if (_busy) return;
    setState(() => _calculating = true);
    try {
      final bytes = await ref.read(appCacheProvider).usageBytes();
      if (!mounted) return;
      setState(() {
        _usageBytes = bytes;
        _calculating = false;
      });
    } catch (e, s) {
      log('settings').warning('キャッシュの使用量を計算できませんでした', e, s);
      if (!mounted) return;
      setState(() => _calculating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.settingsAboutCacheCalculateFailed('$e')),
        ),
      );
    }
  }

  Future<void> _clearCache() async {
    if (_busy) return;
    setState(() => _clearing = true);
    try {
      await ref.read(appCacheProvider).clear();
      if (!mounted) return;
      setState(() {
        _usageBytes = 0;
        _clearing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.settingsAboutCacheCleared)),
      );
    } catch (e, s) {
      log('settings').warning('キャッシュをクリアできませんでした', e, s);
      if (!mounted) return;
      setState(() {
        _usageBytes = null;
        _clearing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.settingsAboutCacheFailed('$e'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final usageText = _calculating
        ? l10n.settingsAboutCacheUsageCalculating
        : _usageBytes == null
        ? l10n.settingsAboutCacheUsageUncalculated
        : formatBytes(_usageBytes);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          AppConfig.appName,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(l10n.settingsAboutDescription, style: text.dim),
        const SizedBox(height: 16),
        const SettingsUpdateCard(),
        const SizedBox(height: 16),
        MvCard(
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.settingsAboutCacheTitle,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(l10n.settingsAboutCacheDescription, style: text.handle),
              const SizedBox(height: 8),
              Text(
                usageText,
                key: const Key('settings.cache.usage'),
                style: text.dim,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    key: const Key('settings.cache.calculate'),
                    onPressed: _busy
                        ? null
                        : () => unawaited(_calculateUsage()),
                    child: Text(l10n.settingsAboutCacheCalculate),
                  ),
                  OutlinedButton(
                    key: const Key('settings.cache.clear'),
                    onPressed: _busy ? null : () => unawaited(_clearCache()),
                    child: Text(
                      _clearing
                          ? l10n.settingsAboutCacheClearing
                          : l10n.settingsAboutCacheClear,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(l10n.settingsAboutLicense, style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 4),
        Text(l10n.settingsAboutCredits, style: text.dim),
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
    final colors = context.appColors;
    final text = context.appText;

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
      color: colors.cardRaised,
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
                    Text(l10n.settingsUpdateDescription, style: text.handle),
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
          Text(statusText(), style: text.dim),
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
