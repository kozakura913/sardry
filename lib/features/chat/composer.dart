// メッセージ入力欄。
//
// - 設定した送信キー（Enter / Ctrl+Enter / Shift+Enter）で送信（IME 変換中は送信しない）
// - モバイルでは Enter による送信を行わず（メンション候補確定を除き改行として扱う）、
//   送信ボタンのタップでのみ送信する
// - 返信・編集のプレビューバー
// - 添付: ファイル選択 / ドラッグ＆ドロップ / クリップボードの画像を貼り付け（Ctrl+V）
// - @ で始まる入力でメンバーを補完（@user:server を挿入し、SDK がピルに変換する）

import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:pasteboard/pasteboard.dart';

import '../../app/app.dart';
import '../../app/l10n.dart';
import '../../app/responsive.dart';
import '../../app/theme.dart';
import '../../core/logging.dart';
import '../../platform/heic_converter.dart';
import '../settings/general_settings.dart';
import 'attachment_preprocessor.dart';
import 'chat_settings.dart';
import 'composer_state.dart';
import 'composer_ui_state.dart';
import 'mention_list.dart';
import 'message_tile.dart';
import 'pending_attachment_strip.dart';
import 'pending_file.dart';
import 'reactions.dart';
import 'target_bar.dart';

export 'pending_file.dart';

part 'composer_attachments.dart';

class Composer extends ConsumerStatefulWidget {
  const Composer({
    super.key,
    required this.room,
    this.threadRootId,
    this.threadLastEventId,
    this.hint,
  });

  final Room room;
  final String? threadRootId;

  /// スレッド内の最新イベント（スレッド非対応クライアント向けの返信フォールバックに使う）。
  final String? Function()? threadLastEventId;
  final String? hint;

  @override
  ConsumerState<Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<Composer> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  bool _requestedParticipants = false;
  List<User>? _fetchedParticipants;

  String get _key => composerKey(widget.room.id, widget.threadRootId);

  ComposerUiController get _ui => ref.read(composerUiProvider(_key).notifier);

  @override
  void initState() {
    super.initState();
    _controller.addListener(_updateMentions);
    _focus.onKeyEvent = _onKey;
  }

