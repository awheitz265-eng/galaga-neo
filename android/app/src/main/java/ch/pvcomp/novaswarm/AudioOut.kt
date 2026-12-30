package ch.pvcomp.novaswarm

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Process
import android.util.Log
import kotlin.math.max

/** Spielt den Synthesizer über einen AudioTrack mit geringer Latenz ab. */
class AudioOut(private val synth: Synth) {
    @Volatile private var running = false
    private var thread: Thread? = null

    fun start() {
        if (running) return
        running = true
        thread = Thread({ loop() }, "audio").also { it.start() }
    }

    fun stop() {
        running = false
        thread?.join(500)
        thread = null
    }

    private fun loop() {
        Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
        val frames = 240
        var track: AudioTrack? = null
        try {
            val minBytes = AudioTrack.getMinBufferSize(RATE, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_FLOAT)
            track = AudioTrack.Builder()
                .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                .setAudioFormat(AudioFormat.Builder().setSampleRate(RATE).setEncoding(AudioFormat.ENCODING_PCM_FLOAT).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                .setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .setBufferSizeInBytes(max(minBytes, frames * 4 * 6))
                .build()
            track.play()
            val buf = FloatArray(frames)
            while (running) {
                synth.render(buf, frames)
                if (track.write(buf, 0, frames, AudioTrack.WRITE_BLOCKING) < 0) break
            }
        } catch (e: RuntimeException) {
            Log.w("NovaSwarm", "Tonausgabe nicht verfügbar, Spiel läuft stumm weiter", e)
        } finally {
            track?.release()
        }
    }

    companion object { const val RATE = 48000 }
}
