// Android: 入力感度（VAD）でマイクの送信を止めている間も、録音を続けるよう頼む。
//
// Android の WebRTC（webrtc-sdk）は、送信中の音声トラックがすべて無効になると
// 録音（AudioRecord）そのものを止める。入力レベルのメーターも同じ録音から音を
// 受け取っているので、VAD でトラックを無効にした途端にレベルが届かなくなり、
// 話し始めてもゲートが二度と開かなくなる。メーターを動かしている間は、
// アプリ側からも録音を要求して止まらないようにする（MainActivity.kt）。

import 'dart:io';

import 'package:flutter/services.dart';

import '../../core/logging.dart';

const _channel = MethodChannel('com.tomadoi.app.sardry/audio');

/// 録音を続けるよう要求する（[keep] が false なら要求を取り下げる）。
/// Android 以外では何もしない。要求できたら true を返す。
Future<bool> setAndroidKeepRecording(bool keep) async {
  if (!Platform.isAndroid) return false;
  try {
    return await _channel.invokeMethod<bool>('setKeepRecording', {
          'enabled': keep,
        }) ??
        false;
  } on Object catch (e, s) {
    log('voice').warning('録音の継続を要求できません（keep=$keep）', e, s);
    return false;
  }
}