  @override
  void didUpdateWidget(Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room.id != widget.room.id) {
      _requestedParticipants = false;
      _fetchedParticipants = null;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    // IME 変換中は変換確定 Enter や候補移動キーを横取りしない。
    final isComposing =
        _controller.value.isComposingRangeValid &&
        !_controller.value.composing.isCollapsed;
    if (isComposing) return KeyEventResult.ignored;

    final shift = HardwareKeyboard.instance.isShiftPressed;
    final ctrl =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;

    final ui = ref.read(composerUiProvider(_key));
    if (ui.mentionCandidates.isNotEmpty) {
      if (e.logicalKey == LogicalKeyboardKey.arrowDown) {
        _ui.nextMention();
        return KeyEventResult.handled;
      }
      if (e.logicalKey == LogicalKeyboardKey.arrowUp) {
        _ui.previousMention();
        return KeyEventResult.handled;
      }
      if (!shift &&
          !ctrl &&
          !alt &&
          (e.logicalKey == LogicalKeyboardKey.enter ||
              e.logicalKey == LogicalKeyboardKey.numpadEnter ||
              e.logicalKey == LogicalKeyboardKey.tab)) {
        if (e is KeyDownEvent) {
          _insertMention(ui.mentionCandidates[ui.mentionIndex]);
        }
        return KeyEventResult.handled;
      }
      if (e.logicalKey == LogicalKeyboardKey.escape) {
        _ui.clearMentionCandidates();
        return KeyEventResult.handled;
      }
    }

    final sendKeyMode =
        (ref.read(chatSettingsProvider).value ?? const ChatSettings())
            .sendKeyMode;
    if (matchesSendKeyEvent(
      event: e,
      mode: sendKeyMode,
      isComposing: isComposing,
      shift: shift,
      ctrl: ctrl,
      alt: alt,
      isMobile: ref.read(isMobilePlatformProvider),
    )) {
      if (e is KeyDownEvent) {
        unawaited(_send());
      }
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      final target = ref.read(composerTargetProvider(_key));
      if (!target.isEmpty) {
        _cancelTarget();
        return KeyEventResult.handled;
      }
    }
    if (ctrl && e.logicalKey == LogicalKeyboardKey.keyV) {
      unawaited(_pasteImage());
      // テキストの貼り付けは TextField に任せる。
      return KeyEventResult.ignored;
    }
    // 空の状態で ↑ を押すと、自分の最後のメッセージを編集する（Discord と同じ）。
    if (e.logicalKey == LogicalKeyboardKey.arrowUp &&
        _controller.text.isEmpty) {
      final last = _lastOwnMessage();
      if (last != null) {
        _startEdit(last);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  Event? _lastOwnMessage() {
    final me = widget.room.client.userID;
    final last = widget.room.lastEvent;
    if (last != null &&
        last.senderId == me &&
        last.type == EventTypes.Message &&
        last.messageType == MessageTypes.Text &&
        !last.redacted) {
      return last;
    }
    return null;
  }

  void _startEdit(Event e) {
    ref.read(composerTargetProvider(_key).notifier).edit(e);
  }

  void _cancelTarget() {
    final wasEditing = ref.read(composerTargetProvider(_key)).editing != null;
    ref.read(composerTargetProvider(_key).notifier).clear();
    if (wasEditing) _controller.clear();
  }

  // ---- メンション補完 ----

  Future<void> _fetchParticipants() async {
    final roomId = widget.room.id;
    try {
      final fetched = await widget.room.requestParticipants(const [
        Membership.join,
      ], true);
      if (!mounted || widget.room.id != roomId) return;
      _fetchedParticipants = fetched;
      _updateMentions();
    } catch (e, s) {
      if (!mounted || widget.room.id != roomId) return;
      _requestedParticipants = false;
      log('chat').fine('メンション補完用のメンバー取得に失敗しました', e, s);
    }
  }

  Iterable<User> _joinedParticipants() {
    final byId = <String, User>{};
    for (final u in _fetchedParticipants ?? const <User>[]) {
      byId[u.id] = u;
    }
    for (final u in widget.room.getParticipants(const [Membership.join])) {
      byId[u.id] = u;
    }
    return byId.values;
  }

  void _updateMentions() {
    final sel = _controller.selection;
    final text = _controller.text;
    if (!sel.isValid ||
        !sel.isCollapsed ||
        sel.baseOffset < 0 ||
        sel.baseOffset > text.length) {
      _ui.clearMentionCandidates();
      return;
    }
    final before = text.substring(0, sel.baseOffset);
    final m = RegExp(r'(?:^|\s)@([^\s@]*)$').firstMatch(before);
    if (m == null) {
      _ui.clearMentionCandidates();
      return;
    }
    if (!_requestedParticipants) {
      _requestedParticipants = true;
      unawaited(_fetchParticipants());
    }
    final q = m.group(1)!.toLowerCase();
    final me = widget.room.client.userID;
    final canMentionRoom =
        me != null && widget.room.canSendNotification(UserId(me));
    final candidates = <MentionCandidate>[
      if (canMentionRoom && q.isNotEmpty && 'room'.startsWith(q))
        const RoomMentionCandidate(),
      ..._joinedParticipants()
          .where((u) => u.id != me)
          .where(
            (u) =>
                u.id.toLowerCase().contains(q) ||
                u.calcDisplayname().toLowerCase().contains(q),
          )
          .map(UserMentionCandidate.new),
    ].take(8).toList();
    _ui.setMentionCandidates(candidates);
  }

  void _insertMention(MentionCandidate candidate) {
    final sel = _controller.selection;
    final text = _controller.text;
    if (!sel.isValid || sel.baseOffset < 0 || sel.baseOffset > text.length) {
      _ui.clearMentionCandidates();
      return;
    }
    final before = text.substring(0, sel.baseOffset);
    final start = before.lastIndexOf('@');
    if (start < 0) {
      _ui.clearMentionCandidates();
      return;
    }
    final inserted = '${candidate.insertText} ';
    final newText = text.replaceRange(start, sel.baseOffset, inserted);
    _controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + inserted.length),
    );
    _ui.clearMentionCandidates();
    _focus.requestFocus();
  }

  // ---- 送信 ----

  Future<void> _send() async {
    if (ref.read(composerUiProvider(_key)).sending) return;
    final l10n = context.l10n;
    final sendKey = _key;
    final room = widget.room;
    final rawText = _controller.text;
    final text = rawText.trim();
    final target = ref.read(composerTargetProvider(sendKey));
    if (text.isEmpty && ref.read(composerUiProvider(sendKey)).pending.isEmpty) {
      return;
    }

    final threadRoot = widget.threadRootId == null
        ? null
        : EventId(widget.threadRootId!);
    EventId? threadLast;
    if (threadRoot != null) {
      threadLast = EventId(widget.threadLastEventId?.call() ?? threadRoot);
    }

    final files = ref.read(composerUiProvider(sendKey).notifier).beginSend();
    _controller.clear();
    final targetNotifier = ref.read(composerTargetProvider(sendKey).notifier);
    targetNotifier.clear();
    // await をまたいで widget / ref を触らないよう、使用する参照は先に取得する。
    final uiNotifier = ref.read(composerUiProvider(sendKey).notifier);

    var sentFiles = 0;
    var textSent = false;
    try {
      var autoResizeUploadImages = false;
      var convertUploadImagesToWebp = false;
      UploadImageProcessor? processImage;
      if (files.isNotEmpty) {
        // 添付がある場合のみ設定と画像プロセッサーを解決する。テキストのみの
        // 送信は設定の読み込み完了を待たない。
        final generalSettingsState = ref.read(generalSettingsProvider);
        final generalSettingsFuture = generalSettingsState.hasValue
            ? null
            : ref.read(generalSettingsProvider.future);
        processImage = ref.read(uploadImageProcessorProvider);
        final generalSettings = generalSettingsState.hasValue
            ? generalSettingsState.requireValue
            : await generalSettingsFuture!.catchError(
                (Object _) => const GeneralSettings(),
              );
        if (!mounted) return;
        autoResizeUploadImages = generalSettings.autoResizeUploadImages;
        convertUploadImagesToWebp = generalSettings.convertUploadImagesToWebp;
      }
      for (final f in files) {
        if (!mounted) return;
        var uploadBytes = f.bytes;
        var uploadName = f.name;
        if (autoResizeUploadImages || convertUploadImagesToWebp) {
          try {
            final prepared = await processImage!(
              f.bytes,
              name: f.name,
              maxDimension: autoResizeUploadImages
                  ? kDefaultMaxImageDimension
                  : null,
              convertJpegAndPngToWebp: convertUploadImagesToWebp,
            );
            uploadBytes = prepared.bytes;
            uploadName = prepared.name;
          } catch (e, s) {
            // 画像前処理は best-effort。失敗しても元バイト列・元ファイル名で
            // 送信を続ける。
            log('chat').warning('画像の前処理に失敗したため元の画像を送信します (${f.name})', e, s);
          }
        }
        if (!mounted) return;
        await room.sendFileEvent(
          MatrixFile.fromMimeType(bytes: uploadBytes, name: uploadName),
          threadRootEventId: threadRoot,
          threadLastEventId: threadLast,
        );
        sentFiles++;
      }
      if (text.isNotEmpty) {
        if (!mounted) return;
        await room.sendTextEvent(
          text,
          inReplyTo: target.replyTo,
          editEventId: target.editing?.eventId,
          threadRootEventId: threadRoot,
          threadLastEventId: threadLast,
        );
        textSent = true;
      }
    } catch (e, s) {
      log('chat').warning('送信に失敗しました', e, s);
      if (mounted && _key == sendKey) {
        final remainingFiles = files.sublist(sentFiles);
        final hasNewInput = _controller.text.isNotEmpty;
        final currentTarget = ref.read(composerTargetProvider(sendKey));
        final shouldRestoreText =
            !textSent &&
            text.isNotEmpty &&
            !hasNewInput &&
            currentTarget.isEmpty;
        if (shouldRestoreText && !target.isEmpty) {
          if (target.editing != null) {
            targetNotifier.edit(target.editing!);
          } else if (target.replyTo != null) {
            targetNotifier.reply(target.replyTo!);
          }
        }
        if (remainingFiles.isNotEmpty) {
          uiNotifier.prependPending(remainingFiles);
        }
        if (shouldRestoreText) {
          _controller.value = TextEditingValue(
            text: rawText,
            selection: TextSelection.collapsed(offset: rawText.length),
          );
        }
      }
      rootMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(l10n.chatSendFailedWithError('$e'))),
      );
    } finally {
      if (mounted) {
        // 送信中に別ルームへ切り替わると旧 sendKey の autoDispose プロバイダーが
        // 破棄されている可能性があるため、ref.read で安全に取得し直す。
        ref.read(composerUiProvider(sendKey).notifier).finishSend();
        _focus.requestFocus();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final target = ref.watch(composerTargetProvider(_key));
    final ui = ref.watch(composerUiProvider(_key));
    final isMobile = ref.watch(isMobilePlatformProvider);
    final chatSettings =
        ref.watch(chatSettingsProvider).value ?? const ChatSettings();
    // 編集を始めたら本文を入力欄に入れる。
    ref.listen(composerTargetProvider(_key), (prev, next) {
      final e = next.editing;
      if (e != null && prev?.editing?.eventId != e.eventId) {
        final body = messageBodyOf(e);
        _controller.value = TextEditingValue(
          text: body,
          selection: TextSelection.collapsed(offset: body.length),
        );
      }
      if (!next.isEmpty) _focus.requestFocus();
    });

    final canSend = widget.room.canSendDefaultMessages;
    final l10n = context.l10n;
    final hint =
        widget.hint ??
        l10n.chatComposerHint(widget.room.getLocalizedDisplayname());

    final box = Container(
      decoration: BoxDecoration(
        color: colors.input,
        borderRadius: MvRadius.brXl,
        border: Border.all(
          color: ui.dragging ? colors.accentBright : colors.border,
          width: ui.dragging ? 1.5 : 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!target.isEmpty)
            TargetBar(target: target, onCancel: _cancelTarget),
          if (ui.pending.isNotEmpty)
            PendingAttachmentStrip(
              files: ui.pending,
              onRemove: _ui.removePending,
            ),
          TextField(
            key: const Key('composer.input'),
            controller: _controller,
            focusNode: _focus,
            enabled: canSend,
            minLines: 1,
            maxLines: 8,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            style: TextStyle(fontSize: 14, color: colors.text),
            decoration: InputDecoration(
              hintText: canSend
                  ? hint
                  : widget.room.encrypted &&
                        !widget.room.client.encryptionEnabled
                  ? l10n.chatCannotPostNoEncryption
                  : l10n.chatCannotPost,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: l10n.chatAttachFile,
                  onPressed: canSend ? _pickFiles : null,
                  icon: const Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 20,
                  ),
                ),
                IconButton(
                  tooltip: l10n.chatEmoji,
                  onPressed: canSend
                      ? () async {
                          final emoji = await pickEmoji(context);
                          if (!mounted || emoji == null) return;
                          final sel = _controller.selection;
                          final pos = sel.isValid
                              ? sel.start
                              : _controller.text.length;
                          _controller.value = TextEditingValue(
                            text: _controller.text.replaceRange(
                              pos,
                              sel.isValid ? sel.end : pos,
                              emoji,
                            ),
                            selection: TextSelection.collapsed(
                              offset: pos + emoji.length,
                            ),
                          );
                          _focus.requestFocus();
                        }
                      : null,
                  icon: const Icon(Icons.emoji_emotions_outlined, size: 20),
                ),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.cardRaised,
                    borderRadius: MvRadius.brPill,
                    border: Border.all(color: colors.border),
                  ),
                  child: Text('MD', style: text.handle),
                ),
                const Spacer(),
                Tooltip(
                  message: target.editing != null
                      ? isMobile
                            ? l10n.commonSave
                            : l10n.chatSaveWithShortcut(
                                chatSettings.sendKeyMode.shortcutLabel,
                              )
                      : isMobile
                      ? l10n.chatSend
                      : l10n.chatSendWithShortcut(
                          chatSettings.sendKeyMode.shortcutLabel,
                        ),
                  child: FilledButton.icon(
                    key: const Key('composer.send'),
                    onPressed: canSend && !ui.sending ? _send : null,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.send, size: 16),
                    label: Text(
                      target.editing != null ? l10n.commonSave : l10n.chatSend,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ui.mentionCandidates.isNotEmpty)
          MentionList(
            candidates: ui.mentionCandidates,
            selected: ui.mentionIndex,
            onSelect: _insertMention,
          ),
        DropTarget(
          onDragEntered: (_) => _ui.setDragging(true),
          onDragExited: (_) => _ui.setDragging(false),
          onDragDone: (d) => unawaited(_onDrop(d)),
          child: box,
        ),
      ],
    );
  }
}
