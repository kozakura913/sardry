// テーマエディタのライブプレビューカード。

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../theme.dart' show MvRadius;
import 'app_palette.dart';
import 'app_theme.dart';

class ThemePreviewCard extends StatelessWidget {
  const ThemePreviewCard({
    super.key,
    required this.title,
    required this.palette,
  });

  final String title;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: context.appText.section),
        const SizedBox(height: 10),
        Theme(
          data: buildAppTheme(palette),
          child: Builder(
            builder: (context) {
              final c = context.appColors;
              final t = context.appText;
              Widget room(String label, {bool selected = false}) => Container(
                margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                decoration: BoxDecoration(
                  color: selected ? c.accentSurface : Colors.transparent,
                  borderRadius: MvRadius.brSm,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.tag,
                      size: 11,
                      color: selected ? c.accentBright : c.textDim,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: selected ? c.accentText : c.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              );
              Widget message(String name, String time, String text) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        name.substring(0, 1).toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: c.onAccent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.user.copyWith(fontSize: 11),
                                ),
                              ),
                              Text(time, style: t.time.copyWith(fontSize: 9)),
                            ],
                          ),
                          Text(text, style: t.message.copyWith(fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
              );
              return Container(
                key: const Key('themeEditor.preview'),
                height: 300,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: c.base,
                  borderRadius: MvRadius.brLg,
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 96,
                      color: c.background,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                            child: Text(
                              l10n.settingsThemeEditorPreviewRoomGeneral,
                              style: t.category,
                            ),
                          ),
                          room(
                            l10n.settingsThemeEditorPreviewRoomRandom,
                            selected: true,
                          ),
                          room(l10n.settingsThemeEditorPreviewRoomNotice),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                            child: Text(
                              l10n.settingsThemeEditorPreviewRoomVoice,
                              style: t.category,
                            ),
                          ),
                          room(l10n.settingsThemeEditorPreviewRoomLounge),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '# ${l10n.settingsThemeEditorPreviewRoomRandom}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.header.copyWith(fontSize: 12),
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: SingleChildScrollView(
                                child: Column(
                                  children: [
                                    message(
                                      l10n.settingsThemeEditorPreviewUser,
                                      '14:02',
                                      l10n.settingsThemeEditorPreviewMessage,
                                    ),
                                    message(
                                      l10n.settingsThemeEditorPreviewUser,
                                      '14:03',
                                      l10n.settingsThemeEditorPreviewMessage2,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: c.input,
                                      borderRadius: MvRadius.brSm,
                                      border: Border.all(color: c.border),
                                    ),
                                    child: Text(
                                      l10n.settingsThemeEditorPreviewInput,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: c.textDim,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                FilledButton(
                                  onPressed: () {},
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    minimumSize: const Size(0, 30),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Text(
                                    l10n.settingsThemeEditorPreviewButton,
                                    style: const TextStyle(fontSize: 10.5),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
