// 画面共有ピッカーのサムネイル付きキャプチャ元カード。

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../voice_models.dart';

/// サムネイル付きのキャプチャ元カード。
class SourceCard extends StatelessWidget {
  const SourceCard({
    super.key,
    required this.testKey,
    required this.source,
    required this.selected,
    required this.onTap,
  });

  /// テストから掴むためのキー（ソース ID 由来）。
  final Key testKey;

  final VoiceScreenShareSource source;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final thumbnail = source.thumbnail;
    return Semantics(
      key: testKey,
      button: true,
      selected: selected,
      label: source.name,
      // カード内の Text と二重に読み上げない（ラベルはこのノードだけ）。
      excludeSemantics: true,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: MvRadius.brLg,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: selected ? colors.accentSurface : colors.cardRaised,
                borderRadius: MvRadius.brLg,
                border: Border.all(
                  color: selected ? colors.accentBright : colors.border,
                  width: selected ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: thumbnail == null || thumbnail.isEmpty
                        ? _placeholder(colors)
                        : Image.memory(
                            thumbnail,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => _placeholder(colors),
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 5, 8, 7),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(
                            source.isWindow
                                ? Icons.web_asset_outlined
                                : Icons.monitor_outlined,
                            size: 12,
                            color: selected
                                ? colors.accentText
                                : colors.textDim,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            source.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? colors.textStrong
                                  : colors.textSoft,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _placeholder(AppPalette colors) {
    return Container(
      color: colors.input,
      alignment: Alignment.center,
      child: Icon(
        source.isWindow ? Icons.web_asset_outlined : Icons.monitor_outlined,
        size: 30,
        color: colors.textDim,
      ),
    );
  }
}
