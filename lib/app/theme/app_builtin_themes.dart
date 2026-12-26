// 組み込みカラーテーマ 6 種（ダーク / ライト）。

import 'package:material_ui/material_ui.dart';

import 'app_builtin_palette_builders.dart';
import 'app_palette.dart';

/// 組み込みテーマの定義と検索。
abstract final class AppBuiltinThemes {
  static const greenId = 'builtin.green';
  static const pinkId = 'builtin.pink';
  static const blueId = 'builtin.blue';
  static const orangeId = 'builtin.orange';
  static const purpleId = 'builtin.purple';
  static const grayId = 'builtin.gray';

  static final _greenDark = buildBuiltinDarkPalette(
    background: const Color(0xFF111215),
    base: const Color(0xFF15161A),
    card: const Color(0xFF1D1F24),
    cardRaised: const Color(0xFF22252C),
    input: const Color(0xFF24272F),
    hover: const Color(0xFF262931),
    border: const Color(0xFF2A2D35),
    borderStrong: const Color(0xFF343844),
    textStrong: const Color(0xFFF3F4F6),
    text: const Color(0xFFE5E7EB),
    textSoft: const Color(0xFFC4C9D4),
    textMuted: const Color(0xFF9CA3AF),
    textDim: const Color(0xFF8D93A1),
    accent: const Color(0xFF86B300),
    accentBright: const Color(0xFFA3D900),
    accentGradientEnd: const Color(0xFFB0E010),
    accentText: const Color(0xFFC5F028),
    accentCode: const Color(0xFFBEE830),
    accentSurface: const Color(0xFF263014),
    accentSurfaceDeep: const Color(0xFF14180A),
    onAccent: const Color(0xFF14180A),
    danger: const Color(0xFFF54E6A),
    dangerSurface: const Color(0xFF3B1D26),
    warning: const Color(0xFFF59E0B),
    info: const Color(0xFF38BDF8),
    online: const Color(0xFF4ADE80),
    idle: const Color(0xFFF59E0B),
  );

  static final _greenLight = buildBuiltinLightPalette(
    background: const Color(0xFFEEF1E9),
    base: const Color(0xFFF6F8F1),
    cardRaised: const Color(0xFFF1F4EA),
    input: const Color(0xFFE8EDDD),
    hover: const Color(0xFFE3E8D7),
    border: const Color(0xFFDBE1CE),
    borderStrong: const Color(0xFFC2CBAD),
    textStrong: const Color(0xFF161B0F),
    text: const Color(0xFF282E20),
    textSoft: const Color(0xFF3F4635),
    textMuted: const Color(0xFF5F6852),
    textDim: const Color(0xFF626A56),
    accent: const Color(0xFF5E8A00),
    accentBright: const Color(0xFF6A9600),
    accentGradientEnd: const Color(0xFF96C41A),
    accentText: const Color(0xFF3F6B00),
    accentCode: const Color(0xFF4E7A00),
    accentSurface: const Color(0xFFE2EDC6),
    accentSurfaceDeep: const Color(0xFFD3E0B2),
    onAccent: const Color(0xFF000000),
    dangerSurface: const Color(0xFFF7DDE1),
  );

  static final _pinkDark = buildBuiltinDarkPalette(
    background: const Color(0xFF151114),
    base: const Color(0xFF1A1519),
    card: const Color(0xFF231C21),
    cardRaised: const Color(0xFF2A2228),
    input: const Color(0xFF2E252C),
    hover: const Color(0xFF322930),
    border: const Color(0xFF352C33),
    borderStrong: const Color(0xFF473B45),
    textStrong: const Color(0xFFF6F1F4),
    text: const Color(0xFFEAE3E7),
    textSoft: const Color(0xFFCFC5CB),
    textMuted: const Color(0xFFA79BA3),
    textDim: const Color(0xFF9A8F96),
    accent: const Color(0xFFC95B84),
    accentBright: const Color(0xFFE0789D),
    accentGradientEnd: const Color(0xFFEC90B0),
    accentText: const Color(0xFFF2A3BE),
    accentCode: const Color(0xFFF5B8CC),
    accentSurface: const Color(0xFF351D27),
    accentSurfaceDeep: const Color(0xFF1C0F15),
    onAccent: const Color(0xFF1C0C12),
    danger: const Color(0xFFF54C68),
    dangerSurface: const Color(0xFF3D1E27),
    warning: const Color(0xFFF0A23A),
    info: const Color(0xFF5BA8E8),
    online: const Color(0xFF4ADE80),
    idle: const Color(0xFFF0A23A),
  );

