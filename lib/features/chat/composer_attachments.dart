part of 'composer.dart';

/// ファイル選択・貼り付け・ドラッグ＆ドロップの添付パイプライン。
extension _ComposerAttachments on _ComposerState {
  // ---- 添付 ----

  Future<void> _pickFiles() async {
    final l10n = context.l10n;
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: l10n.chatChooseAttachFile,
      );
      if (!mounted || files.isEmpty) return;
      final rawFiles = <RawAttachment>[];
      for (final f in files) {
        try {
          final bytes = await f.readAsBytes();
          if (!mounted) return;
          rawFiles.add(RawAttachment(f.name, bytes));
        } catch (e, s) {
          log('chat').warning('選択したファイルを読めません: ${f.name}', e, s);
          if (!mounted) return;
          rootMessengerKey.currentState?.showSnackBar(
            SnackBar(content: Text(l10n.chatFileReadFailed(f.name, '$e'))),
          );
        }
      }
      if (!mounted || rawFiles.isEmpty) return;
      await _attachFiles(rawFiles);
    } catch (e, s) {
      log('chat').warning('ファイル選択に失敗しました', e, s);
      if (!mounted) return;
      rootMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(l10n.chatFilePickFailed('$e'))),
      );
    }
  }

  Future<void> _pasteImage() async {
    try {
      final image = await Pasteboard.image;
      if (image == null || image.isEmpty) return;
      if (!mounted) return;
      await _attachFiles([
        RawAttachment(
          'pasted_${DateTime.now().millisecondsSinceEpoch}.png',
          image,
        ),
      ]);
    } catch (e) {
      log('chat').fine('クリップボードの画像を読めません: $e');
    }
  }

  Future<void> _onDrop(DropDoneDetails details) async {
    final rawFiles = <RawAttachment>[];
    for (final f in details.files) {
      try {
        rawFiles.add(RawAttachment(f.name, await f.readAsBytes()));
      } catch (e) {
        log('chat').warning('ドロップしたファイルを読めません: ${f.name}', e);
      }
    }
    if (!mounted) return;
    _ui.setDragging(false);
    await _attachFiles(rawFiles);
  }

  /// ファイル選択・貼り付け・ドロップの共通添付パイプライン。
  Future<void> _attachFiles(List<RawAttachment> files) async {
    if (files.isEmpty || !mounted) return;
    try {
      final prepared = await ref.read(attachmentPreprocessorProvider)(
        files,
        context: context,
        heicConverter: ref.read(heicConverterProvider),
      );
      if (!mounted) return;
      for (final file in prepared) {
        await _attachPreparedFile(file);
      }
    } on Object catch (e, s) {
      log('chat').warning('添付ファイルの前処理に失敗しました', e, s);
      if (!mounted) return;
      rootMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(context.l10n.chatAttachPrepareFailed('$e'))),
      );
    }
  }

  /// 前処理済みファイルを送信待ちへ追加する。
  ///
  /// 将来 `feat/image-crop` を統合する際はここに切り抜きダイアログを挟む。
  Future<void> _attachPreparedFile(PreparedAttachment file) async {
    if (!mounted) return;
    _ui.addPending(PendingFile(file.name, file.bytes));
  }
}
