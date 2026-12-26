// ルームの最初（最古）に表示するウェルカム表示。

import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';

class RoomStart extends StatelessWidget {
  const RoomStart({super.key, required this.room});
  final Room room;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;
    return Column(
      children: [
        Icon(Icons.tag, size: 40, color: colors.accentBright),
        const SizedBox(height: 8),
        Text(
          context.l10n.chatRoomWelcome(room.getLocalizedDisplayname()),
          style: text.header.copyWith(fontSize: 18),
        ),
        const SizedBox(height: 4),
        Text(context.l10n.chatRoomStartBody, style: text.dim),
      ],
    );
  }
}
