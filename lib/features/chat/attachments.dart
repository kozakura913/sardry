// 添付ファイル（画像のプレビュー・ライトボックス、ファイルのダウンロード）。
// 暗号化メディアは SDK の downloadAndDecryptAttachment で復号する。

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/app.dart';
import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/logging.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/network_status.dart';
import '../settings/general_settings.dart';
import 'attachment_cache.dart';
import 'attachment_lightbox.dart';

String formatBytes(int? bytes) {
  if (bytes == null || bytes < 0) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(1)} GB';
}

int? _positiveInt(Object? raw) {
  if (raw is num && raw.isFinite) {
    final value = raw.toInt();
    if (value > 0) return value;
  }
  return null;
}

/// 画像をダウンロードせずにイベントのメタデータから容量（バイト数）を特定する。
///
/// [thumbnail] が `true` かつイベントにサムネイルがある場合は
/// `info.thumbnail_info.size` を優先し、取得できなければ `info.size` を参照する。
/// 特定できない場合（欠落・型不正・0 以下）は `null` を返す。
int? imageAttachmentByteSize(Event event, {required bool thumbnail}) {
  final info = event.infoMap;
  if (thumbnail && event.hasThumbnail) {
    final thumbInfo = info['thumbnail_info'];
    if (thumbInfo is Map) {
      final thumbSize = _positiveInt(thumbInfo['size']);
      if (thumbSize != null) return thumbSize;
    }
  }
  return _positiveInt(info['size']);
}

class AttachmentView extends StatelessWidget {
  const AttachmentView({super.key, required this.event});
  final Event event;

  @override
  Widget build(BuildContext context) {
    final type = event.messageType;
    if (type == MessageTypes.Image || type == MessageTypes.Sticker) {
      return _ImageAttachment(event: event);
    }
    return FileAttachmentCard(event: event);
  }
}

class _ImageAttachment extends ConsumerStatefulWidget {
  const _ImageAttachment({required this.event});
  final Event event;

  @override
  ConsumerState<_ImageAttachment> createState() => _ImageAttachmentState();
}

