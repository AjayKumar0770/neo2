package com.example.live_caption

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat
import org.vosk.Model
import org.vosk.Recognizer
import org.vosk.android.StorageService
import kotlin.concurrent.thread
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.BasicMessageChannel
import io.flutter.plugin.common.JSONMessageCodec
import java.io.File
import java.io.IOException

class AudioCaptureService : Service() {

    companion object {
        private const val TAG = "AudioCaptureService"
        private const val NOTIFICATION_ID = 101
        private const val CHANNEL_ID = "live_caption_audio_capture"
        
        const val EXTRA_RESULT_CODE = "extra_result_code"
        const val EXTRA_RESULT_DATA = "extra_result_data"
        
        const val ACTION_START = "action_start"
        const val ACTION_STOP = "action_stop"
    }

    private var mediaProjection: MediaProjection? = null
    private var audioRecord: AudioRecord? = null
    private var isRecording = false
    private var recordingThread: Thread? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile private var voskModel: Model? = null
    @Volatile private var voskRecognizer: Recognizer? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            stopSelf()
            return START_NOT_STICKY
        }

        val action = intent.action
        if (action == ACTION_STOP) {
            Log.d(TAG, "Stopping service via action")
            stopServiceAndCleanup()
            return START_NOT_STICKY
        }

        val resultCode = intent.getIntExtra(EXTRA_RESULT_CODE, 0)
        val resultData = intent.getParcelableExtra<Intent>(EXTRA_RESULT_DATA)

        if (resultCode == 0 || resultData == null) {
            Log.e(TAG, "Invalid projection token parameters")
            stopSelf()
            return START_NOT_STICKY
        }

        Log.d(TAG, "Starting Foreground Service and Audio Capture")
        startForegroundServiceNotification()
        
        try {
            val projectionManager = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            mediaProjection = projectionManager.getMediaProjection(resultCode, resultData)
            
            if (mediaProjection == null) {
                Log.e(TAG, "MediaProjection token creation failed")
                stopSelf()
                return START_NOT_STICKY
            }

            mediaProjection?.registerCallback(object : MediaProjection.Callback() {
                override fun onStop() {
                    Log.d(TAG, "MediaProjection stopped by system/user")
                    stopServiceAndCleanup()
                }
            }, mainHandler)

            startAudioCapture()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to start MediaProjection or audio capture: ${e.message}", e)
            stopSelf()
        }

        return START_NOT_STICKY
    }

    private fun startForegroundServiceNotification() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "LiveSpeak Audio Capture",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Captures internal audio playback for live transcription."
            }
            val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notificationManager.createNotificationChannel(channel)
        }

        val notification: Notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("LiveSpeak Captions Overlay")
            .setContentText("Listening to internal media audio...")
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setOngoing(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .build()

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID, 
                    notification, 
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: SecurityException) {
            Log.e(TAG, "SecurityException starting foreground service: ${e.message}", e)
            sendLogToDart("SecurityException: ${e.message}")
            stopSelf()
        } catch (e: Exception) {
            Log.e(TAG, "Exception starting foreground service: ${e.message}", e)
            sendLogToDart("Exception: ${e.message}")
            stopSelf()
        }
    }

    private fun startAudioCapture() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            Log.e(TAG, "AudioPlaybackCaptureConfig is only supported on Android 10 (Q) or higher")
            stopSelf()
            return
        }

        val projection = mediaProjection ?: return
        
        // 1. Explicitly capturing Media players, Games, and Unidentified audio streams
        val captureConfig = AudioPlaybackCaptureConfiguration.Builder(projection)
            .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
            .addMatchingUsage(AudioAttributes.USAGE_GAME)
            .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
            .build()

        // 3. Maintaining standard mono 16kHz stream profile
        val sampleRate = 16000
        val channelConfig = AudioFormat.CHANNEL_IN_MONO
        val audioFormat = AudioFormat.ENCODING_PCM_16BIT

        val minBufferSize = AudioRecord.getMinBufferSize(sampleRate, channelConfig, audioFormat)
        val bufferSize = minBufferSize * 2

        try {
            audioRecord = AudioRecord.Builder()
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setSampleRate(sampleRate)
                        .setChannelMask(channelConfig)
                        .setEncoding(audioFormat)
                        .build()
                )
                .setBufferSizeInBytes(bufferSize)
                .setAudioPlaybackCaptureConfig(captureConfig)
                .build()

            audioRecord?.startRecording()
            isRecording = true

            // Unpack and load Vosk model using custom internal storage copier
            thread(start = true, name = "VoskInitThread") {
                try {
                    try {
                        System.loadLibrary("vosk")
                        Log.d(TAG, "libvosk loaded successfully manually")
                    } catch (t: Throwable) {
                        Log.e(TAG, "System.loadLibrary('vosk') failed: ${t.message}", t)
                        sendLogToDart("libvosk load failed: ${t.message}")
                    }

                    sendLogToDart("Starting Vosk model unpacking...")
                    val modelPath = unpackModel(this@AudioCaptureService, "model-en-us", "model")
                    Log.d(TAG, "Vosk model unpacked successfully at $modelPath")
                    sendLogToDart("Vosk model unpacked successfully")
                    
                    val model = Model(modelPath)
                    voskModel = model
                    voskRecognizer = Recognizer(model, 16000.0f)
                    Log.d(TAG, "Vosk Recognizer initialized")
                    sendLogToDart("Vosk Recognizer initialized")
                } catch (e: Throwable) {
                    Log.e(TAG, "Error initializing Vosk: ${e.message}", e)
                    sendLogToDart("Error initializing Vosk: ${e.message}")
                }
            }

            // 2. Zero uid restrictions or package name filters on the loop thread
            recordingThread = thread(start = true, name = "AudioRecordThread") {
                val buffer = ByteArray(2048)
                while (isRecording) {
                    val record = audioRecord
                    if (record == null || record.state != AudioRecord.STATE_INITIALIZED) {
                        break
                    }
                    
                    val bytesRead = record.read(buffer, 0, buffer.size)
                    if (bytesRead > 0) {
                        val chunk = buffer.copyOfRange(0, bytesRead)
                        
                        // Feed chunk to Vosk recognizer
                        val recognizer = voskRecognizer
                        if (recognizer != null) {
                            try {
                                val resultReady = recognizer.acceptWaveForm(chunk, bytesRead)
                                if (resultReady) {
                                    val resultJson = recognizer.result
                                    val text = parseVoskJsonText(resultJson)
                                    if (!text.isNullOrEmpty()) {
                                        sendTextToDart(text, isFinal = true)
                                    }
                                } else {
                                    val partialJson = recognizer.partialResult
                                    val text = parseVoskJsonPartialText(partialJson)
                                    if (!text.isNullOrEmpty()) {
                                        sendTextToDart(text, isFinal = false)
                                    }
                                }
                            } catch (e: Exception) {
                                // Ignore
                            }
                        }
                    } else if (bytesRead < 0) {
                        Log.e(TAG, "Error reading from AudioRecord: $bytesRead")
                        break
                    }
                }
            }
            Log.d(TAG, "Audio Record capture thread successfully started")
        } catch (e: SecurityException) {
            Log.e(TAG, "SecurityException: RECORD_AUDIO permission missing or projection invalid: ${e.message}", e)
            sendLogToDart("SecurityException: RECORD_AUDIO permission missing or projection invalid: ${e.message}")
            stopSelf()
        } catch (e: Throwable) {
            Log.e(TAG, "Error initializing AudioRecord: ${e.message}", e)
            sendLogToDart("Error initializing AudioRecord: ${e.message}")
            stopSelf()
        }
    }

    private fun stopServiceAndCleanup() {
        Log.d(TAG, "stopServiceAndCleanup called")
        isRecording = false
        recordingThread?.interrupt()
        recordingThread = null

        cleanupVosk()

        try {
            audioRecord?.stop()
            audioRecord?.release()
        } catch (e: Exception) {
            Log.e(TAG, "Error stopping AudioRecord: ${e.message}")
        }
        audioRecord = null

        try {
            mediaProjection?.stop()
        } catch (e: Exception) {
            Log.e(TAG, "Error stopping MediaProjection: ${e.message}")
        }
        mediaProjection = null

        stopForeground(true)
        stopSelf()
    }

    private fun cleanupVosk() {
        try {
            voskRecognizer?.close()
        } catch (e: Exception) {
            Log.e(TAG, "Error closing Vosk recognizer: ${e.message}")
        }
        voskRecognizer = null
        voskModel = null
    }

    private fun parseVoskJsonText(jsonStr: String): String? {
        return try {
            val json = org.json.JSONObject(jsonStr)
            json.optString("text", "")
        } catch (e: Exception) {
            null
        }
    }

    private fun parseVoskJsonPartialText(jsonStr: String): String? {
        return try {
            val json = org.json.JSONObject(jsonStr)
            json.optString("partial", "")
        } catch (e: Exception) {
            null
        }
    }

    private fun sendTextToDart(text: String, isFinal: Boolean) {
        mainHandler.post {
            // 1. Send to Main App EventChannel
            val eventData = mapOf(
                "type" to "text",
                "text" to text,
                "isFinal" to isFinal
            )
            MainActivity.sendEvent(eventData)

            // 2. Send directly to overlay basic message channel
            try {
                val cachedEngine = FlutterEngineCache.getInstance().get("myCachedEngine")
                if (cachedEngine != null) {
                    val overlayMessageChannel = BasicMessageChannel(
                        cachedEngine.dartExecutor.binaryMessenger,
                        "x-slayer/overlay_messenger",
                        JSONMessageCodec.INSTANCE
                    )
                    overlayMessageChannel.send(text)
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error sending text directly to overlay: ${e.message}")
            }
        }
    }

    private fun sendLogToDart(msg: String) {
        mainHandler.post {
            // 1. Send to Main App EventChannel
            val eventData = mapOf(
                "type" to "log",
                "message" to msg
            )
            MainActivity.sendEvent(eventData)

            // 2. Send directly to overlay basic message channel
            try {
                val cachedEngine = FlutterEngineCache.getInstance().get("myCachedEngine")
                if (cachedEngine != null) {
                    val overlayMessageChannel = BasicMessageChannel(
                        cachedEngine.dartExecutor.binaryMessenger,
                        "x-slayer/overlay_messenger",
                        JSONMessageCodec.INSTANCE
                    )
                    var overlayMsg = msg
                    if (msg.contains("unpack") || msg.contains("Starting")) {
                        overlayMsg = "Loading offline model..."
                    } else if (msg.contains("initialized")) {
                        overlayMsg = "Model ready. Waiting for audio..."
                    } else if (msg.contains("Failed") || msg.contains("Error")) {
                        overlayMsg = "Model error: $msg"
                    }
                    overlayMessageChannel.send(overlayMsg)
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error sending log directly to overlay: ${e.message}")
            }
        }
    }

    override fun onDestroy() {
        Log.d(TAG, "onDestroy called")
        stopServiceAndCleanup()
        super.onDestroy()
    }

    private fun unpackModel(context: Context, assetName: String, targetDirName: String): String {
        val assetManager = context.assets
        val targetDir = File(context.filesDir, targetDirName)
        val modelDir = File(targetDir, assetName)
        
        // 1. Read UUID from assets
        val assetUuid = try {
            assetManager.open("$assetName/uuid").use { input ->
                input.bufferedReader().use { it.readLine()?.trim() ?: "" }
            }
        } catch (e: Exception) {
            throw IOException("Failed to read uuid from assets: ${e.message}", e)
        }

        // 2. Read UUID from destination (if exists)
        val destUuidFile = File(modelDir, "uuid")
        val destUuid = if (destUuidFile.exists()) {
            try {
                destUuidFile.inputStream().use { input ->
                    input.bufferedReader().use { it.readLine()?.trim() ?: "" }
                }
            } catch (e: Exception) {
                ""
            }
        } else {
            ""
        }

        // 3. Compare UUIDs. If matching, skip copying
        if (destUuid.isNotEmpty() && destUuid == assetUuid) {
            Log.d(TAG, "Model UUID matches, skipping copy. Path: ${modelDir.absolutePath}")
            return modelDir.absolutePath
        }

        // 4. Otherwise, clear target directory and copy
        Log.d(TAG, "Model UUID mismatch or first run. Copying assets...")
        deleteRecursive(modelDir)
        copyAssetsRecursive(assetManager, assetName, targetDir)
        
        // 5. Copy the uuid file to destination as well
        copyFileAsset(assetManager, "$assetName/uuid", File(modelDir, "uuid"))

        return modelDir.absolutePath
    }

    private fun deleteRecursive(fileOrDirectory: File) {
        if (fileOrDirectory.isDirectory) {
            fileOrDirectory.listFiles()?.forEach { deleteRecursive(it) }
        }
        fileOrDirectory.delete()
    }

    private fun copyAssetsRecursive(assetManager: android.content.res.AssetManager, assetPath: String, targetDir: File) {
        val assetsList = assetManager.list(assetPath) ?: emptyArray()
        if (assetsList.isEmpty()) {
            // It's a file
            if (!assetPath.endsWith("uuid")) {
                val destFile = File(targetDir, assetPath)
                destFile.parentFile?.mkdirs()
                copyFileAsset(assetManager, assetPath, destFile)
            }
        } else {
            // It's a directory
            val dir = File(targetDir, assetPath)
            dir.mkdirs()
            for (asset in assetsList) {
                copyAssetsRecursive(assetManager, "$assetPath/$asset", targetDir)
            }
        }
    }

    private fun copyFileAsset(assetManager: android.content.res.AssetManager, assetPath: String, destFile: File) {
        Log.d(TAG, "Copying asset $assetPath to ${destFile.absolutePath}")
        assetManager.open(assetPath).use { input ->
            destFile.outputStream().use { output ->
                input.copyTo(output)
            }
        }
    }
}