  static final _pinkLight = buildBuiltinLightPalette(
    background: const Color(0xFFF4EEF1),
    base: const Color(0xFFFAF6F8),
    cardRaised: const Color(0xFFF7F0F3),
    input: const Color(0xFFF0E6EB),
    hover: const Color(0xFFEDE0E7),
    border: const Color(0xFFE6D7DE),
    borderStrong: const Color(0xFFD0BAC5),
    textStrong: const Color(0xFF1D1218),
    text: const Color(0xFF302229),
    textSoft: const Color(0xFF493842),
    textMuted: const Color(0xFF6B5861),
    textDim: const Color(0xFF6E5A64),
    accent: const Color(0xFFB83E6E),
    accentBright: const Color(0xFFC6467A),
    accentGradientEnd: const Color(0xFFCE3C77),
    accentText: const Color(0xFF9C2C5A),
    accentCode: const Color(0xFFA83463),
    accentSurface: const Color(0xFFF6DFE8),
    accentSurfaceDeep: const Color(0xFFEDD0DC),
    onAccent: const Color(0xFFFFFFFF),
    dangerSurface: const Color(0xFFF8DDE1),
  );

  static final _blueDark = buildBuiltinDarkPalette(
    background: const Color(0xFF0F1318),
    base: const Color(0xFF131820),
    card: const Color(0xFF1A212B),
    cardRaised: const Color(0xFF1F2833),
    input: const Color(0xFF222C38),
    hover: const Color(0xFF252F3C),
    border: const Color(0xFF293440),
    borderStrong: const Color(0xFF364555),
    textStrong: const Color(0xFFF1F5FA),
    text: const Color(0xFFE1E8F0),
    textSoft: const Color(0xFFBAC8DB),
    textMuted: const Color(0xFF94A3B5),
    textDim: const Color(0xFF8897A8),
    accent: const Color(0xFF4F8FD9),
    accentBright: const Color(0xFF6AA8F0),
    accentGradientEnd: const Color(0xFF85BBF7),
    accentText: const Color(0xFF9CC6FA),
    accentCode: const Color(0xFFB5D4FC),
    accentSurface: const Color(0xFF18283B),
    accentSurfaceDeep: const Color(0xFF0E1A28),
    onAccent: const Color(0xFF0A141F),
    danger: const Color(0xFFF45B73),
    dangerSurface: const Color(0xFF3A1C24),
    warning: const Color(0xFFF0A23A),
    info: const Color(0xFF56B6F2),
    online: const Color(0xFF4ADE80),
    idle: const Color(0xFFF0A23A),
  );

  static final _blueLight = buildBuiltinLightPalette(
    background: const Color(0xFFECF0F6),
    base: const Color(0xFFF4F7FB),
    cardRaised: const Color(0xFFEEF3F9),
    input: const Color(0xFFE5ECF5),
    hover: const Color(0xFFE0E8F2),
    border: const Color(0xFFD7E0EC),
    borderStrong: const Color(0xFFBAC8DB),
    textStrong: const Color(0xFF0F1620),
    text: const Color(0xFF1E2835),
    textSoft: const Color(0xFF334354),
    textMuted: const Color(0xFF56667A),
    textDim: const Color(0xFF5A697E),
    accent: const Color(0xFF2A66BA),
    accentBright: const Color(0xFF3774CC),
    accentGradientEnd: const Color(0xFF2873D9),
    accentText: const Color(0xFF1B529F),
    accentCode: const Color(0xFF225AAE),
    accentSurface: const Color(0xFFDCE8F8),
    accentSurfaceDeep: const Color(0xFFCBDCF2),
    onAccent: const Color(0xFFFFFFFF),
    dangerSurface: const Color(0xFFF8DDE2),
  );

