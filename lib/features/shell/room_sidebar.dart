// ルームサイドバー（スペースのカテゴリ・ルーム・ボイス参加者 / ホームの DM 一覧）。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';
import '../voice/voice_models.dart';
import '../voice/voice_providers.dart';
import 'home_list.dart';
import 'space_list.dart';
import 'voice_status_bar.dart';

export 'room_tiles.dart' show VoiceRoomTile;

class RoomSidebar extends ConsumerWidget {
  const RoomSidebar({super.key, this.onNavigate});

  /// ルームを選んだあと（モバイルでドロワーを閉じる）。
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nav = ref.watch(navProvider);
    final call =
        ref.watch(voiceCallStateProvider).value ?? const VoiceCallState();
    return SizedBox(
      width: MvSize.roomSidebar,
      child: Column(
        children: [
          Expanded(
            child: MvCard(
              shadow: false,
              child: nav.spaceId == null
                  ? HomeList(onNavigate: onNavigate)
                  : SpaceList(
                      key: ValueKey(nav.spaceId!),
                      spaceId: nav.spaceId!,
                      onNavigate: onNavigate,
                    ),
            ),
          ),
          if (call.isActive || call.status == VoiceConnectionStatus.failed) ...[
            const SizedBox(height: MvSize.gap),
            const VoiceStatusBar(),
          ],
        ],
      ),
    );
  }
}
