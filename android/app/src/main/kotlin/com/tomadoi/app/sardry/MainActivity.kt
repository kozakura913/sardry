package com.tomadoi.app.sardry

import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val audioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.tomadoi.app.sardry/audio")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setKeepRecording" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        // AudioRecord の開始・停止は時間がかかることがあるので UI スレッドで行わない。
                        audioExecutor.execute {
                            val ok = setKeepRecording(enabled)
                            mainHandler.post { result.success(ok) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        audioExecutor.shutdown()
        super.onDestroy()
    }

    /**
     * flutter_webrtc の JavaAudioDeviceModule に、アプリ側からの録音要求を出す（または取り下げる）。
     *
     * webrtc-sdk は送信トラックがすべて無効になると録音を止めるが、アプリ側から
     * requestStartRecording() していれば録音を続ける。入力感度（VAD）のメーターは
     * この録音から音を受け取るので、送信を止めている間もレベルを測れるようにする。
     *
     * org.webrtc はアプリのコンパイル時のクラスパスにないので、リフレクションで呼ぶ。
     */
    private fun setKeepRecording(enabled: Boolean): Boolean {
        return try {
            val pluginClass = Class.forName("com.cloudwebrtc.webrtc.FlutterWebRTCPlugin")
            val plugin = pluginClass.getField("sharedSingleton").get(null) ?: return false
            val adm = pluginClass.getMethod("getAudioDeviceModule").invoke(plugin) ?: return false
            if (enabled) {
                adm.javaClass.getMethod("requestStartRecording").invoke(adm) as? Boolean ?: true
            } else {
                adm.javaClass.getMethod("requestStopRecording").invoke(adm)
                true
            }
        } catch (e: Exception) {
            Log.w("Sardry", "setKeepRecording($enabled) failed", e)
            false
        }
    }
}
