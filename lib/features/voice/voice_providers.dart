// UI から音声機能を使うための Riverpod プロバイダー。
//
// UI はこのファイルと voice_models.dart だけに依存する。
// 中身は VoiceController（voice_controller.dart）への薄いアダプター。

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../core/client_manager.dart';
import '../../platform/android_bluetooth_permission.dart';
import '../settings/general_settings.dart';
import 'audio_settings.dart';
import 'broadcast_settings.dart';
import 'ptt_service.dart';
import 'voice_controller.dart';
import 'voice_models.dart';
import 'voice_sound_effect_player.dart';

/// アプリ全体で 1 つの VoiceController。
final voiceControllerProvider = Provider<VoiceController>((ref) {
  final client = ref.watch(clientProvider);
  final controller = VoiceController(
    client,
    autoWatchVideoStreams:
        ref.read(generalSettingsProvider).value?.autoWatchVideoStreams ?? false,
    l10n: () => ref.read(appLocalizationsProvider),
    soundEffects: SoLoudVoiceSoundEffectPlayer(),
  );
  // 保存済みの配信音声設定（音量・ローカルミュート）およびユーザー別ノイズ除去設定を復元する。
  // 復元が参加より後に完了しても、購読済みトラックには再適用される。
  unawaited(controller.restoreStreamAudioPreferences());
  unawaited(controller.restoreParticipantNoiseSuppressionPreferences());
  // dispose は効果音プレイヤー（flutter_soloud）の解放も行う。
  ref.onDispose(() => unawaited(controller.dispose()));
  return controller;
});

/// Android の BLUETOOTH_CONNECT 権限を要求する関数（テストでは override する）。
final voiceBluetoothPermissionRequestProvider =
    Provider<Future<bool> Function()>(
      (_) => androidBluetoothPermission.request,
    );

/// 音声設定画面で Android 向けの処理（権限直列化・バッテリー最適化 UI）を行うか。
///
/// ウィジェット内で `Platform.isAndroid` を直接見るとテストできないため、
/// このプロバイダー経由で判定する（テストでは override する）。
final voiceSettingsAndroidProvider = Provider<bool>(
  (_) => !kIsWeb && Platform.isAndroid,
);

/// カメラ配信 UI（設定・通話ボタン）を表示するプラットフォームか。
///
/// ウィジェット内で `Platform.isAndroid` / `Platform.isIOS` を直接見ると
/// テストできないため、このプロバイダー経由で判定する（テストでは override する）。
final voiceCameraUiSupportedProvider = Provider<bool>(
  (_) => !kIsWeb && (Platform.isAndroid || Platform.isIOS),
);

/// 画面共有 UI（設定・通話ボタン）を表示するプラットフォームか。
///
/// 画面共有はデスクトップ専用（Linux / Windows）で、`voiceCameraUiSupportedProvider`
/// とは対象が重ならない。ウィジェット内で `Platform` を直接見ないよう、
/// このプロバイダー経由で判定する（テストでは override する）。
final voiceScreenShareUiSupportedProvider = Provider<bool>(
  (_) => !kIsWeb && (Platform.isLinux || Platform.isWindows),
);

/// 画面共有のソース選択を OS のネイティブポータルに委ねる環境（Linux Wayland）か。
///
/// true の環境では、Flutter 側に「画面」「ウィンドウ」のソース一覧ピッカーを出さず、
/// 開始前設定だけを確認してから OS の選択ダイアログを開く（テストでは override する）。
final voiceScreenShareNativePickerProvider = Provider<bool>(
  (_) => isLinuxWaylandSession(),
);

/// 自分の通話の状態。
final voiceCallStateProvider = StreamProvider<VoiceCallState>((ref) async* {
  final c = ref.watch(voiceControllerProvider);
  yield c.state;
  yield* c.stateStream;
});

