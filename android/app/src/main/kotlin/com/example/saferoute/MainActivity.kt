package com.example.saferoute

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.telephony.SmsManager
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.saferoute/emergency"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sendSms" -> {
                        val phone = call.argument<String>("phone")
                        val message = call.argument<String>("message")
                        if (phone != null && message != null) {
                            try {
                                if (ActivityCompat.checkSelfPermission(this, Manifest.permission.SEND_SMS)
                                    == PackageManager.PERMISSION_GRANTED
                                ) {
                                    val smsManager = SmsManager.getDefault()
                                    // Split long messages into parts
                                    val parts = smsManager.divideMessage(message)
                                    smsManager.sendMultipartTextMessage(phone, null, parts, null, null)
                                    result.success(true)
                                } else {
                                    result.error("NO_PERMISSION", "SEND_SMS permission not granted", null)
                                }
                            } catch (e: Exception) {
                                result.error("SMS_FAILED", e.message, null)
                            }
                        } else {
                            result.error("INVALID_ARGS", "phone and message required", null)
                        }
                    }
                    "directCall" -> {
                        val phone = call.argument<String>("phone")
                        if (phone != null) {
                            try {
                                if (ActivityCompat.checkSelfPermission(this, Manifest.permission.CALL_PHONE)
                                    == PackageManager.PERMISSION_GRANTED
                                ) {
                                    val intent = Intent(Intent.ACTION_CALL)
                                    intent.data = Uri.parse("tel:$phone")
                                    startActivity(intent)
                                    result.success(true)
                                } else {
                                    // Fallback to dialer if no CALL_PHONE permission
                                    val intent = Intent(Intent.ACTION_DIAL)
                                    intent.data = Uri.parse("tel:$phone")
                                    startActivity(intent)
                                    result.success(false)
                                }
                            } catch (e: Exception) {
                                result.error("CALL_FAILED", e.message, null)
                            }
                        } else {
                            result.error("INVALID_ARGS", "phone required", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