  static final _orangeDark = buildBuiltinDarkPalette(
    background: const Color(0xFF16120E),
    base: const Color(0xFF1B1611),
    card: const Color(0xFF241E18),
    cardRaised: const Color(0xFF2B241D),
    input: const Color(0xFF2F2720),
    hover: const Color(0xFF332A22),
    border: const Color(0xFF372E26),
    borderStrong: const Color(0xFF4A3E33),
    textStrong: const Color(0xFFF7F2EC),
    text: const Color(0xFFECE5DC),
    textSoft: const Color(0xFFD1BDA5),
    textMuted: const Color(0xFFABA093),
    textDim: const Color(0xFF9B9184),
    accent: const Color(0xFFC97A2E),
    accentBright: const Color(0xFFE59545),
    accentGradientEnd: const Color(0xFFF0AE68),
    accentText: const Color(0xFFF3B877),
    accentCode: const Color(0xFFF7C996),
    accentSurface: const Color(0xFF352517),
    accentSurfaceDeep: const Color(0xFF1E150C),
    onAccent: const Color(0xFF1C1007),
    danger: const Color(0xFFF0546B),
    dangerSurface: const Color(0xFF3B1E23),
    warning: const Color(0xFFF2B23C),
    info: const Color(0xFF5BA8E8),
    online: const Color(0xFF5FD68A),
    idle: const Color(0xFFF2B23C),
  );

  static final _orangeLight = buildBuiltinLightPalette(
    background: const Color(0xFFF5EFE8),
    base: const Color(0xFFFAF6F1),
    cardRaised: const Color(0xFFF8F1E9),
    input: const Color(0xFFF1E6D9),
    hover: const Color(0xFFEDE0D1),
    border: const Color(0xFFE6D8C7),
    borderStrong: const Color(0xFFD1BDA5),
    textStrong: const Color(0xFF1E150C),
    text: const Color(0xFF32261A),
    textSoft: const Color(0xFF4C3B29),
    textMuted: const Color(0xFF6E5C49),
    textDim: const Color(0xFF726152),
    accent: const Color(0xFFB35F10),
    accentBright: const Color(0xFFC76D1B),
    accentGradientEnd: const Color(0xFFDA8334),
    accentText: const Color(0xFF964A05),
    accentCode: const Color(0xFFA2510A),
    accentSurface: const Color(0xFFF7E5D0),
    accentSurfaceDeep: const Color(0xFFEDD3B5),
    onAccent: const Color(0xFF000000),
    dangerSurface: const Color(0xFFF9DEE1),
  );

  static final _purpleDark = buildBuiltinDarkPalette(
    background: const Color(0xFF121016),
    base: const Color(0xFF16141B),
    card: const Color(0xFF1F1C26),
    cardRaised: const Color(0xFF26222F),
    input: const Color(0xFF2A2534),
    hover: const Color(0xFF2E2938),
    border: const Color(0xFF312C3D),
    borderStrong: const Color(0xFF413A51),
    textStrong: const Color(0xFFF3F1F8),
    text: const Color(0xFFE7E4EE),
    textSoft: const Color(0xFFC6BCDC),
    textMuted: const Color(0xFFA39CAF),
    textDim: const Color(0xFF958FA1),
    accent: const Color(0xFF8B6FD6),
    accentBright: const Color(0xFFA88BEF),
    accentGradientEnd: const Color(0xFFBFA7F7),
    accentText: const Color(0xFFC9B4FA),
    accentCode: const Color(0xFFD3C1FC),
    accentSurface: const Color(0xFF261E3A),
    accentSurfaceDeep: const Color(0xFF16121F),
    onAccent: const Color(0xFF100B1B),
    danger: const Color(0xFFF0526A),
    dangerSurface: const Color(0xFF3B1E25),
    warning: const Color(0xFFF0A23A),
    info: const Color(0xFF5BA8E8),
    online: const Color(0xFF4ADE80),
    idle: const Color(0xFFF0A23A),
  );

  static final _purpleLight = buildBuiltinLightPalette(
    background: const Color(0xFFF0EEF6),
    base: const Color(0xFFF7F5FB),
    cardRaised: const Color(0xFFF2EFF9),
    input: const Color(0xFFEAE6F4),
    hover: const Color(0xFFE5E0F0),
    border: const Color(0xFFDDD6EC),
    borderStrong: const Color(0xFFC6BCDC),
    textStrong: const Color(0xFF16121F),
    text: const Color(0xFF272134),
    textSoft: const Color(0xFF40374F),
    textMuted: const Color(0xFF5F566F),
    textDim: const Color(0xFF665D75),
    accent: const Color(0xFF684DB3),
    accentBright: const Color(0xFF7A5EC7),
    accentGradientEnd: const Color(0xFF7F61D1),
    accentText: const Color(0xFF513897),
    accentCode: const Color(0xFF5A40A2),
    accentSurface: const Color(0xFFE8E1F7),
    accentSurfaceDeep: const Color(0xFFDAD0F0),
    onAccent: const Color(0xFFFFFFFF),
    dangerSurface: const Color(0xFFF8DDE2),
  );

