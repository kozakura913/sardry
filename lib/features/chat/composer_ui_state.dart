// メッセージコンポーザのローカル UI 状態（ルーム × スレッドごと）。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import 'mention_list.dart';
import 'pending_file.dart';

part 'composer_ui_state.freezed.dart';

/// コンポーザの添付・ドラッグ・送信・メンション補完の状態。
@freezed
class ComposerUiState with _$ComposerUiState {
  const ComposerUiState({
    this.pending = const [],
    this.dragging = false,
    this.sending = false,
    this.mentionCandidates = const [],
    this.mentionIndex = 0,
  });

  /// 送信待ちの添付ファイル。
  final List<PendingFile> pending;

  /// ファイルをドラッグ中か。
  final bool dragging;

  /// 送信処理中か。
  final bool sending;

  /// メンション補完の候補。
  final List<MentionCandidate> mentionCandidates;

  /// メンション補完で選択中の候補インデックス。
  final int mentionIndex;
}

/// キーは `composerKey`（`roomId` または `roomId|threadRootId`）。
class ComposerUiController extends Notifier<ComposerUiState> {
  @override
  ComposerUiState build() => const ComposerUiState();

  @override
  bool updateShouldNotify(ComposerUiState previous, ComposerUiState next) =>
      // User の == は表示名・アバターを見ないため、候補の表示が変わっても
      // freezed の値等価だと通知が抑制される。旧 setState と同じく再構築する。
      !identical(previous, next);

  void addPending(PendingFile file) {
    state = state.copyWith(pending: [...state.pending, file]);
  }

  void addPendingFiles(List<PendingFile> files) {
    if (files.isEmpty) return;
    state = state.copyWith(pending: [...state.pending, ...files]);
  }

  void prependPending(List<PendingFile> files) {
    if (files.isEmpty) return;
    state = state.copyWith(pending: [...files, ...state.pending]);
  }

  void finishDrop(List<PendingFile> files) {
    state = state.copyWith(
      pending: [...state.pending, ...files],
      dragging: false,
    );
  }

  void removePending(PendingFile file) {
    final next = List<PendingFile>.of(state.pending)..remove(file);
    state = state.copyWith(pending: next);
  }

  void setDragging(bool dragging) {
    state = state.copyWith(dragging: dragging);
  }

  /// 添付ファイルを送信対象として取り出し、送信中にする。
  List<PendingFile> beginSend() {
    final files = List<PendingFile>.of(state.pending);
    state = state.copyWith(sending: true, pending: const []);
    return files;
  }

  void finishSend() {
    state = state.copyWith(sending: false);
  }

  void setMentionCandidates(List<MentionCandidate> candidates) {
    var nextIndex = 0;
    if (state.mentionCandidates.isNotEmpty &&
        state.mentionIndex >= 0 &&
        state.mentionIndex < state.mentionCandidates.length) {
      final selectedKey =
          state.mentionCandidates[state.mentionIndex].insertText;
      final preserved = candidates.indexWhere(
        (c) => c.insertText == selectedKey,
      );
      if (preserved >= 0) nextIndex = preserved;
    }
    state = state.copyWith(
      mentionCandidates: candidates,
      mentionIndex: nextIndex,
    );
  }

  void clearMentionCandidates() {
    if (state.mentionCandidates.isEmpty) return;
    state = state.copyWith(mentionCandidates: const []);
  }

  void nextMention() {
    final length = state.mentionCandidates.length;
    if (length == 0) return;
    state = state.copyWith(mentionIndex: (state.mentionIndex + 1) % length);
  }

  void previousMention() {
    final length = state.mentionCandidates.length;
    if (length == 0) return;
    state = state.copyWith(
      mentionIndex: (state.mentionIndex - 1 + length) % length,
    );
  }
}

final composerUiProvider = NotifierProvider.autoDispose
    .family<ComposerUiController, ComposerUiState, String>(
      (_) => ComposerUiController(),
    );
