package com.repairehub

import android.os.Handler
import android.os.Looper
import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.repairehub/install_referrer"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "getInstallReferrer") {
                    fetchInstallReferrer(result)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun fetchInstallReferrer(result: MethodChannel.Result) {
        val mainHandler = Handler(Looper.getMainLooper())
        var replied = false
        fun sendOnce(value: String?) {
            mainHandler.post {
                if (!replied) {
                    replied = true
                    result.success(value)
                }
            }
        }

        try {
            val client = InstallReferrerClient.newBuilder(this).build()
            client.startConnection(object : InstallReferrerStateListener {
                override fun onInstallReferrerSetupFinished(responseCode: Int) {
                    try {
                        if (responseCode == InstallReferrerClient.InstallReferrerResponse.OK) {
                            val referrer = client.installReferrer?.installReferrer
                            sendOnce(referrer)
                        } else {
                            sendOnce(null)
                        }
                    } catch (_: Exception) {
                        sendOnce(null)
                    } finally {
                        try {
                            client.endConnection()
                        } catch (_: Exception) {
                        }
                    }
                }

                override fun onInstallReferrerServiceDisconnected() {
                    sendOnce(null)
                }
            })
        } catch (_: Exception) {
            sendOnce(null)
        }
    }
}
