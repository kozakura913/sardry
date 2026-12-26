// 設定画面の通知節。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';
import '../../platform/notification_settings.dart';

class SettingsNotificationSection extends ConsumerWidget {
  const SettingsNotificationSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final s =
        ref.watch(notificationSettingsProvider).value ??
        const NotificationSettings();
    final n = ref.read(notificationSettingsProvider.notifier);
    Widget toggle(
      String title,
      String sub,
      bool value,
      NotificationSettings Function(bool) f, {
      bool enabled = true,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MvCard(
        shadow: false,
        color: colors.cardRaised,
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      color: enabled ? null : colors.textMuted,
                    ),
                  ),
                  Text(sub, style: text.handle),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: enabled
                  ? (v) => unawaited(n.change((_) => f(v)))
                  : null,
            ),
          ],
        ),
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        toggle(
          l10n.settingsNotificationsShow,
          l10n.settingsNotificationsShowSub,
          s.enabled,
          (v) => s.copyWith(enabled: v),
        ),
        toggle(
          l10n.settingsNotificationsMentionsOnly,
          l10n.settingsNotificationsMentionsOnlySub,
          s.mentionsAndDmsOnly,
          (v) => s.copyWith(mentionsAndDmsOnly: v),
          enabled: s.enabled,
        ),
        toggle(
          l10n.settingsNotificationsSound,
          l10n.settingsNotificationsSoundSub,
          s.playSound,
          (v) => s.copyWith(playSound: v),
          enabled: s.enabled,
        ),
        const SizedBox(height: 8),
        Text(l10n.settingsNotificationsFocusedNote, style: text.dim),
      ],
    );
  }
}
