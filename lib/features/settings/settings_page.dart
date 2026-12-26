// 設定画面（一般・アカウント・暗号化・チャット・言語・音声・カメラ・画面共有・通知・ログアウト）。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';
import '../../l10n/generated/app_localizations.dart';
import '../voice/ui/camera_settings_page.dart';
import '../voice/ui/screen_share_settings_page.dart';
import '../voice/ui/voice_settings_page.dart';
import '../voice/voice_providers.dart';
import 'settings_about_section.dart';
import 'settings_account_section.dart';
import 'settings_appearance_section.dart';
import 'settings_chat_section.dart';
import 'settings_general_section.dart';
import 'settings_notification_section.dart';

export 'settings_account_section.dart' show confirmLogout;

Future<void> openSettings(BuildContext context, {SettingsSection? section}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsPage(initialSection: section),
      ),
    );

enum SettingsSection {
  general,
  appearance,
  account,
  security,
  chat,
  language,
  voice,
  camera,
  screenShare,
  notifications,
  about,
}

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key, this.initialSection});
  final SettingsSection? initialSection;

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  SettingsSection _section = SettingsSection.general;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialSection;
    if (initial != null) _section = initial;
  }

  @override
  void didUpdateWidget(covariant SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final initial = widget.initialSection;
    if (initial != null && initial != oldWidget.initialSection) {
      _section = initial;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final l10n = context.l10n;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    // カメラは Android / iOS、画面共有は Linux / Windows でのみ意味があるため、
    // 非対応プラットフォームでは節ごと隠す。
    final showCamera = ref.watch(voiceCameraUiSupportedProvider);
    final showScreenShare = ref.watch(voiceScreenShareUiSupportedProvider);
    bool isSupported(SettingsSection s) => switch (s) {
      SettingsSection.camera => showCamera,
      SettingsSection.screenShare => showScreenShare,
      _ => true,
    };
    final sections = [
      for (final s in SettingsSection.values)
        if (isSupported(s)) s,
    ];
    final initialSection = widget.initialSection;
    // 非対応プラットフォームのセクションが指定された場合は直接表示せず、
    // 狭い画面ではメニュー一覧、広い画面では一般節へフォールバックする。
    if (!wide && initialSection != null && isSupported(initialSection)) {
      // 狭い画面でセクション指定がある場合は、設定メニュー一覧を挟まず
      // 詳細ページを直接表示する（戻るボタンで呼び出し元へ戻る）。
      return Scaffold(
        backgroundColor: colors.base,
        appBar: AppBar(
          title: Text(_titleOf(l10n, initialSection)),
          backgroundColor: colors.base,
        ),
        // AppBar が status bar 分を処理するので上は詰めない。
        // 各セクションの ListView は明示 padding を使うため、
        // ナビゲーションバーの下に隠れないようここで一括して回避する。
        body: SafeArea(top: false, child: _content(initialSection)),
      );
    }
    final selected = sections.contains(_section)
        ? _section
        : SettingsSection.general;
    final nav = _Nav(
      selected: selected,
      sections: sections,
      onSelect: (s) {
        setState(() => _section = s);
        if (!wide) {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (routeContext) => Scaffold(
                appBar: AppBar(
                  title: Text(_titleOf(routeContext.l10n, s)),
                  backgroundColor: colors.base,
                ),
                // AppBar が status bar 分を処理するので上は詰めない。
                // 各セクションの ListView は明示 padding を使うため、
                // ナビゲーションバーの下に隠れないようここで一括して回避する。
                body: SafeArea(top: false, child: _content(s)),
              ),
            ),
          );
        }
      },
    );
    return Scaffold(
      backgroundColor: colors.base,
      appBar: AppBar(
        title: Text(l10n.settingsTitle),
        backgroundColor: colors.base,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        top: false,
        child: wide
            ? Padding(
                padding: const EdgeInsets.all(MvSize.gap),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 220,
                      child: MvCard(shadow: false, child: nav),
                    ),
                    const SizedBox(width: MvSize.gap),
                    Expanded(
                      child: MvCard(shadow: false, child: _content(selected)),
                    ),
                  ],
                ),
              )
            : nav,
      ),
    );
  }

  Widget _content(SettingsSection s) => switch (s) {
    SettingsSection.general => const SettingsGeneralSection(),
    SettingsSection.appearance => const SettingsAppearanceSection(),
    SettingsSection.account => const SettingsAccountSection(),
    SettingsSection.security => const SettingsSecuritySection(),
    SettingsSection.chat => const SettingsChatSection(),
    SettingsSection.language => const SettingsLanguageSection(),
    SettingsSection.voice => const VoiceSettingsPage(embedded: true),
    SettingsSection.camera => const CameraSettingsPage(embedded: true),
    SettingsSection.screenShare => const ScreenShareSettingsPage(
      embedded: true,
    ),
    SettingsSection.notifications => const SettingsNotificationSection(),
    SettingsSection.about => const SettingsAboutSection(),
  };
}

String _titleOf(AppLocalizations l10n, SettingsSection s) => switch (s) {
  SettingsSection.general => l10n.settingsSectionGeneral,
  SettingsSection.appearance => l10n.settingsSectionTheme,
  SettingsSection.account => l10n.settingsSectionAccount,
  SettingsSection.security => l10n.settingsSectionSecurity,
  SettingsSection.chat => l10n.settingsSectionChat,
  SettingsSection.language => l10n.settingsSectionLanguage,
  SettingsSection.voice => l10n.settingsSectionVoice,
  SettingsSection.camera => l10n.settingsSectionCamera,
  SettingsSection.screenShare => l10n.settingsSectionScreenShare,
  SettingsSection.notifications => l10n.settingsSectionNotifications,
  SettingsSection.about => l10n.settingsSectionAbout,
};

class _Nav extends StatelessWidget {
  const _Nav({
    required this.selected,
    required this.sections,
    required this.onSelect,
  });
  final SettingsSection selected;

  /// 表示するセクション（非対応プラットフォームの節は含まれない）。
  final List<SettingsSection> sections;
  final ValueChanged<SettingsSection> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final l10n = context.l10n;
    const icons = {
      SettingsSection.general: Icons.tune,
      SettingsSection.appearance: Icons.palette_outlined,
      SettingsSection.account: Icons.person_outline,
      SettingsSection.security: Icons.lock_outline,
      SettingsSection.chat: Icons.chat_bubble_outline,
      SettingsSection.language: Icons.language,
      SettingsSection.voice: Icons.mic_none,
      SettingsSection.camera: Icons.videocam_outlined,
      SettingsSection.screenShare: Icons.screen_share_outlined,
      SettingsSection.notifications: Icons.notifications_none,
      SettingsSection.about: Icons.info_outline,
    };
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        padding: const EdgeInsets.all(8),
        children: [
          for (final s in sections)
            ListTile(
              selected: s == selected,
              selectedTileColor: colors.accentSurface,
              selectedColor: colors.accentText,
              shape: const RoundedRectangleBorder(borderRadius: MvRadius.brMd),
              leading: Icon(icons[s], size: 20),
              title: Text(
                _titleOf(l10n, s),
                style: const TextStyle(fontSize: 13.5),
              ),
              onTap: () => onSelect(s),
            ),
        ],
      ),
    );
  }
}
