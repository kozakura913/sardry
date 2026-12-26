// 添付画像のライトボックス表示。

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../l10n/generated/app_localizations.dart';
import 'attachment_cache.dart';

class AttachmentLightbox extends StatefulWidget {
  const AttachmentLightbox({
    super.key,
    required this.event,
    required this.onSave,
  });

  final Event event;
  final void Function(AppLocalizations l10n) onSave;

  @override
  State<AttachmentLightbox> createState() => _AttachmentLightboxState();
}

class _AttachmentLightboxState extends State<AttachmentLightbox> {
  late Future<File> _future;

  @override
  void initState() {
    super.initState();
    _future = loadAttachmentFile(widget.event, thumbnail: false);
  }

  void _retry() {
    setState(() {
      _future = loadAttachmentFile(
        widget.event,
        thumbnail: false,
        forceRefresh: true,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: InteractiveViewer(
              maxScale: 6,
              child: Center(
                child: FutureBuilder<File>(
                  key: ValueKey(_future),
                  future: _future,
                  builder: (context, snap) {
                    if (snap.hasData) {
                      return Image.file(
                        snap.data!,
                        gaplessPlayback: true,
                        errorBuilder: (context, error, stackTrace) =>
                            _LightboxLoadError(onRetry: _retry),
                      );
                    }
                    if (snap.hasError) {
                      return _LightboxLoadError(onRetry: _retry);
                    }
                    return const CircularProgressIndicator();
                  },
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 16,
          right: 16,
          child: Row(
            children: [
              IconButton.filledTonal(
                tooltip: l10n.commonSave,
                onPressed: () => widget.onSave(l10n),
                icon: const Icon(Icons.download),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: l10n.commonClose,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LightboxLoadError extends StatelessWidget {
  const _LightboxLoadError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final l10n = context.l10n;
    return GestureDetector(
      onTap: () {},
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: colors.cardRaised,
          borderRadius: MvRadius.brLg,
          border: Border.all(color: colors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_outlined,
              color: colors.textMuted,
              size: 32,
            ),
            const SizedBox(height: 12),
            Text(
              l10n.chatAttachmentLoadFailed,
              style: TextStyle(fontSize: 13, color: colors.text),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(l10n.chatAttachmentRetry),
            ),
          ],
        ),
      ),
    );
  }
}
