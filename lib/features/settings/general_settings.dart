// 一般設定（画像の自動読み込み条件など。shared_preferences に保存）。

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/logging.dart';
import '../../l10n/generated/app_localizations.dart';

part 'general_settings.freezed.dart';

/// チャット内の添付画像を自動で読み込む条件。
enum ImageAutoLoadMode {
  /// 常に自動で読み込む。
  always,

  /// Wi-Fi / 有線接続時のみ自動で読み込む（モバイル回線では自動で読み込まない）。
  wifiOnly,

  /// 自動で読み込まない（常に手動で「表示する」を押して読み込む）。
  never;

  String label(AppLocalizations l10n) => switch (this) {
    ImageAutoLoadMode.always => l10n.imageAutoLoadAlwaysLabel,
    ImageAutoLoadMode.wifiOnly => l10n.imageAutoLoadWifiOnlyLabel,
    ImageAutoLoadMode.never => l10n.imageAutoLoadNeverLabel,
  };

  String description(AppLocalizations l10n) => switch (this) {
    ImageAutoLoadMode.always => l10n.imageAutoLoadAlwaysDescription,
    ImageAutoLoadMode.wifiOnly => l10n.imageAutoLoadWifiOnlyDescription,
    ImageAutoLoadMode.never => l10n.imageAutoLoadNeverDescription,
  };

  static ImageAutoLoadMode fromName(Object? raw) {
    if (raw is String) {
      for (final m in values) {
        if (m.name == raw) return m;
      }
    }
    return ImageAutoLoadMode.always;
  }
}

/// 現在の設定と回線種別から、画像を自動で読み込んでよいかを判定する。
///
/// [mode] が [ImageAutoLoadMode.wifiOnly] で [isMobileNetwork] が未確定（`null`）の間は
/// モバイル回線で誤って自動ダウンロードしないよう `false` を返す。
bool shouldAutoLoadImage({
  required ImageAutoLoadMode mode,
  required bool? isMobileNetwork,
}) => switch (mode) {
  ImageAutoLoadMode.always => true,
  ImageAutoLoadMode.wifiOnly => isMobileNetwork == false,
  ImageAutoLoadMode.never => false,
};

@freezed
class GeneralSettings with _$GeneralSettings {
  const GeneralSettings({
    this.imageAutoLoadMode = ImageAutoLoadMode.always,
    this.autoWatchVideoStreams = false,
    this.autoResizeUploadImages = true,
    this.convertUploadImagesToWebp = false,
  });

  factory GeneralSettings.fromJson(Map<String, Object?> j) => GeneralSettings(
    imageAutoLoadMode: ImageAutoLoadMode.fromName(j['imageAutoLoadMode']),
    autoWatchVideoStreams: j['autoWatchVideoStreams'] is bool
        ? j['autoWatchVideoStreams']! as bool
        : false,
    autoResizeUploadImages: j['autoResizeUploadImages'] is bool
        ? j['autoResizeUploadImages']! as bool
        : true,
    convertUploadImagesToWebp: j['convertUploadImagesToWebp'] is bool
        ? j['convertUploadImagesToWebp']! as bool
        : false,
  );

  final ImageAutoLoadMode imageAutoLoadMode;
  final bool autoWatchVideoStreams;
  final bool autoResizeUploadImages;
  final bool convertUploadImagesToWebp;

  Map<String, Object?> toJson() => {
    'imageAutoLoadMode': imageAutoLoadMode.name,
    'autoWatchVideoStreams': autoWatchVideoStreams,
    'autoResizeUploadImages': autoResizeUploadImages,
    'convertUploadImagesToWebp': convertUploadImagesToWebp,
  };
}

const _prefsKey = 'general_settings.v1';

class GeneralSettingsNotifier extends AsyncNotifier<GeneralSettings> {
  @override
  Future<GeneralSettings> build() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return const GeneralSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const GeneralSettings();
      return GeneralSettings.fromJson(decoded.cast<String, Object?>());
    } on FormatException {
      return const GeneralSettings();
    }
  }

  Future<void> change(GeneralSettings Function(GeneralSettings) f) async {
    final current = state.hasValue
        ? state.requireValue
        : await future.catchError((Object _) => const GeneralSettings());
    if (!ref.mounted) return;
    final next = f(current);
    state = AsyncData(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(next.toJson()));
    } catch (e, s) {
      log('settings').warning('一般設定の保存に失敗しました', e, s);
    }
  }
}

final generalSettingsProvider =
    AsyncNotifierProvider<GeneralSettingsNotifier, GeneralSettings>(
      GeneralSettingsNotifier.new,
    );