  static final _grayDark = buildBuiltinDarkPalette(
    background: const Color(0xFF101113),
    base: const Color(0xFF141518),
    card: const Color(0xFF1C1D21),
    cardRaised: const Color(0xFF222328),
    input: const Color(0xFF25272C),
    hover: const Color(0xFF282B30),
    border: const Color(0xFF2D2F35),
    borderStrong: const Color(0xFF3A3D45),
    textStrong: const Color(0xFFF3F4F6),
    text: const Color(0xFFE4E6EA),
    textSoft: const Color(0xFFC3C8D0),
    textMuted: const Color(0xFF9DA1AA),
    textDim: const Color(0xFF979AA4),
    accent: const Color(0xFF8E9199),
    accentBright: const Color(0xFFB4B8C2),
    accentGradientEnd: const Color(0xFFC8CCD4),
    accentText: const Color(0xFFD9DCE3),
    accentCode: const Color(0xFFDEE1E7),
    accentSurface: const Color(0xFF30333A),
    accentSurfaceDeep: const Color(0xFF1D1F23),
    onAccent: const Color(0xFF101113),
    danger: const Color(0xFFF54966),
    dangerSurface: const Color(0xFF3B1D24),
    warning: const Color(0xFFF59E0B),
    info: const Color(0xFF38BDF8),
    online: const Color(0xFF4ADE80),
    idle: const Color(0xFFF59E0B),
  );

  static final _grayLight = buildBuiltinLightPalette(
    background: const Color(0xFFEEF0F2),
    base: const Color(0xFFF6F7F8),
    cardRaised: const Color(0xFFF1F2F5),
    input: const Color(0xFFE9EBEF),
    hover: const Color(0xFFE4E7EB),
    border: const Color(0xFFDCE0E5),
    borderStrong: const Color(0xFFC3C8D0),
    textStrong: const Color(0xFF15171B),
    text: const Color(0xFF262A31),
    textSoft: const Color(0xFF3E444E),
    textMuted: const Color(0xFF606671),
    textDim: const Color(0xFF626771),
    accent: const Color(0xFF5C626E),
    accentBright: const Color(0xFF6E7482),
    accentGradientEnd: const Color(0xFF6F7584),
    accentText: const Color(0xFF3F4552),
    accentCode: const Color(0xFF4A505C),
    accentSurface: const Color(0xFFE3E6EB),
    accentSurfaceDeep: const Color(0xFFD2D6DD),
    onAccent: const Color(0xFFFFFFFF),
    dangerSurface: const Color(0xFFF8DDE2),
  );

  static final green = AppThemeDefinition(
    id: greenId,
    name: 'グリーン',
    dark: _greenDark,
    light: _greenLight,
  );

  static final pink = AppThemeDefinition(
    id: pinkId,
    name: 'ピンク',
    dark: _pinkDark,
    light: _pinkLight,
  );

  static final blue = AppThemeDefinition(
    id: blueId,
    name: 'ブルー',
    dark: _blueDark,
    light: _blueLight,
  );

  static final orange = AppThemeDefinition(
    id: orangeId,
    name: 'オレンジ',
    dark: _orangeDark,
    light: _orangeLight,
  );

  static final purple = AppThemeDefinition(
    id: purpleId,
    name: 'パープル',
    dark: _purpleDark,
    light: _purpleLight,
  );

  static final gray = AppThemeDefinition(
    id: grayId,
    name: 'グレー',
    dark: _grayDark,
    light: _grayLight,
  );

  /// 全組み込みテーマ（表示順）。
  static final all = [green, pink, blue, orange, purple, gray];

  static final defaultTheme = green;

  /// 組み込みテーマ ID から定義を返す（該当なしは null）。
  static AppThemeDefinition? byId(String? id) {
    for (final t in all) {
      if (t.id == id) return t;
    }
    return null;
  }
}
