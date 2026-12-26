// 設定画面のチャット・言語節。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/responsive.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';
import '../../l10n/generated/app_localizations.dart';
import '../chat/chat_settings.dart';
import 'general_settings.dart';
import 'settings_widgets.dart';

class SettingsChatSection extends ConsumerWidget {
  const SettingsChatSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final isMobile = ref.watch(isMobilePlatformProvider);
    final s = ref.watch(chatSettingsProvider).value ?? const ChatSettings();
    final n = ref.read(chatSettingsProvider.notifier);
    final general =
        ref.watch(generalSettingsProvider).value ?? const GeneralSettings();
    final generalNotifier = ref.read(generalSettingsProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (!isMobile) ...[
          Text(l10n.settingsChatSendKeyTitle, style: text.section),
          const SizedBox(height: 10),
          for (final mode in SendKeyMode.values)
            SettingsChoiceCard(
              selected: s.sendKeyMode == mode,
              title: mode.label(l10n),
              subtitle: mode.description(l10n),
              tapKey: Key('settings.sendKey.${mode.name}'),
              onTap: () =>
                  unawaited(n.change((cur) => cur.copyWith(sendKeyMode: mode))),
            ),
          const SizedBox(height: 8),
          Text(l10n.settingsChatImeNote, style: text.dim),
          const SizedBox(height: 24),
        ],
        Text(l10n.settingsChatImageUploadTitle, style: text.section),
        const SizedBox(height: 10),
        MvCard(
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.settingsChatAutoResizeUploadImages,
                        style: const TextStyle(fontSize: 13),
                      ),
                      Text(
                        l10n.settingsChatAutoResizeUploadImagesSub,
                        style: text.handle,
                      ),
                    ],
                  ),
                ),
                Switch(
                  key: const Key('settings.autoResizeUploadImages'),
                  value: general.autoResizeUploadImages,
                  onChanged: (v) => unawaited(
                    generalNotifier.change(
                      (cur) => cur.copyWith(autoResizeUploadImages: v),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        MvCard(
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.settingsChatConvertUploadImagesToWebp,
                        style: const TextStyle(fontSize: 13),
                      ),
                      Text(
                        l10n.settingsChatConvertUploadImagesToWebpSub,
                        style: text.handle,
                      ),
                    ],
                  ),
                ),
                Switch(
                  key: const Key('settings.convertUploadImagesToWebp'),
                  value: general.convertUploadImagesToWebp,
                  onChanged: (v) => unawaited(
                    generalNotifier.change(
                      (cur) => cur.copyWith(convertUploadImagesToWebp: v),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class SettingsLanguageSection extends ConsumerWidget {
  const SettingsLanguageSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.appText;

    final l10n = context.l10n;
    final selectedLocale = ref.watch(localeSettingsProvider).value?.locale;
    final n = ref.read(localeSettingsProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(l10n.settingsLanguageTitle, style: text.section),
        const SizedBox(height: 6),
        Text(l10n.settingsLanguageDescription, style: text.dim),
        const SizedBox(height: 10),
        SettingsChoiceCard(
          selected: selectedLocale == null,
          title: l10n.settingsLanguageSystem,
          subtitle: l10n.settingsLanguageSystemSub,
          tapKey: const Key('settings.language.system'),
          onTap: () => unawaited(n.setLocale(null)),
        ),
        for (final locale in AppLocalizations.supportedLocales)
          SettingsChoiceCard(
            selected: selectedLocale == locale,
            title: localeNativeName(locale),
            tapKey: Key('settings.language.${locale.toLanguageTag()}'),
            onTap: () => unawaited(n.setLocale(locale.toLanguageTag())),
          ),
      ],
    );
  }
}
