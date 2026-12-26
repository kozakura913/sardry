// メンション補完の候補リスト。

import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_avatar.dart';

/// メンション補完の候補 1 件。
sealed class MentionCandidate {
  const MentionCandidate();

  /// 入力欄へ挿入する文字列（末尾スペースは呼び出し側で付与）。
  String get insertText;
}

/// 特定ユーザーへのメンション候補。
final class UserMentionCandidate extends MentionCandidate {
  const UserMentionCandidate(this.user);

  final User user;

  @override
  String get insertText => user.id;
}

/// `@room`（ルーム全体通知）のメンション候補。
final class RoomMentionCandidate extends MentionCandidate {
  const RoomMentionCandidate();

  @override
  String get insertText => '@room';
}

class MentionList extends StatelessWidget {
  const MentionList({
    super.key,
    required this.candidates,
    required this.selected,
    required this.onSelect,
  });
  final List<MentionCandidate> candidates;
  final int selected;
  final ValueChanged<MentionCandidate> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: colors.cardRaised,
        borderRadius: MvRadius.brLg,
        border: Border.all(color: colors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, candidate) in candidates.indexed)
            Material(
              color: i == selected
                  ? colors.hover
                  : colors.hover.withValues(alpha: 0),
              borderRadius: MvRadius.brMd,
              child: InkWell(
                borderRadius: MvRadius.brMd,
                onTap: () => onSelect(candidate),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: switch (candidate) {
                    RoomMentionCandidate() => Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: colors.accentSurface,
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.accent),
                          ),
                          child: Text(
                            '@',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: colors.accentText,
                              height: 1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '@room',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: colors.accentText,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.l10n.chatMentionRoomDescription,
                            style: text.handle,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    UserMentionCandidate(:final user) => Row(
                      children: [
                        MvAvatar(
                          name: user.calcDisplayname(),
                          seed: user.id,
                          mxc: user.avatarUrl,
                          size: 24,
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            user.calcDisplayname(),
                            style: text.user,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            user.id,
                            style: text.handle,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}
