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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: selected
            ? MvColors.accentSurface.withValues(alpha: 0.5)
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: MvRadius.brMd,
          side: selected
              ? const BorderSide(color: MvColors.accent, width: 1.3)
              : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: MvRadius.brMd,
          hoverColor: MvColors.hover,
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
                            decoration: const BoxDecoration(
                              color: MvColors.accentBright,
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
