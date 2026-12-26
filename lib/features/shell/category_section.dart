// サイドバーのカテゴリ節（折りたたみとルーム一覧）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../core/client_manager.dart';
import '../spaces/space_actions.dart';
import '../spaces/space_tree.dart';
import 'room_tiles.dart';

class CategorySection extends ConsumerStatefulWidget {
  const CategorySection({
    super.key,
    required this.category,
    required this.space,
    required this.canManage,
    this.onNavigate,
  });

  final RoomCategory category;
  final Room space;
  final bool canManage;
  final VoidCallback? onNavigate;

  @override
  ConsumerState<CategorySection> createState() => _CategorySectionState();
}

class _CategorySectionState extends ConsumerState<CategorySection> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final cat = widget.category;
    final nav = ref.watch(navProvider);
    final client = ref.watch(clientProvider);
    final parent = cat.isDefault
        ? widget.space
        : client.getRoomById(RoomId(cat.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _collapsed = !_collapsed),
                  child: Text(
                    '${_collapsed ? '▶' : '▼'} ${cat.name}',
                    style: text.category,
                  ),
                ),
              ),
              if (widget.canManage && parent != null)
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => unawaited(
                    showCreateRoomDialog(
                      context,
                      ref,
                      parent: parent,
                      kind: cat.kind ?? RoomKind.text,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.add, size: 16, color: colors.textDim),
                  ),
                ),
            ],
          ),
        ),
        if (!_collapsed)
          for (final room in cat.rooms)
            room.kind == RoomKind.voice
                ? VoiceRoomTile(
                    entry: room,
                    selected: nav.roomId == room.roomId,
                    onNavigate: widget.onNavigate,
                  )
                : TextRoomTile(
                    entry: room,
                    selected: nav.roomId == room.roomId,
                    onNavigate: widget.onNavigate,
                  ),
      ],
    );
  }
}
