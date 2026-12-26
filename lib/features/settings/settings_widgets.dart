// 設定画面の各節で共用するウィジェット。

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// ラジオ選択のカード（送信キー・表示言語の選択で共用）。
class SettingsChoiceCard extends StatelessWidget {
  const SettingsChoiceCard({
    super.key,
    required this.selected,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.tapKey,
    this.enabled = true,
  });

  final bool selected;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  /// タップ対象（InkWell）に付けるテスト用キー。
  final Key? tapKey;

  /// 選択肢を選べるか。false の場合はタップ不可・無効表示になる。
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        checked: selected,
        enabled: enabled,
        inMutuallyExclusiveGroup: true,
        child: Material(
          color: selected
              ? colors.accentSurface.withValues(alpha: 0.45)
              : colors.cardRaised,
          shape: RoundedRectangleBorder(
            borderRadius: MvRadius.brLg,
            side: BorderSide(color: selected ? colors.accent : colors.border),
          ),
          child: InkWell(
            key: tapKey,
            borderRadius: MvRadius.brLg,
            onTap: enabled ? onTap : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: !enabled
                        ? colors.textMuted
                        : selected
                        ? colors.accentBright
                        : colors.textMuted,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: enabled ? null : colors.textMuted,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: enabled
                                ? text.handle
                                : text.handle.copyWith(color: colors.textMuted),
                          ),
                        ],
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
}
