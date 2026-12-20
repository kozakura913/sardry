// スペース・チャンネル・DM 作成のダイアログ UI。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' hide Visibility;
import 'package:matrix/matrix.dart' as mx show Visibility;

import '../../app/app.dart';
import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../core/client_manager.dart';
import 'space_actions.dart';
import 'space_tree.dart';

void _toast(String text) =>
    rootMessengerKey.currentState?.showSnackBar(SnackBar(content: Text(text)));

Future<void> showCreateChannelDialog(
  BuildContext context,
  WidgetRef ref, {
  required Room parent,
  ChannelKind kind = ChannelKind.text,
}) async {
  final l10n = context.l10n;
  final name = TextEditingController();
  var selected = kind;
  var encrypted = true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(
          l10n.spacesCreateChannelTitle(parent.getLocalizedDisplayname()),
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<ChannelKind>(
                segments: [
                  ButtonSegment(
                    value: ChannelKind.text,
                    icon: const Icon(Icons.tag),
                    label: Text(l10n.spacesChannelKindText),
                  ),
                  ButtonSegment(
                    value: ChannelKind.voice,
                    icon: const Icon(Icons.volume_up_outlined),
                    label: Text(l10n.spacesChannelKindVoice),
                  ),
                ],
                selected: {selected},
                onSelectionChanged: (s) => setState(() => selected = s.first),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: name,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: l10n.spacesChannelNameHint,
                ),
                onSubmitted: (_) => Navigator.pop(context, true),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: encrypted,
                onChanged: (v) => setState(() => encrypted = v),
                title: Text(
                  l10n.spacesChannelEncrypted,
                  style: const TextStyle(fontSize: 13),
                ),
                subtitle: Text(
                  l10n.spacesChannelEncryptionIrreversible,
                  style: MvText.dim,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.spacesCreate),
          ),
        ],
      ),
    ),
  );
  final text = name.text.trim();
  name.dispose();
  if (ok != true || text.isEmpty) return;
  try {
    final client = ref.read(clientProvider);
    final id = await createChannel(
      client,
      parent: parent,
      name: text,
      kind: selected,
      encrypted: encrypted,
    );
    await waitForRoomJoinInSync(client, id);
    ref
        .read(navProvider.notifier)
        .openRoom(
          id,
          view: selected == ChannelKind.voice ? MainView.voice : MainView.chat,
        );
  } catch (e) {
    _toast(l10n.spacesCreateChannelFailed('$e'));
  }
}

/// スペースの作成・参加。
Future<void> showAddSpaceDialog(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final create = TextEditingController();
  final join = TextEditingController();
  final result = await showDialog<(bool, String)>(
    context: context,
    builder: (context) => DefaultTabController(
      length: 2,
      child: AlertDialog(
        title: Text(l10n.spacesTitle),
        content: SizedBox(
          width: 420,
          height: 170,
          child: Column(
            children: [
              TabBar(
                tabs: [
                  Tab(text: l10n.spacesTabCreate),
                  Tab(text: l10n.spacesTabJoin),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: TabBarView(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: create,
                          decoration: InputDecoration(
                            hintText: l10n.spacesNameHint,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () =>
                              Navigator.pop(context, (true, create.text)),
                          child: Text(l10n.spacesCreate),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: join,
                          decoration: InputDecoration(
                            hintText: l10n.spacesJoinHint,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () =>
                              Navigator.pop(context, (false, join.text)),
                          child: Text(l10n.spacesJoin),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  create.dispose();
  join.dispose();
  if (result == null || result.$2.trim().isEmpty) return;
  final client = ref.read(clientProvider);
  try {
    final RoomId id;
    if (result.$1) {
      id = await client.createSpace(
        name: result.$2.trim(),
        visibility: mx.Visibility.private,
        waitForSync: true,
      );
    } else {
      id = await joinByAddress(client, result.$2);
    }
    ref.read(navProvider.notifier).selectSpace(id);
  } catch (e) {
    _toast(l10n.spacesActionFailed('$e'));
  }
}

/// `#alias:server`、`!id:server`、matrix.to のリンクで参加する。
Future<RoomId> joinByAddress(Client client, String input) async {
  var s = input.trim();
  final via = <String>[];
  final link = Uri.tryParse(s);
  if (link != null && link.host == 'matrix.to') {
    final frag = Uri.parse(
      link.fragment.startsWith('/')
          ? link.fragment.substring(1)
          : link.fragment,
    );
    s = Uri.decodeComponent(frag.path);
    via.addAll(frag.queryParametersAll['via'] ?? const []);
  }
  return joinRoomAndWait(client, s, via: via.isEmpty ? null : via);
}

/// DM を開始する（既にあればそれを開く）。
Future<void> showStartDirectChatDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final l10n = context.l10n;
  final c = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.spacesDmTitle),
      content: SizedBox(
        width: 380,
        child: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(hintText: '@user:matrix.org'),
          onSubmitted: (_) => Navigator.pop(context, true),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.spacesDmStart),
        ),
      ],
    ),
  );
  final mxid = c.text.trim();
  c.dispose();
  if (ok != true || !mxid.isValidMatrixIdStrict() || !mxid.startsWith('@')) {
    if (ok == true) _toast(l10n.spacesDmInvalidUserId);
    return;
  }
  try {
    final client = ref.read(clientProvider);
    final id = await client.startDirectChat(
      UserId(mxid),
      enableEncryption: client.encryptionEnabled,
    );
    ref.read(navProvider.notifier)
      ..selectSpace(null)
      ..openRoom(id);
  } catch (e) {
    _toast(l10n.spacesDmStartFailed('$e'));
  }
}
