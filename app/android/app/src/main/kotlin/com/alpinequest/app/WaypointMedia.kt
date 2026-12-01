package com.alpinequest.app

import android.Manifest
import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

internal class WaypointMedia(private val activity: Activity) {
    private data class Capture(val file: File, val result: MethodChannel.Result)
    private data class Recording(val file: File, val recorder: MediaRecorder)
    private data class Playback(val file: File, val player: MediaPlayer, val result: MethodChannel.Result)
    private data class Permission(
        val result: MethodChannel.Result,
        val run: () -> Unit,
    )

    private var permission: Permission? = null
    private var capture: Capture? = null
    private var recording: Recording? = null
    private var playback: Playback? = null

    fun bind(messenger: BinaryMessenger) {
        MethodChannel(messenger, "sabyrmap/waypoint_media").setMethodCallHandler { call, result ->
            when (call.method) {
                "takePhoto" -> withPermission(Manifest.permission.CAMERA, result) { takePhoto(result) }
                "startRecording" -> withPermission(Manifest.permission.RECORD_AUDIO, result) { startRecording(result) }
                "finishRecording" -> finishRecording(result)
                "discardRecording" -> {
                    discardRecording()
                    result.success(null)
                }
                "playAudio" -> playAudio(call.arguments as? ByteArray, result)
                "stopPlayback" -> {
                    stopPlayback()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun withPermission(name: String, result: MethodChannel.Result, run: () -> Unit) {
        if (permission != null || capture != null || recording != null) {
            result.error("busy", null, null)
        } else if (activity.checkSelfPermission(name) == PackageManager.PERMISSION_GRANTED) {
            run()
        } else {
            permission = Permission(result, run)
            activity.requestPermissions(arrayOf(name), REQUEST_PERMISSION)
        }
    }

    fun onPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != REQUEST_PERMISSION) return false
        val pending = permission
        permission = null
        if (pending != null) {
            if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) pending.run()
            else pending.result.error("permission_denied", null, null)
        }
        return true
    }

    @Suppress("DEPRECATION")
    private fun takePhoto(result: MethodChannel.Result) {
        var file: File? = null
        try {
            file = temporaryFile(".jpg")
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.waypoint_media", file)
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                clipData = ClipData.newRawUri("photo", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            }
            capture = Capture(file, result)
            activity.startActivityForResult(intent, REQUEST_PHOTO)
        } catch (error: Exception) {
            capture = null
            file?.delete()
            result.error("camera_failed", error.message, null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != REQUEST_PHOTO) return false
        val pending = capture ?: return true
        capture = null
        if (resultCode == Activity.RESULT_OK) {
            returnMedia(pending.file, pending.result)
        } else {
            pending.file.delete()
            pending.result.success(null)
        }
        return true
    }

    @Suppress("DEPRECATION")
    private fun startRecording(result: MethodChannel.Result) {
        var file: File? = null
        var recorder: MediaRecorder? = null
        try {
            file = temporaryFile(".m4a")
            recorder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) MediaRecorder(activity) else MediaRecorder()
            recorder.apply {
                setAudioSource(MediaRecorder.AudioSource.MIC)
                setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                setAudioChannels(1)
                setAudioSamplingRate(44100)
                setAudioEncodingBitRate(64000)
                setOutputFile(file.absolutePath)
                prepare()
                start()
            }
            recording = Recording(file, recorder)
            result.success(null)
        } catch (error: Exception) {
            recorder?.release()
            file?.delete()
            result.error("recording_failed", error.message, null)
        }
    }

    private fun finishRecording(result: MethodChannel.Result) {
        val active = recording
        if (active == null) {
            result.error("recording_interrupted", null, null)
            return
        }
        recording = null
        val stopped = runCatching { active.recorder.stop() }
        active.recorder.release()
        if (stopped.isSuccess) returnMedia(active.file, result)
        else {
            active.file.delete()
            result.error("recording_failed", stopped.exceptionOrNull()?.message, null)
        }
    }

    private fun returnMedia(file: File, result: MethodChannel.Result) {
        try {
            if (file.length() !in 1L..MAX_BYTES) {
                result.error("invalid_media_size", null, null)
            } else {
                result.success(file.readBytes())
            }
        } catch (error: Exception) {
            result.error("media_read_failed", error.message, null)
        } finally {
            file.delete()
        }
    }

    private fun playAudio(bytes: ByteArray?, result: MethodChannel.Result) {
        if (bytes == null || bytes.size.toLong() !in 1L..MAX_BYTES) {
            result.error("invalid_media_size", null, null)
            return
        }
        stopPlayback()
        var file: File? = null
        var player: MediaPlayer? = null
        try {
            file = temporaryFile(".m4a")
            file.writeBytes(bytes)
            val activePlayer = MediaPlayer()
            player = activePlayer
            playback = Playback(file, activePlayer, result)
            activePlayer.setDataSource(file.absolutePath)
            activePlayer.setOnPreparedListener {
                if (playback?.player === it) it.start()
            }
            activePlayer.setOnCompletionListener {
                if (playback?.player === it) stopPlayback()
            }
            activePlayer.setOnErrorListener { failed, _, _ ->
                if (playback?.player === failed) stopPlayback(failed = true)
                true
            }
            activePlayer.prepareAsync()
        } catch (error: Exception) {
            playback = null
            player?.release()
            file?.delete()
            result.error("playback_failed", error.message, null)
        }
    }

    private fun stopPlayback(failed: Boolean = false) {
        val active = playback ?: return
        playback = null
        active.player.release()
        active.file.delete()
        if (failed) active.result.error("playback_failed", null, null)
        else active.result.success(null)
    }

    private fun discardRecording() {
        val active = recording ?: return
        recording = null
        active.recorder.release()
        active.file.delete()
    }

    fun stopInAppMedia() {
        discardRecording()
        stopPlayback()
    }

    fun dispose() {
        stopInAppMedia()
        permission?.result?.success(null)
        permission = null
        capture?.let {
            it.file.delete()
            it.result.success(null)
        }
        capture = null
    }

    private fun temporaryFile(suffix: String): File {
        val directory = File(activity.cacheDir, "waypoint_capture")
        directory.mkdirs()
        return File.createTempFile("waypoint-", suffix, directory)
    }

    private companion object {
        const val REQUEST_PERMISSION = 27801
        const val REQUEST_PHOTO = 27802
        const val MAX_BYTES = 16L * 1024 * 1024
    }
}
