// サイドバーの 1 行。

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// サイドバーの 1 行。
class SidebarTile extends StatelessWidget {
  const SidebarTile({
    super.key,
    required this.selected,
    required this.onTap,
    required this.leading,
    required this.title,
    this.trailing = const [],
    this.unreadDot = false,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget leading;
  final Widget title;
  final List<Widget> trailing;
  final bool unreadDot;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: selected
            ? colors.accentSurface.withValues(alpha: 0.5)
            : colors.accentSurface.withValues(alpha: 0),
        shape: RoundedRectangleBorder(
          borderRadius: MvRadius.brMd,
          side: selected
              ? BorderSide(color: colors.accent, width: 1.3)
              : BorderSide(
                  color: colors.accent.withValues(alpha: 0),
                  width: 0,
                  style: BorderStyle.none,
                ),
        ),
        child: InkWell(
          borderRadius: MvRadius.brMd,
          hoverColor: colors.hover,
          onTap: onTap,
          child: SizedBox(
            height: 34,
            child: Row(
              children: [
                SizedBox(
                  width: 10,
                  child: unreadDot
                      ? Center(
                          child: Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              color: colors.accentBright,
                              shape: BoxShape.circle,
                            ),
                          ),
                        )
                      : null,
                ),
                SizedBox(width: 18, child: Center(child: leading)),
                const SizedBox(width: 8),
                Expanded(child: title),
                for (final t in trailing) ...[t, const SizedBox(width: 6)],
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
