// メンション補完の候補リスト。

import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/theme.dart';
import '../../app/widgets/mv_avatar.dart';

class MentionList extends StatelessWidget {
  const MentionList({
    super.key,
    required this.users,
    required this.selected,
    required this.onSelect,
  });
  final List<User> users;
  final int selected;
  final ValueChanged<User> onSelect;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: MvColors.cardRaised,
      borderRadius: MvRadius.brLg,
      border: Border.all(color: MvColors.border),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, u) in users.indexed)
          Material(
            color: i == selected ? MvColors.hover : Colors.transparent,
            borderRadius: MvRadius.brMd,
            child: InkWell(
              borderRadius: MvRadius.brMd,
              onTap: () => onSelect(u),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    MvAvatar(
                      name: u.calcDisplayname(),
                      seed: u.id,
                      mxc: u.avatarUrl,
                      size: 24,
                    ),
                    const SizedBox(width: 10),
                    Text(u.calcDisplayname(), style: MvText.user),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        u.id,
                        style: MvText.handle,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