/// あるルームの通話参加者（自分が参加していなくても分かる）。
/// 自分が参加中のルームは LiveKit の情報（発話中・ミュート）で補完される。
/// 誰も見なくなったら購読を解除する。
final roomVoiceParticipantsProvider = StreamProvider.autoDispose
    .family<List<VoiceParticipant>, String>((ref, roomId) async* {
      final c = ref.watch(voiceControllerProvider);
      final client = ref.watch(clientProvider);
      List<VoiceParticipant> current() {
        final room = client.getRoomById(RoomId(roomId));
        if (room == null) return const [];
        final state = c.state;
        if (state.roomId == roomId && state.isActive) return state.participants;
        return c.roomParticipants(room);
      }

      yield current();
      final merged = StreamController<void>();
      final subs = [
        c.roomParticipantsChanged.listen((_) => merged.add(null)),
        c.stateStream.listen((_) => merged.add(null)),
      ];
      ref.onDispose(() {
        for (final s in subs) {
          unawaited(s.cancel());
        }
        unawaited(merged.close());
      });
      await for (final _ in merged.stream) {
        yield current();
      }
    });

/// 音声設定（保存済みの値を読み込み、変更すると保存して VoiceController に反映する）。
class AudioSettingsNotifier extends AsyncNotifier<AudioSettings> {
  final _store = AudioSettingsStore();

  @override
  Future<AudioSettings> build() async {
    final s = await _store.load();
    await ref.read(voiceControllerProvider).updateSettings(s);
    return s;
  }

  Future<void> change(
    AudioSettings Function(AudioSettings) change, {
    bool persist = true,
  }) async {
    final next = change(state.value ?? const AudioSettings());
    state = AsyncData(next);
    if (persist) {
      await _store.save(next);
    }
    await ref.read(voiceControllerProvider).updateSettings(next);
  }
}

final audioSettingsProvider =
    AsyncNotifierProvider<AudioSettingsNotifier, AudioSettings>(
      AudioSettingsNotifier.new,
    );

/// 配信設定（カメラ・将来の画面共有。保存済みの値を読み込み、変更すると保存して
/// VoiceController に反映する）。
class BroadcastSettingsNotifier extends AsyncNotifier<BroadcastSettings> {
  final _store = BroadcastSettingsStore();

  @override
  Future<BroadcastSettings> build() async {
    final s = await _store.load();
    await ref.read(voiceControllerProvider).updateBroadcastSettings(s);
    return s;
  }

  Future<void> change(
    BroadcastSettings Function(BroadcastSettings) change, {
    bool persist = true,
  }) async {
    final next = change(state.value ?? const BroadcastSettings());
    state = AsyncData(next);
    if (persist) {
      await _store.save(next);
    }
    await ref.read(voiceControllerProvider).updateBroadcastSettings(next);
  }
}

final broadcastSettingsProvider =
    AsyncNotifierProvider<BroadcastSettingsNotifier, BroadcastSettings>(
      BroadcastSettingsNotifier.new,
    );

/// PTT のキー割り当て。音声設定が変わるたびに登録し直す。
/// アプリのルートで watch しておく（voiceRuntimeProvider）。
final pttServiceProvider = Provider<PttService>((ref) {
  final service = PttService(ref.watch(voiceControllerProvider));
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

/// 音声・配信まわりの常駐処理（設定の読み込み・VoiceController への反映と PTT の登録）。
final voiceRuntimeProvider = Provider<void>((ref) {
  final voice = ref.watch(voiceControllerProvider);
  final service = ref.watch(pttServiceProvider);
  final general = ref.watch(generalSettingsProvider).value;
  if (general != null &&
      voice.autoWatchVideoStreams != general.autoWatchVideoStreams) {
    voice.setAutoWatchVideoStreams(general.autoWatchVideoStreams);
  }
  final broadcast = ref.watch(broadcastSettingsProvider).value;
  if (broadcast != null && voice.broadcastSettings != broadcast) {
    unawaited(voice.updateBroadcastSettings(broadcast));
  }
  final settings = ref.watch(audioSettingsProvider).value;
  if (settings == null) return;
  if (voice.settings != settings) {
    unawaited(voice.updateSettings(settings));
  }
  unawaited(
    service.configure(
      keyName: settings.pttKey,
      enabled: settings.inputMode == VoiceInputMode.pushToTalk,
    ),
  );
});
