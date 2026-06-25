package com.example.live_caption

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        private const val TAG = "MainActivity"
        private const val METHOD_CHANNEL_NAME = "com.example.live_caption/audio_capture"
        private const val EVENT_CHANNEL_NAME = "com.example.live_caption/audio_capture_stream"
        private const val REQUEST_CODE_SCREEN_CAPTURE = 1002
        
        var eventSink: EventChannel.EventSink? = null
        private val eventBuffer = ArrayList<Any>()

        fun sendEvent(event: Any) {
            val sink = eventSink
            if (sink != null) {
                sink.success(event)
            } else {
                synchronized(eventBuffer) {
                    eventBuffer.add(event)
                }
            }
        }
    }

    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Set up MethodChannel
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL_NAME)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startAudioCapture" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                            result.error(
                                "UNSUPPORTED_OS",
                                "AudioPlaybackCapture is only supported on Android 10 (Q) or higher.",
                                null
                            )
                            return@setMethodCallHandler
                        }
                        
                        pendingResult = result
                        requestMediaProjectionToken()
                    }
                    "stopAudioCapture" -> {
                        stopAudioCaptureService()
                        result.success(true)
                    }
                    else -> {
                        result.notImplemented()
                    }
                }
            }

        // Set up EventChannel
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL_NAME)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    Log.d(TAG, "EventChannel: Dart is listening to audio bytes stream")
                    eventSink = events
                    events?.let { sink ->
                        synchronized(eventBuffer) {
                            for (event in eventBuffer) {
                                sink.success(event)
                            }
                            eventBuffer.clear()
                        }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    Log.d(TAG, "EventChannel: Dart cancelled audio bytes stream listener")
                    eventSink = null
                }
            })
    }

    private fun requestMediaProjectionToken() {
        val projectionManager = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        val captureIntent = projectionManager.createScreenCaptureIntent()
        startActivityForResult(captureIntent, REQUEST_CODE_SCREEN_CAPTURE)
    }

    private fun stopAudioCaptureService() {
        Log.d(TAG, "Stopping AudioCaptureService")
        val serviceIntent = Intent(this, AudioCaptureService::class.java).apply {
            action = AudioCaptureService.ACTION_STOP
        }
        stopService(serviceIntent)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        
        if (requestCode == REQUEST_CODE_SCREEN_CAPTURE) {
            val result = pendingResult
            pendingResult = null

            if (resultCode == Activity.RESULT_OK && data != null) {
                Log.d(TAG, "MediaProjection token granted by user. Starting service.")
                
                val serviceIntent = Intent(this, AudioCaptureService::class.java).apply {
                    action = AudioCaptureService.ACTION_START
                    putExtra(AudioCaptureService.EXTRA_RESULT_CODE, resultCode)
                    putExtra(AudioCaptureService.EXTRA_RESULT_DATA, data)
                }

                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(serviceIntent)
                    } else {
                        startService(serviceIntent)
                    }
                    result?.success(true)
                } catch (e: Exception) {
                    Log.e(TAG, "Failed to start AudioCaptureService: ${e.message}", e)
                    result?.success(false)
                }
            } else {
                Log.w(TAG, "MediaProjection token denied or cancelled by user.")
                result?.success(false)
            }
        }
    }
}
