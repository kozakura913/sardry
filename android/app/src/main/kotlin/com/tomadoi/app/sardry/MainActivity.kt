package com.tomadoi.app.sardry

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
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
    private val pendingBluetoothPermissionResults = mutableListOf<MethodChannel.Result>()
    private var bluetoothPermissionRequestInFlight = false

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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.tomadoi.app.sardry/permissions")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestBluetoothConnect" -> requestBluetoothConnect(result)
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_BLUETOOTH_CONNECT) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        completeBluetoothPermissionRequests(granted)
    }

    override fun onDestroy() {
        // 権限ダイアログ表示中に Activity が破棄された場合も Dart 側の Future を終わらせる。
        completeBluetoothPermissionRequests(false)
        audioExecutor.shutdown()
        super.onDestroy()
    }

    /**
     * Android 12+（API 31+）の BLUETOOTH_CONNECT 実行時権限を確認し、未許可なら要求する。
     * 既に許可済み・Android 11 以下ならダイアログを出さず true を返す。
     * 要求中に別の呼び出しが来た場合は同じ結果を返す。
     */
    private fun requestBluetoothConnect(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            result.success(true)
            return
        }
        if (checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        if (isFinishing || isDestroyed) {
            result.success(false)
            return
        }
        pendingBluetoothPermissionResults.add(result)
        if (bluetoothPermissionRequestInFlight) return
        bluetoothPermissionRequestInFlight = true
        try {
            requestPermissions(
                arrayOf(Manifest.permission.BLUETOOTH_CONNECT),
                REQUEST_BLUETOOTH_CONNECT,
            )
        } catch (e: Exception) {
            Log.w("Sardry", "requestBluetoothConnect failed", e)
            completeBluetoothPermissionRequests(false)
        }
    }

    private fun completeBluetoothPermissionRequests(granted: Boolean) {
        bluetoothPermissionRequestInFlight = false
        val results = pendingBluetoothPermissionResults.toList()
        pendingBluetoothPermissionResults.clear()
        for (result in results) {
            result.success(granted)
        }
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

    companion object {
        private const val REQUEST_BLUETOOTH_CONNECT = 4101
    }
}
