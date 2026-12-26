// カスタムテーマの編集画面（テーマ名・ダーク/ライトのパレット・ライブプレビュー）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../theme.dart' show MvRadius;
import 'app_color_token.dart';
import 'app_palette.dart';
import 'app_theme.dart';
import 'theme_color_picker_dialog.dart';
import 'theme_contrast_summary.dart';
import 'theme_editor_notifier.dart';
import 'theme_file.dart';
import 'theme_preview_card.dart';

/// カスタムテーマを作成・編集するページ。
class ThemeEditorPage extends ConsumerStatefulWidget {
  const ThemeEditorPage({super.key, this.initial});

  /// 編集対象。null なら新規作成。
  final AppThemeDefinition? initial;

  @override
  ConsumerState<ThemeEditorPage> createState() => _ThemeEditorPageState();
}

const _mainTokens = <AppColorToken>[
  AppColorToken.background,
  AppColorToken.card,
  AppColorToken.text,
  AppColorToken.accent,
  AppColorToken.onAccent,
];

class _ThemeEditorPageState extends ConsumerState<ThemeEditorPage> {
  late final TextEditingController _nameController;
  late final ThemeEditorArgs _args;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _args = ThemeEditorArgs(initial: widget.initial);
    _nameController = TextEditingController(text: widget.initial?.name ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save(ThemeEditorNotifier notifier) async {
    if (_saving) return;
    setState(() => _saving = true);
    final def = await notifier.save();
    if (!mounted) return;
    if (def == null) {
      setState(() => _saving = false);
      if (!notifier.hasNameError) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(context.l10n.settingsThemeErrorSaveFailed)),
        );
      }
      return;
    }
    // 保存中は _saving を立てたままにする。二重タップしても pop は 1 回だけ。
    Navigator.of(context).pop(def);
  }

  Future<void> _export(ThemeEditorNotifier notifier) async {
    final def = notifier.buildDefinition();
    if (def == null) return;
    final l10n = context.l10n;
    final result = await ref
        .read(themeFileServiceProvider)
        .exportTheme(def, dialogTitle: l10n.settingsThemeExportDialogTitle);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    switch (result) {
      case ThemeExportCancelled():
        return;
      case ThemeExportSuccess():
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              l10n.settingsThemeExportSuccess(themeFileName(def.id)),
            ),
          ),
        );
      case ThemeExportFailure(:final errorKind):
        final error = formatThemeFileError(l10n, errorKind);
        messenger?.showSnackBar(
          SnackBar(content: Text(l10n.settingsThemeExportFailed(error))),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final text = context.appText;
    final provider = themeEditorProvider(_args);
    final state = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    final isNew = widget.initial == null;
    final modeLabel = state.editing == Brightness.dark
        ? l10n.settingsThemeModeDark
        : l10n.settingsThemeModeLight;
    final previewName = state.name.trim().isEmpty
        ? l10n.settingsThemeEditorUntitled
        : state.name.trim();
    final currentPalette = state.currentPalette;

    final form = <Widget>[
      TextField(
        key: const Key('themeEditor.name'),
        controller: _nameController,
        maxLength: 40,
        onChanged: notifier.setName,
        decoration: InputDecoration(
          labelText: l10n.settingsThemeEditorNameLabel,
          errorText: state.nameError
              ? l10n.settingsThemeEditorNameInvalid
              : null,
        ),
      ),
      Text(
        l10n.settingsThemeEditorId(widget.initial?.id ?? state.id),
        style: text.handle,
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: _EditorTab(
              key: const Key('themeEditor.tab.dark'),
              label: l10n.settingsThemeModeDark,
              selected: state.editing == Brightness.dark,
              onTap: () => notifier.setEditing(Brightness.dark),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _EditorTab(
              key: const Key('themeEditor.tab.light'),
              label: l10n.settingsThemeModeLight,
              selected: state.editing == Brightness.light,
              onTap: () => notifier.setEditing(Brightness.light),
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      Text(l10n.settingsThemeEditorMainColorsTitle, style: text.section),
      const SizedBox(height: 2),
      Text(l10n.settingsThemeEditorMainColorsHint, style: text.dim),
      const SizedBox(height: 10),
      for (final token in _mainTokens) ...[
        ThemeColorField(
          token: token,
          palette: currentPalette,
          onChanged: (c) => notifier.setToken(token, c),
        ),
        const SizedBox(height: 8),
      ],
      const SizedBox(height: 4),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('themeEditor.detailsToggle'),
          onPressed: notifier.toggleDetails,
          icon: Icon(
            state.showDetails ? Icons.expand_less : Icons.expand_more,
            size: 18,
          ),
          label: Text(
            state.showDetails
                ? l10n.settingsThemeEditorDetailsClose
                : l10n.settingsThemeEditorDetailsOpen,
          ),
        ),
      ),
      if (state.showDetails) ...[
        const SizedBox(height: 4),
        Text(l10n.settingsThemeEditorDetailsTitle, style: text.section),
        for (final group in AppColorTokenGroup.values) ...[
          const SizedBox(height: 12),
          Text(
            group.label(l10n),
            style: text.dim.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          for (final token in AppColorToken.values.where(
            (t) => t.group == group,
          )) ...[
            ThemeColorField(
              keyPrefix: 'themeEditor.detailColor',
              token: token,
              palette: currentPalette,
              onChanged: (c) => notifier.setToken(token, c),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ],
      const SizedBox(height: 12),
      ThemeContrastSummary(palette: currentPalette),
      const SizedBox(height: 12),
      Text(l10n.settingsThemeEditorSaveNote, style: text.dim),
    ];

    final preview = ThemePreviewCard(
      title: l10n.settingsThemeEditorPreviewTitle(previewName, modeLabel),
      palette: currentPalette,
    );

    final body = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 900) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: form,
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(0, 24, 24, 24),
                  child: preview,
                ),
              ),
            ],
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [...form, const SizedBox(height: 24), preview],
          ),
        );
      },
    );

    return Scaffold(
      backgroundColor: colors.base,
      appBar: AppBar(
        title: Text(
          isNew
              ? l10n.settingsThemeEditorTitleNew
              : l10n.settingsThemeEditorTitleEdit,
        ),
        backgroundColor: colors.base,
      ),
      body: SafeArea(top: false, child: body),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('themeEditor.export'),
                  onPressed: _saving
                      ? null
                      : () => unawaited(_export(notifier)),
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: Text(
                    l10n.settingsThemeEditorExport,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('themeEditor.save'),
                  onPressed: _saving ? null : () => unawaited(_save(notifier)),
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: Text(l10n.commonSave),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditorTab extends StatelessWidget {
  const _EditorTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: selected ? colors.accentSurface : colors.input,
      shape: RoundedRectangleBorder(
        borderRadius: MvRadius.brLg,
        side: BorderSide(color: selected ? colors.accent : colors.border),
      ),
      child: InkWell(
        borderRadius: MvRadius.brLg,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? colors.accentText : colors.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
