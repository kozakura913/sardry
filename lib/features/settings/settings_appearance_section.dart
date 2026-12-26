// 設定画面の外観節（外観モード・カラーテーマ・カスタムテーマ）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../l10n/generated/app_localizations.dart';
import 'settings_theme_cards.dart';
import 'settings_widgets.dart';

String _modeTitle(AppLocalizations l10n, AppThemeMode mode) => switch (mode) {
  AppThemeMode.system => l10n.settingsThemeModeSystem,
  AppThemeMode.light => l10n.settingsThemeModeLight,
  AppThemeMode.dark => l10n.settingsThemeModeDark,
};

String _builtinThemeName(AppLocalizations l10n, String id) => switch (id) {
  AppBuiltinThemes.greenId => l10n.settingsThemeBuiltinGreen,
  AppBuiltinThemes.pinkId => l10n.settingsThemeBuiltinPink,
  AppBuiltinThemes.blueId => l10n.settingsThemeBuiltinBlue,
  AppBuiltinThemes.orangeId => l10n.settingsThemeBuiltinOrange,
  AppBuiltinThemes.purpleId => l10n.settingsThemeBuiltinPurple,
  AppBuiltinThemes.grayId => l10n.settingsThemeBuiltinGray,
  _ => id,
};

class SettingsAppearanceSection extends ConsumerWidget {
  const SettingsAppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final text = context.appText;
    final settings =
        ref.watch(themeSettingsProvider).value ?? const ThemeSettings();
    final notifier = ref.read(themeSettingsProvider.notifier);
    final resolvedBrightness = switch (settings.mode) {
      AppThemeMode.system => MediaQuery.platformBrightnessOf(context),
      AppThemeMode.light => Brightness.light,
      AppThemeMode.dark => Brightness.dark,
    };
    final selectedThemeId = resolveThemeDefinition(settings).id;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(l10n.settingsThemeModeTitle, style: text.section),
        const SizedBox(height: 10),
        for (final mode in AppThemeMode.values)
          SettingsChoiceCard(
            selected: settings.mode == mode,
            title: _modeTitle(l10n, mode),
            tapKey: Key('settings.themeMode.${mode.name}'),
            onTap: () => unawaited(_runUpdate(context, notifier.setMode(mode))),
          ),
        const SizedBox(height: 20),
        Text(l10n.settingsThemeColorTitle, style: text.section),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final columns = width >= 560 ? 3 : (width >= 320 ? 2 : 1);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: AppBuiltinThemes.all.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                mainAxisExtent: 104,
              ),
              itemBuilder: (context, index) {
                final def = AppBuiltinThemes.all[index];
                return SettingsThemeCard(
                  name: _builtinThemeName(l10n, def.id),
                  palette: resolvedBrightness == Brightness.dark
                      ? def.dark
                      : def.light,
                  selected: selectedThemeId == def.id,
                  tapKey: Key('settings.themeColor.${def.id}'),
                  onTap: () => unawaited(
                    _runUpdate(context, notifier.selectColorTheme(def.id)),
                  ),
                  exportKey: Key('settings.themeExport.${def.id}'),
                  onExport: () => unawaited(_export(context, ref, def)),
                );
              },
            );
          },
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Text(l10n.settingsThemeCustomTitle, style: text.section),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('settings.themeCustom.import'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => unawaited(_import(context, ref)),
                  icon: const Icon(Icons.file_upload_outlined, size: 16),
                  label: Text(l10n.settingsThemeImport),
                ),
                FilledButton.icon(
                  key: const Key('settings.themeCustom.create'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => unawaited(_openEditor(context)),
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(l10n.settingsThemeCreate),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (settings.customThemes.isEmpty)
          Text(l10n.settingsThemeCustomEmpty, style: text.dim)
        else
          for (final def in settings.customThemes) ...[
            SettingsCustomThemeRow(
              definition: def,
              palette: resolvedBrightness == Brightness.dark
                  ? def.dark
                  : def.light,
              selected: selectedThemeId == def.id,
              onSelect: () => unawaited(
                _runUpdate(context, notifier.selectColorTheme(def.id)),
              ),
              onEdit: () => unawaited(_openEditor(context, initial: def)),
              onExport: () => unawaited(_export(context, ref, def)),
              onDuplicate: () => unawaited(_duplicate(context, ref, def)),
              onDelete: () => unawaited(_delete(context, ref, def)),
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 4),
        Text(
          l10n.settingsThemeCustomNote,
          style: text.dim.copyWith(color: colors.textMuted),
        ),
      ],
    );
  }

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _runUpdate(BuildContext context, Future<bool> update) async {
    final ok = await update;
    if (!ok && context.mounted) {
      _showSnack(context, context.l10n.settingsThemeErrorSaveFailed);
    }
  }

  Future<void> _openEditor(
    BuildContext context, {
    AppThemeDefinition? initial,
  }) async {
    await Navigator.of(context).push<AppThemeDefinition>(
      MaterialPageRoute<AppThemeDefinition>(
        builder: (_) => ThemeEditorPage(initial: initial),
      ),
    );
  }

  Future<void> _duplicate(
    BuildContext context,
    WidgetRef ref,
    AppThemeDefinition def,
  ) async {
    final l10n = context.l10n;
    final settings =
        ref.read(themeSettingsProvider).value ?? const ThemeSettings();
    final rawName = l10n.settingsThemeCopyName(def.name);
    String name;
    if (rawName.characters.length <= 40) {
      name = rawName;
    } else {
      final suffix = l10n.settingsThemeCopyName('');
      final maxBase = 40 - suffix.characters.length;
      final base = maxBase > 0
          ? def.name.characters.take(maxBase).toString()
          : '';
      name = '$base$suffix';
    }
    final id = generateCustomThemeId(
      name: name,
      existingIds: existingThemeIds(settings),
    );
    final copy = def.copyWith(id: id, name: name);
    final notifier = ref.read(themeSettingsProvider.notifier);
    final ok = await notifier.upsertAndSelectCustomTheme(copy);
    if (!ok && context.mounted) {
      _showSnack(context, context.l10n.settingsThemeErrorSaveFailed);
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    AppThemeDefinition def,
  ) async {
    final l10n = context.l10n;
    final colors = context.appColors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.settingsThemeDeleteConfirmTitle),
        content: Text(l10n.settingsThemeDeleteConfirmBody(def.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const Key('settings.themeCustom.deleteConfirm'),
            style: FilledButton.styleFrom(
              backgroundColor: colors.danger,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.settingsThemeDelete),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (!context.mounted) return;
    final deleted = await ref
        .read(themeSettingsProvider.notifier)
        .deleteCustomTheme(def.id);
    if (!deleted && context.mounted) {
      _showSnack(context, context.l10n.settingsThemeErrorSaveFailed);
    }
  }

  Future<void> _export(
    BuildContext context,
    WidgetRef ref,
    AppThemeDefinition def,
  ) async {
    final l10n = context.l10n;
    final result = await ref
        .read(themeFileServiceProvider)
        .exportTheme(def, dialogTitle: l10n.settingsThemeExportDialogTitle);
    if (!context.mounted) return;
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

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final result = await ref
        .read(themeFileServiceProvider)
        .importTheme(dialogTitle: l10n.settingsThemeImportDialogTitle);
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    switch (result) {
      case ThemeImportCancelled():
        return;
      case ThemeImportFailure(:final errorKind):
        final error = formatThemeFileError(l10n, errorKind);
        messenger?.showSnackBar(
          SnackBar(content: Text(l10n.settingsThemeImportFailed(error))),
        );
      case ThemeImportSuccess(:final definition):
        final notifier = ref.read(themeSettingsProvider.notifier);
        final imported = await notifier.importCustomTheme(definition);
        if (!context.mounted) return;
        if (imported == null) {
          messenger?.showSnackBar(
            SnackBar(
              content: Text(
                l10n.settingsThemeImportFailed(
                  l10n.settingsThemeErrorSaveFailed,
                ),
              ),
            ),
          );
          return;
        }
        messenger?.showSnackBar(
          SnackBar(
            content: Text(l10n.settingsThemeImportSuccess(imported.name)),
          ),
        );
    }
  }
}
