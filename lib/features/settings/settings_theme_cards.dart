// 設定「外観」で使うテーマカード・スウォッチ・カスタムテーマ行。

import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';

/// 組み込みテーマのスウォッチカード。
class SettingsThemeCard extends StatelessWidget {
  const SettingsThemeCard({
    super.key,
    required this.name,
    required this.palette,
    required this.selected,
    required this.onTap,
    required this.tapKey,
    required this.exportKey,
    required this.onExport,
  });

  final String name;
  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;
  final Key tapKey;
  final Key exportKey;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected
            ? colors.accentSurface.withValues(alpha: 0.45)
            : colors.cardRaised,
        shape: RoundedRectangleBorder(
          borderRadius: MvRadius.brLg,
          side: BorderSide(color: selected ? colors.accent : colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: tapKey,
          borderRadius: MvRadius.brLg,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _ThemeSwatch(palette: palette)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: selected ? colors.accentText : colors.text,
                        ),
                      ),
                    ),
                    if (selected) ...[
                      const SizedBox(width: 2),
                      Icon(
                        Icons.check_circle,
                        size: 14,
                        color: colors.accentBright,
                      ),
                    ],
                    IconButton(
                      key: exportKey,
                      tooltip: context.l10n.settingsThemeExport,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 24,
                        height: 24,
                      ),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.file_download_outlined,
                        size: 15,
                        color: selected ? colors.accentText : colors.textMuted,
                      ),
                      onPressed: onExport,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// カスタムテーマ 1 件分の行（選択・メニュー）。
class SettingsCustomThemeRow extends StatelessWidget {
  const SettingsCustomThemeRow({
    super.key,
    required this.definition,
    required this.palette,
    required this.selected,
    required this.onSelect,
    required this.onEdit,
    required this.onExport,
    required this.onDuplicate,
    required this.onDelete,
  });

  final AppThemeDefinition definition;
  final AppPalette palette;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onEdit;
  final VoidCallback onExport;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final l10n = context.l10n;
    final text = context.appText;
    Widget menuItem(IconData icon, String label, {bool danger = false}) => Row(
      children: [
        Icon(icon, size: 17, color: danger ? colors.danger : colors.textMuted),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: danger ? colors.danger : colors.text,
          ),
        ),
      ],
    );
    return Material(
      color: selected
          ? colors.accentSurface.withValues(alpha: 0.45)
          : colors.cardRaised,
      shape: RoundedRectangleBorder(
        borderRadius: MvRadius.brLg,
        side: BorderSide(color: selected ? colors.accent : colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              key: Key('settings.themeColor.${definition.id}'),
              onTap: onSelect,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                child: Row(
                  children: [
                    Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: selected ? colors.accentBright : colors.textMuted,
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 52,
                      height: 34,
                      child: _ThemeSwatch(palette: palette),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            definition.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: selected ? colors.accentText : colors.text,
                            ),
                          ),
                          Text(
                            l10n.settingsThemeCustomMeta,
                            style: text.handle,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          PopupMenuButton<String>(
            key: Key('settings.themeCustom.menu.${definition.id}'),
            icon: Icon(Icons.more_vert, size: 18, color: colors.textMuted),
            onSelected: (value) => switch (value) {
              'edit' => onEdit(),
              'export' => onExport(),
              'duplicate' => onDuplicate(),
              'delete' => onDelete(),
              _ => null,
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                key: Key('settings.themeCustom.edit.${definition.id}'),
                value: 'edit',
                child: menuItem(Icons.edit_outlined, l10n.settingsThemeEdit),
              ),
              PopupMenuItem(
                key: Key('settings.themeCustom.export.${definition.id}'),
                value: 'export',
                child: menuItem(
                  Icons.file_download_outlined,
                  l10n.settingsThemeExport,
                ),
              ),
              PopupMenuItem(
                key: Key('settings.themeCustom.duplicate.${definition.id}'),
                value: 'duplicate',
                child: menuItem(
                  Icons.copy_outlined,
                  l10n.settingsThemeDuplicate,
                ),
              ),
              PopupMenuItem(
                key: Key('settings.themeCustom.delete.${definition.id}'),
                value: 'delete',
                child: menuItem(
                  Icons.delete_outline,
                  l10n.settingsThemeDelete,
                  danger: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 80;
        return Container(
          decoration: BoxDecoration(
            color: p.background,
            borderRadius: MvRadius.brSm,
            border: Border.all(color: p.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: compact
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: ColoredBox(color: p.background)),
                    Expanded(child: ColoredBox(color: p.card)),
                    Expanded(child: ColoredBox(color: p.accent)),
                    Expanded(child: ColoredBox(color: p.accentBright)),
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(width: 20, color: p.card),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 22,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: p.accent,
                                    borderRadius: MvRadius.brPill,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Container(
                                  width: 10,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: p.accentBright,
                                    borderRadius: MvRadius.brPill,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Container(
                              width: 32,
                              height: 7,
                              decoration: BoxDecoration(
                                color: p.card,
                                borderRadius: MvRadius.brSm,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}
