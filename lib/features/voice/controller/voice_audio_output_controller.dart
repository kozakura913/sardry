// 出力デバイスの解決と適用（「default」をシステム既定へ戻す処理を含む）。

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:livekit_client/livekit_client.dart' as lk;

import '../../../core/logging.dart';
import '../audio_backend.dart';

// コンストラクタの引数名を読みやすい公開名に保つため、private フィールドへの
// 代入には initializing formal を使わない。
// ignore_for_file: prefer_initializing_formals

/// Linux の PulseAudio ADM が列挙する「システム既定」の疑似出力デバイスか。
///
/// libwebrtc の PulseAudio ADM は index 0 に `default: <sink description>` を
/// 列挙し、選択するとその時点のシステム既定シンクへルーティングする。
bool isDefaultAudioOutputDevice(lk.MediaDevice device) {
  final id = device.deviceId.trim().toLowerCase();
  final label = device.label.trim().toLowerCase();
  return id == 'default' ||
      id.startsWith('default:') ||
      label == 'default' ||
      label.startsWith('default:');
}

/// 列挙された出力デバイスから、システム既定を表す疑似デバイスを探す。
///
/// Linux の PulseAudio ADM だけが `default: ...` の疑似エントリを列挙する。
/// Windows/macOS の flutter-webrtc には既定デバイスへ戻す API や疑似エントリが
/// 無いため null を返す。先頭デバイスを代わりに選ぶと HDMI 等の物理デバイスを
/// 誤って固定してしまうので、呼び出し側は明示選択を行わない。
lk.MediaDevice? findDefaultAudioOutputDevice(List<lk.MediaDevice> outputs) {
  for (final device in outputs) {
    if (isDefaultAudioOutputDevice(device)) return device;
  }
  return null;
}

/// 出力デバイスの選択（明示デバイスとシステム既定）を解決し、ルームまたは
/// グローバル（Hardware）へ適用する。
///
/// 明示デバイスが見つからない場合や列挙・選択に失敗した場合はログを残して
/// 何もしない（例外は投げない）。
///
/// 既知の制限:
/// - Windows/macOS の flutter-webrtc にはシステム既定へ戻す API が無いため、
///   `default` 選択時はネイティブ ADM の現在の選択を維持する（明示デバイスを
///   一度選んだ後に既定へ戻すことはこのリポジトリだけではできない）。
/// - デスクトップの libwebrtc ADM は playout 初期化後の `SetPlayoutDevice` を
///   拒否する（-1）が、flutter-webrtc は戻り値を無視して成功扱いする。
///   そのため通話中の出力デバイス切替はネイティブに即時反映されない場合がある。
class VoiceAudioOutputController {
  VoiceAudioOutputController({
    required Future<lk.MediaDevice?> Function(String id, {required bool input})
    findDevice,
    Future<List<lk.MediaDevice>> Function()? audioOutputs,
    Future<void> Function(lk.MediaDevice device)? selectGlobal,
    Future<void> Function(lk.Room room, lk.MediaDevice device)? selectRoom,
    Future<void> Function()? resetPlatformDefault,
    bool? isWeb,
    bool? isMobile,
  }) : _findDevice = findDevice,
       _audioOutputs = audioOutputs,
       _selectGlobal = selectGlobal,
       _selectRoom = selectRoom,
       _resetPlatformDefault = resetPlatformDefault,
       _isWeb = isWeb,
       _isMobile = isMobile;

  final Future<lk.MediaDevice?> Function(String id, {required bool input})
  _findDevice;
  final Future<List<lk.MediaDevice>> Function()? _audioOutputs;
  final Future<void> Function(lk.MediaDevice device)? _selectGlobal;
  final Future<void> Function(lk.Room room, lk.MediaDevice device)? _selectRoom;
  final Future<void> Function()? _resetPlatformDefault;
  final bool? _isWeb;
  final bool? _isMobile;

  bool get _web => _isWeb ?? kIsWeb;
  bool get _mobile => _isMobile ?? lk.lkPlatformIsMobile();