class _ImageAttachmentState extends ConsumerState<_ImageAttachment> {
  Future<File>? _future;
  File? _cachedFile;
  bool _cacheChecked = false;
  bool _loadFailed = false;
  bool _lastAllowAutoLoad = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _resetAndCheckCache();
  }

  @override
  void didUpdateWidget(covariant _ImageAttachment oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.event;
    final current = widget.event;
    if (old.eventId != current.eventId ||
        old.roomId != current.roomId ||
        old.hasThumbnail != current.hasThumbnail) {
      _resetAndCheckCache();
    }
  }

  void _resetAndCheckCache() {
    final gen = ++_generation;
    _future = null;
    _cachedFile = null;
    _cacheChecked = false;
    _loadFailed = false;
    _lastAllowAutoLoad = false;
    unawaited(_checkCache(widget.event, gen));
  }

  Future<void> _checkCache(Event event, int gen) async {
    File? cached;
    try {
      cached = await getCachedAttachmentFile(event, thumbnail: true);
    } catch (_) {
      cached = null;
    }
    if (!mounted || gen != _generation) return;
    setState(() {
      _cachedFile = cached;
      _cacheChecked = true;
    });
  }

  void _startLoad(Event event) {
    final gen = _generation;
    final future = loadAttachmentFile(event, thumbnail: true);
    _future = future;
    _loadFailed = false;
    future.then(
      (_) {},
      onError: (Object _, StackTrace _) {
        if (!mounted || gen != _generation || !identical(_future, future)) {
          return;
        }
        setState(() {
          _future = null;
          _loadFailed = true;
        });
      },
    );
  }

  void _startManualLoad() {
    if (_future != null) return;
    setState(() {
      _startLoad(widget.event);
    });
  }

  Widget _buildImageFrame(
    BuildContext context, {
    required double width,
    required double height,
    required Widget child,
    VoidCallback? onTap,
  }) {
    final content = ClipRRect(
      borderRadius: MvRadius.brLg,
      child: Container(
        width: width,
        height: height,
        color: MvColors.input,
        child: child,
      ),
    );
    if (onTap == null) return content;
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(cursor: SystemMouseCursors.zoomIn, child: content),
    );
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final info = event.infoMap;
    final w = (info['w'] as num?)?.toDouble();
    final h = (info['h'] as num?)?.toDouble();
    const maxW = 360.0, maxH = 280.0;
    var dw = maxW, dh = 200.0;
    if (w != null && h != null && w > 0 && h > 0) {
      final scale = [maxW / w, maxH / h, 1.0].reduce((a, b) => a < b ? a : b);
      dw = w * scale;
      dh = h * scale;
    }

    // キャッシュ済みの場合は通信不要のため設定にかかわらず即座に表示する。
    final cached = _cachedFile;
    if (cached != null && _future == null) {
      return _buildImageFrame(
        context,
        width: dw,
        height: dh,
        onTap: () => _openLightbox(context, event),
        child: Image.file(
          cached,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (context, error, stackTrace) =>
              FileAttachmentCard(event: event, compact: true),
        ),
      );
    }

    final settingsAsync = ref.watch(generalSettingsProvider);
    final settingsReady = settingsAsync.hasValue || settingsAsync.hasError;
    final mode =
        settingsAsync.value?.imageAutoLoadMode ??
        const GeneralSettings().imageAutoLoadMode;
    final isMobileAsync = mode == ImageAutoLoadMode.wifiOnly
        ? ref.watch(isMobileNetworkProvider)
        : null;
    final networkReady =
        mode != ImageAutoLoadMode.wifiOnly ||
        (isMobileAsync?.hasValue ?? false) ||
        (isMobileAsync?.hasError ?? false);
    final isMobile = mode == ImageAutoLoadMode.wifiOnly
        ? isMobileAsync?.value
        : false;
    final allowAutoLoad =
        settingsReady &&
        networkReady &&
        shouldAutoLoadImage(mode: mode, isMobileNetwork: isMobile);

    // Wi-Fi 切替や設定変更で自動読み込みが新たに許可された場合は失敗状態を解除する。
    if (allowAutoLoad && !_lastAllowAutoLoad && _loadFailed) {
      _loadFailed = false;
    }
    _lastAllowAutoLoad = allowAutoLoad;

    if (_future == null && _cacheChecked && allowAutoLoad && !_loadFailed) {
      _startLoad(event);
    }

    final future = _future;
    if (future != null) {
      return _buildImageFrame(
        context,
        width: dw,
        height: dh,
        onTap: () => _openLightbox(context, event),
        child: FutureBuilder<File>(
          future: future,
          builder: (context, snap) {
            if (snap.hasData) {
              return Image.file(
                snap.data!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (context, error, stackTrace) =>
                    FileAttachmentCard(event: event, compact: true),
              );
            }
            if (snap.hasError) {
              return FileAttachmentCard(event: event, compact: true);
            }
            return const Center(
              child: SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          },
        ),
      );
    }

    if (!_cacheChecked || !settingsReady || !networkReady) {
      return _buildImageFrame(
        context,
        width: dw,
        height: dh,
        child: const Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    final l10n = context.l10n;
    final placeholderMinW = math.max(dw, 200.0);
    final placeholderMinH = math.max(dh, 120.0);

    if (_loadFailed) {
      return ClipRRect(
        borderRadius: MvRadius.brLg,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: placeholderMinW,
            maxWidth: maxW,
            minHeight: placeholderMinH,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: MvColors.cardRaised,
              borderRadius: MvRadius.brLg,
              border: Border.all(color: MvColors.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.broken_image_outlined,
                    color: MvColors.textMuted,
                    size: 28,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.chatAttachmentLoadFailed,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: MvColors.text),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    key: Key('chat.imageRetryButton.${event.eventId}'),
                    onPressed: _startManualLoad,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: Text(l10n.chatAttachmentRetry),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final sizeText = formatBytes(
      imageAttachmentByteSize(event, thumbnail: true),
    );
    final label = sizeText.isNotEmpty
        ? l10n.chatImageLoadButtonWithSize(sizeText)
        : l10n.chatImageLoadButton;

    return ClipRRect(
      borderRadius: MvRadius.brLg,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: placeholderMinW,
          maxWidth: maxW,
          minHeight: placeholderMinH,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: MvColors.cardRaised,
            borderRadius: MvRadius.brLg,
            border: Border.all(color: MvColors.border),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.image_outlined,
                  color: MvColors.textMuted,
                  size: 28,
                ),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  key: Key('chat.imageLoadButton.${event.eventId}'),
                  onPressed: _startManualLoad,
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: Text(label),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

void _openLightbox(BuildContext context, Event event) {
  unawaited(
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xE6000000),
      builder: (_) => AttachmentLightbox(
        event: event,
        onSave: (l10n) => unawaited(saveAttachment(event, l10n)),
      ),
    ),
  );
}

/// 添付を保存する（保存先はダイアログで選ぶ）。
Future<void> saveAttachment(Event event, AppLocalizations l10n) async {
  try {
    final file = await event.downloadAndDecryptAttachment();
    final saved = await FilePicker.saveFile(
      dialogTitle: l10n.chatChooseSaveLocation,
      fileName: file.name,
      bytes: file.bytes,
      mimeType: file.mimeType,
    );
    if (saved == null) return;
    rootMessengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(l10n.chatSavedFile(file.name))),
    );
  } catch (e, s) {
    log('chat').warning('添付を保存できません', e, s);
    rootMessengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(l10n.chatSaveFileFailed('$e'))),
    );
  }
}

class FileAttachmentCard extends StatelessWidget {
  const FileAttachmentCard({
    super.key,
    required this.event,
    this.compact = false,
  });
  final Event event;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = event.content.tryGet<String>('filename') ?? event.body;
    final size = formatBytes(event.infoMap['size'] as int?);
    final dims = (event.infoMap['w'] != null && event.infoMap['h'] != null)
        ? '${event.infoMap['w']}×${event.infoMap['h']}'
        : null;
    final meta = [
      ?dims,
      if (size.isNotEmpty) size,
      if (event.isAttachmentEncrypted) l10n.chatEncrypted,
    ].join(' ・ ');
    final icon = switch (event.messageType) {
      MessageTypes.Image => Icons.image_outlined,
      MessageTypes.Audio => Icons.audiotrack,
      MessageTypes.Video => Icons.movie_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
    return Container(
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: MvColors.cardRaised,
        borderRadius: MvRadius.brLg,
        border: Border.all(color: MvColors.accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: MvColors.accentSurface,
              borderRadius: MvRadius.brMd,
            ),
            child: Icon(icon, color: MvColors.accentBright, size: 22),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: MvColors.textStrong,
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(meta, style: MvText.handle),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: l10n.chatDownload,
            onPressed: () => unawaited(saveAttachment(event, l10n)),
            icon: const Icon(Icons.download, size: 18),
          ),
        ],
      ),
    );
  }
}
