// リアクション（m.annotation）の集計と表示。

import 'dart:async';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
// emoji_picker_flutter 4.x が package:flutter/material.dart の Theme / Localizations を参照するため。
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as legacy_material;
import 'package:flutter_localizations/flutter_localizations.dart'
    as legacy_l10n;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import '../../app/widgets/mxc_image.dart';
import 'custom_emoji_cache.dart';
import 'custom_emoji_view.dart';
import 'emoji_packs.dart';

class ReactionGroup {
  ReactionGroup(this.key);
  final String key;
  final List<Event> events = [];
  Event? mine;

  int get count => events.length;
}

/// イベントに付いたリアクションをキーごとに集計する（最初に付いた順）。
List<ReactionGroup> collectReactions(
  Event event,
  Timeline timeline,
  String? myUserId,
) {
  final groups = <String, ReactionGroup>{};
  final reactions =
      event.aggregatedEvents(timeline, RelationshipTypes.reaction).toList()
        ..sort((a, b) => a.originServerTs.compareTo(b.originServerTs));
  for (final r in reactions) {
    if (r.redacted) continue;
    final key = r.content.tryGetMap<String, Object?>('m.relates_to')?['key'];
    if (key is! String) continue;
    final g = groups.putIfAbsent(key, () => ReactionGroup(key));
    // 同じ人が同じキーで複数回付けていたら 1 回として数える。
    if (g.events.any((e) => e.senderId == r.senderId)) continue;
    g.events.add(r);
    if (r.senderId == myUserId) g.mine = r;
  }
  return groups.values.toList();
}

/// リアクションを付ける・外す（自分が付けていれば外す）。
Future<void> toggleReaction(Event event, Timeline timeline, String key) async {
  final client = event.room.client;
  final mine = collectReactions(
    event,
    timeline,
    client.userID,
  ).where((g) => g.key == key).firstOrNull?.mine;
  if (mine != null) {
    await mine.redactEvent();
  } else {
    await event.room.sendReaction(event.eventId, key);
  }
}

class ReactionChips extends StatelessWidget {
  const ReactionChips({
    super.key,
    required this.event,
    required this.timeline,
    required this.groups,
    required this.onPickMore,
    this.catalog,
  });

  final Event event;
  final Timeline timeline;
  final List<ReactionGroup> groups;
  final VoidCallback onPickMore;
  final EmojiCatalog? catalog;

  @override
  Widget build(BuildContext context) {
    final client = event.room.client;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final g in groups)
          Tooltip(
            message: g.events
                .map((e) => e.senderFromMemoryOrFallback.calcDisplayname())
                .join('、'),
            child: _ReactionPill(
              label: g.key,
              catalog: catalog,
              count: g.count,
              mine: g.mine != null,
              onTap: () => unawaited(
                runUiAction(
                  context,
                  () => toggleReaction(event, timeline, g.key),
                  errorMessage: context.l10n.chatReactionFailed,
                ),
              ),
            ),
          ),
        if (groups.isNotEmpty && event.room.canSendEvent(EventTypes.Reaction))
          _AddReactionPill(onTap: onPickMore),
        if (client.userID == null) const SizedBox.shrink(),
      ],
    );
  }
}

class _ReactionPill extends StatelessWidget {
  const _ReactionPill({
    required this.label,
    required this.count,
    required this.mine,
    required this.onTap,
    this.catalog,
  });

  final String label;
  final int count;
  final bool mine;
  final VoidCallback onTap;
  final EmojiCatalog? catalog;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final mxc = label.startsWith('mxc://') ? Uri.tryParse(label) : null;
    final Widget leading;
    if (mxc != null && mxc.scheme == 'mxc') {
      final known = catalog?.resolveByMxc(mxc);
      leading = known != null
          ? CustomEmoteImage.of(known, size: 18, tooltip: false)
          : SizedBox(
              width: 18,
              height: 18,
              child: MxcImage(
                uri: mxc,
                size: 18,
                fit: BoxFit.contain,
                thumbnailMethod: ThumbnailMethod.scale,
                cacheManager: CustomEmojiCache.instance.manager,
                placeholder: Icon(
                  Icons.image_outlined,
                  size: 15,
                  color: colors.textMuted,
                ),
              ),
            );
    } else {
      leading = Text(label, style: const TextStyle(fontSize: 14));
    }
    return Material(
      color: mine ? colors.accentSurface : colors.input,
      shape: StadiumBorder(
        side: BorderSide(
          color: mine ? colors.accentBright : colors.border,
          width: 1.2,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              leading,
              const SizedBox(width: 6),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: mine ? colors.accentText : colors.textSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddReactionPill extends StatelessWidget {
  const _AddReactionPill({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: colors.input,
      shape: StadiumBorder(side: BorderSide(color: colors.border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Icon(
            Icons.add_reaction_outlined,
            size: 15,
            color: colors.textMuted,
          ),
        ),
      ),
    );
  }
}

/// 絵文字を選ぶポップアップ。選ばれた絵文字を返す。
Future<String?> pickEmoji(BuildContext context) {
  final colors = context.appColors;
  final text = context.appText;
  final locale = Localizations.maybeLocaleOf(context) ?? const Locale('ja');
  final noRecentsLabel = context.l10n.chatEmojiNoRecents;
  return showDialog<String>(
    context: context,
    builder: (context) {
      final hasLegacyMaterialLocalizations =
          Localizations.of<legacy_material.MaterialLocalizations>(
            context,
            legacy_material.MaterialLocalizations,
          ) !=
          null;
      Widget picker = legacy_material.Theme(
        data: legacy_material.ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          fontFamily: MvFonts.sans,
          fontFamilyFallback: MvFonts.sansFallback,
          colorScheme: legacy_material.ColorScheme.dark(
            primary: colors.accentBright,
            surface: colors.card,
            onSurface: colors.text,
            outlineVariant: colors.border,
          ),
        ),
        child: EmojiPicker(
          onEmojiSelected: (_, emoji) => Navigator.pop(context, emoji.emoji),
          config: Config(
            height: 400,
            locale: locale,
            emojiViewConfig: EmojiViewConfig(
              backgroundColor: colors.card,
              columns: 8,
              emojiSizeMax: 26,
              noRecents: Text(
                noRecentsLabel,
                style: text.dim,
                textAlign: TextAlign.center,
              ),
            ),
            categoryViewConfig: CategoryViewConfig(
              initCategory: Category.SMILEYS,
              backgroundColor: colors.cardRaised,
              indicatorColor: colors.accentBright,
              iconColorSelected: colors.accentBright,
              iconColor: colors.textDim,
              dividerColor: colors.border,
            ),
            bottomActionBarConfig: const BottomActionBarConfig(enabled: false),
            searchViewConfig: SearchViewConfig(
              backgroundColor: colors.cardRaised,
            ),
            skinToneConfig: const SkinToneConfig(enabled: false),
          ),
        ),
      );
      if (!hasLegacyMaterialLocalizations) {
        picker = Localizations.override(
          context: context,
          delegates: const [
            // ignore: deprecated_member_use
            legacy_l10n.GlobalMaterialLocalizations.delegate,
          ],
          child: picker,
        );
      }
      return Dialog(
        backgroundColor: colors.card,
        child: SizedBox(
          width: 360,
          height: 400,
          child: ClipRRect(borderRadius: MvRadius.brCard, child: picker),
        ),
      );
    },
  );
}

/// よく使うリアクション（ホバー時のクイックリアクション）。
const quickReactions = ['👍', '❤️', '😂', '🎉', '👀', '✨'];
