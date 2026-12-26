// Android のバッテリー最適化（Doze）除外状態カード。

import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';

/// Android のバッテリー最適化（Doze）除外状態と設定画面への導線。
class VoiceBatteryOptimizationCard extends StatelessWidget {
  const VoiceBatteryOptimizationCard({
    super.key,
    required this.ignoring,
    required this.onOpenSettings,
  });

  /// 除外済みなら true、未除外なら false、読み込み中は null。
  final bool? ignoring;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final l10n = context.l10n;
    final (icon, color, message) = switch (ignoring) {
      true => (
        Icons.battery_saver_rounded,
        colors.online,
        l10n.voiceSettingsBatteryExempt,
      ),
      false => (
        Icons.battery_alert_rounded,
        colors.warning,
        l10n.voiceSettingsBatteryNotExempt,
      ),
      null => (
        Icons.battery_unknown_rounded,
        colors.textDim,
        l10n.voiceSettingsBatteryChecking,
      ),
    };
    return MvCard(
      shadow: false,
      color: colors.cardRaised,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(message, style: const TextStyle(fontSize: 12.5)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: InkWell(
              borderRadius: MvRadius.brPill,
              onTap: onOpenSettings,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colors.accentSurface,
                  borderRadius: MvRadius.brPill,
                  border: Border.all(color: colors.accentBright),
                ),
                child: Text(
                  l10n.voiceSettingsOpenBatterySettings,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colors.accentText,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
