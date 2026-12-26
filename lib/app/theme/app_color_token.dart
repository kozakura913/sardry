// テーマの色トークン定義（JSON キー・グループ・表示名・コントラスト基準）。

import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';

/// 色トークンのグループ（詳細設定の見出し）。
enum AppColorTokenGroup {
  surfaces,
  text,
  accent,
  status,
  effect;

  String label(AppLocalizations l10n) => switch (this) {
    AppColorTokenGroup.surfaces => l10n.settingsThemeTokenGroupSurfaces,
    AppColorTokenGroup.text => l10n.settingsThemeTokenGroupText,
    AppColorTokenGroup.accent => l10n.settingsThemeTokenGroupAccent,
    AppColorTokenGroup.status => l10n.settingsThemeTokenGroupStatus,
    AppColorTokenGroup.effect => l10n.settingsThemeTokenGroupEffect,
  };
}

/// トークンのコントラスト確認基準。
@immutable
class AppContrastRequirement {
  const AppContrastRequirement({
    required this.backgrounds,
    required this.minRatio,
  });

  /// 比較対象の背景トークン。
  final List<AppColorToken> backgrounds;

  /// 満たすべき最小コントラスト比。
  final double minRatio;
}

/// パレットを構成する 28 色のトークン。
///
/// 宣言順が JSON のキー順になる。
enum AppColorToken {
  background('background', AppColorTokenGroup.surfaces),
  base('base', AppColorTokenGroup.surfaces),
  card('card', AppColorTokenGroup.surfaces),
  cardRaised('cardRaised', AppColorTokenGroup.surfaces),
  input('input', AppColorTokenGroup.surfaces),
  hover('hover', AppColorTokenGroup.surfaces),
  border('border', AppColorTokenGroup.surfaces),
  borderStrong('borderStrong', AppColorTokenGroup.surfaces),
  textStrong('textStrong', AppColorTokenGroup.text),
  text('text', AppColorTokenGroup.text),
  textSoft('textSoft', AppColorTokenGroup.text),
  textMuted('textMuted', AppColorTokenGroup.text),
  textDim('textDim', AppColorTokenGroup.text),
  accent('accent', AppColorTokenGroup.accent),
  accentBright('accentBright', AppColorTokenGroup.accent),
  accentGradientEnd('accentGradientEnd', AppColorTokenGroup.accent),
  accentText('accentText', AppColorTokenGroup.accent),
  accentCode('accentCode', AppColorTokenGroup.accent),
  accentSurface('accentSurface', AppColorTokenGroup.accent),
  accentSurfaceDeep('accentSurfaceDeep', AppColorTokenGroup.accent),
  onAccent('onAccent', AppColorTokenGroup.accent),
  danger('danger', AppColorTokenGroup.status),
  dangerSurface('dangerSurface', AppColorTokenGroup.status),
  warning('warning', AppColorTokenGroup.status),
  info('info', AppColorTokenGroup.status),
  online('online', AppColorTokenGroup.status),
  idle('idle', AppColorTokenGroup.status),
  shadow('shadow', AppColorTokenGroup.effect);

  const AppColorToken(this.jsonKey, this.group);

  final String jsonKey;
  final AppColorTokenGroup group;

  String label(AppLocalizations l10n) => switch (this) {
    AppColorToken.background => l10n.settingsThemeTokenBackground,
    AppColorToken.base => l10n.settingsThemeTokenBase,
    AppColorToken.card => l10n.settingsThemeTokenCard,
    AppColorToken.cardRaised => l10n.settingsThemeTokenCardRaised,
    AppColorToken.input => l10n.settingsThemeTokenInput,
    AppColorToken.hover => l10n.settingsThemeTokenHover,
    AppColorToken.border => l10n.settingsThemeTokenBorder,
    AppColorToken.borderStrong => l10n.settingsThemeTokenBorderStrong,
    AppColorToken.textStrong => l10n.settingsThemeTokenTextStrong,
    AppColorToken.text => l10n.settingsThemeTokenText,
    AppColorToken.textSoft => l10n.settingsThemeTokenTextSoft,
    AppColorToken.textMuted => l10n.settingsThemeTokenTextMuted,
    AppColorToken.textDim => l10n.settingsThemeTokenTextDim,
    AppColorToken.accent => l10n.settingsThemeTokenAccent,
    AppColorToken.accentBright => l10n.settingsThemeTokenAccentBright,
    AppColorToken.accentGradientEnd => l10n.settingsThemeTokenAccentGradientEnd,
    AppColorToken.accentText => l10n.settingsThemeTokenAccentText,
    AppColorToken.accentCode => l10n.settingsThemeTokenAccentCode,
    AppColorToken.accentSurface => l10n.settingsThemeTokenAccentSurface,
    AppColorToken.accentSurfaceDeep => l10n.settingsThemeTokenAccentSurfaceDeep,
    AppColorToken.onAccent => l10n.settingsThemeTokenOnAccent,
    AppColorToken.danger => l10n.settingsThemeTokenDanger,
    AppColorToken.dangerSurface => l10n.settingsThemeTokenDangerSurface,
    AppColorToken.warning => l10n.settingsThemeTokenWarning,
    AppColorToken.info => l10n.settingsThemeTokenInfo,
    AppColorToken.online => l10n.settingsThemeTokenOnline,
    AppColorToken.idle => l10n.settingsThemeTokenIdle,
    AppColorToken.shadow => l10n.settingsThemeTokenShadow,
  };

  /// 編集時にコントラストを確認すべき背景と基準値。null は確認対象外。
  AppContrastRequirement? get contrastRequirement => switch (this) {
    AppColorToken.textStrong ||
    AppColorToken.text ||
    AppColorToken.textSoft ||
    AppColorToken.textMuted ||
    AppColorToken.textDim => const AppContrastRequirement(
      backgrounds: [AppColorToken.card, AppColorToken.background],
      minRatio: 4.5,
    ),
    AppColorToken.accentText => const AppContrastRequirement(
      backgrounds: [AppColorToken.card, AppColorToken.accentSurface],
      minRatio: 4.5,
    ),
    AppColorToken.onAccent => const AppContrastRequirement(
      backgrounds: [AppColorToken.accentBright],
      minRatio: 4.5,
    ),
    AppColorToken.accent ||
    AppColorToken.accentBright => const AppContrastRequirement(
      backgrounds: [AppColorToken.background, AppColorToken.card],
      minRatio: 3.0,
    ),
    AppColorToken.accentCode => const AppContrastRequirement(
      backgrounds: [AppColorToken.card],
      minRatio: 4.5,
    ),
    AppColorToken.danger ||
    AppColorToken.warning ||
    AppColorToken.info ||
    AppColorToken.online ||
    AppColorToken.idle => const AppContrastRequirement(
      backgrounds: [AppColorToken.card],
      minRatio: 3.0,
    ),
    _ => null,
  };

  /// JSON キーからトークンを引く（未知のキーは null）。
  static AppColorToken? fromJsonKey(String key) {
    for (final token in values) {
      if (token.jsonKey == key) return token;
    }
    return null;
  }
}

/// パレット JSON のキー一覧（[AppColorToken] の宣言順）。
final List<String> appPaletteTokenKeys = List.unmodifiable([
  for (final token in AppColorToken.values) token.jsonKey,
]);
