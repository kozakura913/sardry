// 設定画面のチャット・言語節。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../l10n/generated/app_localizations.dart';
import '../chat/chat_settings.dart';
import 'settings_widgets.dart';

class SettingsChatSection extends ConsumerWidget {
  const SettingsChatSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = ref.watch(chatSettingsProvider).value ?? const ChatSettings();
    final n = ref.read(chatSettingsProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(l10n.settingsChatSendKeyTitle, style: MvText.section),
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
        Text(l10n.settingsChatImeNote, style: MvText.dim),
      ],
    );
  }
}

class SettingsLanguageSection extends ConsumerWidget {
  const SettingsLanguageSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final selectedLocale = ref.watch(localeSettingsProvider).value?.locale;
    final n = ref.read(localeSettingsProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(l10n.settingsLanguageTitle, style: MvText.section),
        const SizedBox(height: 6),
        Text(l10n.settingsLanguageDescription, style: MvText.dim),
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
