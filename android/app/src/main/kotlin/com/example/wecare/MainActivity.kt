package com.example.wecare

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.ContactsContract
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.example.wecare/assistant"
        private const val PCM_CHANNEL = "com.example.wecare/pcm_stream"
        private const val REQ_CALL_PHONE = 4101
        private const val REQ_READ_CONTACTS = 4102
        private const val ALARM_AUTO_STOP_MS = 45000L
    }

    private var pendingCallNumber: String? = null
    private var pendingCallResult: MethodChannel.Result? = null
    private var pendingContactQuery: String? = null
    private var pendingContactResult: MethodChannel.Result? = null
    private var activeRingtone: Ringtone? = null
    private var activeVibrator: Vibrator? = null
    private var pcmChannel: MethodChannel? = null
    private var pcmPlayer: AndroidPcmStreamPlayer? = null
    private val alarmHandler = Handler(Looper.getMainLooper())
    private val stopAlarmRunnable = Runnable { stopNativeAlarm() }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "directCall" -> {
                        val number = call.argument<String>("phoneNumber")?.trim().orEmpty()
                        if (number.isEmpty()) {
                            result.success(false)
                        } else {
                            handleDirectCall(number, result)
                        }
                    }
                    "searchContacts" -> {
                        val query = call.argument<String>("query")?.trim().orEmpty()
                        handleSearchContacts(query, result)
                    }
                    "startAlarm" -> {
                        val kind = call.argument<String>("kind") ?: "medicine"
                        result.success(startNativeAlarm(kind))
                    }
                    "stopAlarm" -> {
                        stopNativeAlarm()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        val streamChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PCM_CHANNEL)
        pcmChannel = streamChannel
        val player = AndroidPcmStreamPlayer {
            pcmChannel?.invokeMethod("onPcmPlaybackIdle", null)
        }
        pcmPlayer = player
        streamChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pcmInit" -> {
                    val sampleRate = call.argument<Int>("sampleRate") ?: 24000
                    val channelCount = call.argument<Int>("channelCount") ?: 1
                    try {
                        player.init(sampleRate, channelCount)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("PcmInitError", e.message, null)
                    }
                }
                "pcmFeed" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes != null) {
                        player.feed(bytes)
                    }
                    result.success(true)
                }
                "pcmFlush" -> {
                    player.flush()
                    result.success(true)
                }
                "pcmInterrupt" -> {
                    player.interrupt()
                    result.success(true)
                }
                "pcmRelease" -> {
                    player.release()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        pcmPlayer?.release()
        pcmPlayer = null
        pcmChannel?.setMethodCallHandler(null)
        pcmChannel = null
        stopNativeAlarm()
        super.onDestroy()
    }

    private fun startNativeAlarm(kind: String): Boolean {
        return try {
            stopNativeAlarm()
            val primaryUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            val ringtone = RingtoneManager.getRingtone(applicationContext, primaryUri)
            if (ringtone != null) {
                ringtone.audioAttributes = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    ringtone.isLooping = true
                }
                ringtone.play()
                activeRingtone = ringtone
            }

            val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                vm?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
            if (vibrator != null && vibrator.hasVibrator()) {
                val pattern = if (kind == "sos") {
                    longArrayOf(0, 650, 250, 650, 250)
                } else {
                    longArrayOf(0, 500, 500)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator.vibrate(VibrationEffect.createWaveform(pattern, 0))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(pattern, 0)
                }
                activeVibrator = vibrator
            }

            alarmHandler.removeCallbacks(stopAlarmRunnable)
            alarmHandler.postDelayed(stopAlarmRunnable, ALARM_AUTO_STOP_MS)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun stopNativeAlarm() {
        alarmHandler.removeCallbacks(stopAlarmRunnable)
        try {
            activeRingtone?.stop()
        } catch (_: Exception) {
        }
        activeRingtone = null
        try {
            activeVibrator?.cancel()
        } catch (_: Exception) {
        }
        activeVibrator = null
    }

    private fun handleDirectCall(phoneNumber: String, result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CALL_PHONE)
            == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(placeCallIntent(phoneNumber, useActionCall = true))
            return
        }
        pendingCallNumber = phoneNumber
        pendingCallResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.CALL_PHONE),
            REQ_CALL_PHONE,
        )
    }

    private fun placeCallIntent(phoneNumber: String, useActionCall: Boolean): Boolean {
        return try {
            val action = if (useActionCall) Intent.ACTION_CALL else Intent.ACTION_DIAL
            val intent = Intent(action, Uri.parse("tel:$phoneNumber")).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun handleSearchContacts(query: String, result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_CONTACTS)
            == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(queryDeviceContacts(query))
            return
        }
        pendingContactQuery = query
        pendingContactResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.READ_CONTACTS),
            REQ_READ_CONTACTS,
        )
    }

    private fun queryDeviceContacts(query: String): List<Map<String, String>> {
        val matches = mutableListOf<Map<String, String>>()
        val seen = mutableSetOf<String>()
        val normalizedQuery = query.lowercase().trim()
        val projection = arrayOf(
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
            ContactsContract.CommonDataKinds.Phone.NUMBER,
        )

        val cursor = contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            projection,
            null,
            null,
            "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} ASC",
        ) ?: return matches

        cursor.use { c ->
            val nameIdx = c.getColumnIndex(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
            val phoneIdx = c.getColumnIndex(ContactsContract.CommonDataKinds.Phone.NUMBER)
            while (c.moveToNext()) {
                val name = if (nameIdx >= 0) c.getString(nameIdx)?.trim().orEmpty() else ""
                val phone = if (phoneIdx >= 0) c.getString(phoneIdx)?.trim().orEmpty() else ""
                if (name.isEmpty() || phone.isEmpty()) continue
                if (normalizedQuery.isNotEmpty() &&
                    !name.lowercase().contains(normalizedQuery)
                ) {
                    continue
                }
                val key = "${name.lowercase()}|${phone.replace(Regex("[^0-9+]"), "")}"
                if (seen.add(key)) {
                    matches.add(mapOf("name" to name, "phone" to phone))
                    if (matches.size >= 15) break
                }
            }
        }
        return matches
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        when (requestCode) {
            REQ_CALL_PHONE -> {
                val number = pendingCallNumber
                val res = pendingCallResult
                pendingCallNumber = null
                pendingCallResult = null
                if (number != null && res != null) {
                    val granted = grantResults.isNotEmpty() &&
                        grantResults[0] == PackageManager.PERMISSION_GRANTED
                    res.success(placeCallIntent(number, useActionCall = granted))
                }
            }
            REQ_READ_CONTACTS -> {
                val query = pendingContactQuery
                val res = pendingContactResult
                pendingContactQuery = null
                pendingContactResult = null
                if (query != null && res != null) {
                    val granted = grantResults.isNotEmpty() &&
                        grantResults[0] == PackageManager.PERMISSION_GRANTED
                    if (granted) {
                        res.success(queryDeviceContacts(query))
                    } else {
                        res.success(emptyList<Map<String, String>>())
                    }
                }
            }
        }
    }
}