  /// [outputDeviceId] に対応する出力デバイスを返す。
  ///
  /// 明示 ID が null のときは、システム既定の疑似デバイスがある環境（Linux /
  /// Web）でのみそれを返す。Windows/macOS やモバイルでは null を返し、
  /// 呼び出し側が [apply] / [applyToRoom] で必要な既定復帰だけを行う。
  Future<lk.MediaDevice?> resolve(String? outputDeviceId) async {
    if (outputDeviceId != null) {
      try {
        final device = await _findDevice(outputDeviceId, input: false);
        if (device == null) {
          log('voice').warning('設定済みの出力デバイスが見つかりません: $outputDeviceId');
        }
        return device;
      } on Object catch (e) {
        log('voice').warning('出力デバイスの取得に失敗しました: $outputDeviceId', e);
        return null;
      }
    }

    if (_web) {
      // Web は setSinkId('') で既定出力へ戻る。
      return const lk.MediaDevice('', 'default', 'audiooutput', null);
    }

    // モバイルは列挙結果に default 名のデバイスが含まれていても使わず、
    // 呼び出し側の _resetDefault()（LiveKit の既定ルーティング復帰）に委ねる。
    if (_mobile) return null;

    try {
      return findDefaultAudioOutputDevice(await _listOutputs());
    } on Object catch (e) {
      log('voice').warning('出力デバイスの列挙に失敗しました', e);
      return null;
    }
  }

  Future<List<lk.MediaDevice>> _listOutputs() async {
    final custom = _audioOutputs;
    if (custom != null) return custom();
    if (!audioBackendAvailable) return const [];
    return lk.Hardware.instance.audioOutputs();
  }

  /// モバイルなど明示的な既定デバイスが無い環境で、LiveKit の既定ルーティング
  /// （スピーカー優先・接続中のヘッドセット優先）へ戻す。
  ///
  /// 呼び出し側でキャンセル確認を済ませてから呼ぶ。
  Future<void> _resetDefault() async {
    final custom = _resetPlatformDefault;
    if (custom != null) {
      try {
        await custom();
      } on Object catch (e) {
        log('voice').warning('出力デバイスの既定への復帰に失敗しました', e);
      }
      return;
    }
    if (!_mobile) return;
    try {
      await lk.AudioManager.instance.setSpeakerOutputPreferred(true);
    } on Object catch (e) {
      log('voice').warning('出力デバイスの既定への復帰に失敗しました', e);
    }
  }

  Future<void> _setGlobalDevice(lk.MediaDevice device) async {
    final custom = _selectGlobal;
    try {
      if (custom != null) {
        await custom(device);
      } else {
        if (!audioBackendAvailable) return;
        await lk.Hardware.instance.selectAudioOutput(device);
      }
    } on Object catch (e) {
      log('voice').warning('出力デバイスの選択に失敗しました', e);
    }
  }

  Future<void> _setRoomDevice(lk.Room room, lk.MediaDevice device) async {
    // デスクトップでは playout 初期化後に libwebrtc が SetPlayoutDevice を拒否し、
    // flutter-webrtc がその失敗を無視するため、通話中の切替が即時反映されない
    // 場合がある（クラスコメントの既知の制限を参照）。
    final custom = _selectRoom;
    try {
      if (custom != null) {
        await custom(room, device);
      } else {
        await room.setAudioOutputDevice(device);
      }
    } on Object catch (e) {
      log('voice').warning('ルームへの出力デバイス設定に失敗しました', e);
    }
  }

  /// [outputDeviceId] をすべての [rooms] に適用する。
  ///
  /// 接続中のルームが無いときはグローバル（Hardware）へ適用する。
  Future<void> apply({
    required String? outputDeviceId,
    required Iterable<lk.Room> rooms,
  }) async {
    final roomList = rooms.toList();
    final device = await resolve(outputDeviceId);
    if (device == null) {
      if (outputDeviceId == null) await _resetDefault();
      return;
    }
    if (roomList.isEmpty) {
      await _setGlobalDevice(device);
      return;
    }
    for (final room in roomList) {
      await _setRoomDevice(room, device);
    }
  }

  /// 単一ルームへ [outputDeviceId] を適用する。
  ///
  /// [isCancelled] が true を返した場合は適用しない（退出・再接続中の競合防止）。
  Future<void> applyToRoom(
    lk.Room room,
    String? outputDeviceId, {
    bool Function()? isCancelled,
  }) async {
    if (isCancelled?.call() ?? false) return;
    final device = await resolve(outputDeviceId);
    if (isCancelled?.call() ?? false) return;
    if (device == null) {
      if (outputDeviceId == null) await _resetDefault();
      return;
    }
    await _setRoomDevice(room, device);
  }
}
