package com.dramaflow.aistudio

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import java.nio.ByteBuffer
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tanh

/**
 * Sound effects of the Concat "Audio FX" tab: plain filters, echoes, a small reverb, drive and a ring modulator written for
 * DramaFlow. They are NOT copies of Concat's processing. The preset ids and the Dart side are in lib/core/audio_fx.dart.
 *
 * Pitch presets are made with Media3's SonicAudioProcessor (speed stays 1, so the length is unchanged); everything else is
 * [FxAudioProcessor], which works on 16-bit PCM only. None of this has been run on a phone.
 */
@OptIn(UnstableApi::class)
object AudioFx {
    /** Pitch change in semitones for a preset (0 = none). amount is -1..1. */
    fun semitones(id: String, amount: Double): Double {
        val m = abs(amount)
        return when (id) {
            "chipmunk" -> 2.0 + 8.0 * m
            "deep" -> -(2.0 + 6.0 * m)
            "sweet" -> 1.0 + 2.0 * m
            "pitch" -> amount * 12.0
            else -> 0.0
        }
    }

    /** The processors for one piece, in order (pitch first, then the filter chain). Empty when the id is unknown. */
    fun processors(id: String, amount: Double): List<AudioProcessor> {
        val out = ArrayList<AudioProcessor>()
        val semi = semitones(id, amount)
        if (abs(semi) >= 0.05) {
            val sonic = androidx.media3.common.audio.SonicAudioProcessor()
            sonic.setPitch(2.0.pow(semi / 12.0).toFloat())
            out.add(sonic)
        }
        out.add(FxAudioProcessor(id, amount.coerceIn(-1.0, 1.0)))
        return out
    }
}

private abstract class FxStage {
    abstract fun p(x: Float, ch: Int): Float
}

private const val LP = 0
private const val HP = 1
private const val PEAK = 2
private const val LOW_SHELF = 3
private const val HIGH_SHELF = 4

/** One biquad filter (RBJ cookbook), a separate state per channel. */
private class Biquad(type: Int, f0: Double, q: Double, gainDb: Double, sr: Int, chs: Int) : FxStage() {
    private val b0: Float
    private val b1: Float
    private val b2: Float
    private val a1: Float
    private val a2: Float
    private val x1 = FloatArray(chs)
    private val x2 = FloatArray(chs)
    private val y1 = FloatArray(chs)
    private val y2 = FloatArray(chs)

    init {
        val f = f0.coerceIn(20.0, sr * 0.45)
        val w0 = 2.0 * PI * f / sr
        val c = cos(w0)
        val s = sin(w0)
        val alpha = s / (2.0 * q)
        val a = 10.0.pow(gainDb / 40.0)
        val beta = 2.0 * sqrt(a) * alpha
        var nb0: Double
        var nb1: Double
        var nb2: Double
        var na0: Double
        var na1: Double
        var na2: Double
        when (type) {
            LP -> {
                nb0 = (1 - c) / 2; nb1 = 1 - c; nb2 = (1 - c) / 2
                na0 = 1 + alpha; na1 = -2 * c; na2 = 1 - alpha
            }
            HP -> {
                nb0 = (1 + c) / 2; nb1 = -(1 + c); nb2 = (1 + c) / 2
                na0 = 1 + alpha; na1 = -2 * c; na2 = 1 - alpha
            }
            PEAK -> {
                nb0 = 1 + alpha * a; nb1 = -2 * c; nb2 = 1 - alpha * a
                na0 = 1 + alpha / a; na1 = -2 * c; na2 = 1 - alpha / a
            }
            LOW_SHELF -> {
                nb0 = a * ((a + 1) - (a - 1) * c + beta)
                nb1 = 2 * a * ((a - 1) - (a + 1) * c)
                nb2 = a * ((a + 1) - (a - 1) * c - beta)
                na0 = (a + 1) + (a - 1) * c + beta
                na1 = -2 * ((a - 1) + (a + 1) * c)
                na2 = (a + 1) + (a - 1) * c - beta
            }
            else -> {
                nb0 = a * ((a + 1) + (a - 1) * c + beta)
                nb1 = -2 * a * ((a - 1) + (a + 1) * c)
                nb2 = a * ((a + 1) + (a - 1) * c - beta)
                na0 = (a + 1) - (a - 1) * c + beta
                na1 = 2 * ((a - 1) - (a + 1) * c)
                na2 = (a + 1) - (a - 1) * c - beta
            }
        }
        b0 = (nb0 / na0).toFloat()
        b1 = (nb1 / na0).toFloat()
        b2 = (nb2 / na0).toFloat()
        a1 = (na1 / na0).toFloat()
        a2 = (na2 / na0).toFloat()
    }

    override fun p(x: Float, ch: Int): Float {
        val y = b0 * x + b1 * x1[ch] + b2 * x2[ch] - a1 * y1[ch] - a2 * y2[ch]
        x2[ch] = x1[ch]
        x1[ch] = x
        y2[ch] = y1[ch]
        y1[ch] = y
        return y
    }
}

/** Echo: one delay line with feedback, mixed with the dry sound. */
private class EchoStage(delaySamples: Int, private val feedback: Float, private val mix: Float, chs: Int) : FxStage() {
    private val n = max(1, delaySamples)
    private val buf = Array(chs) { FloatArray(n) }
    private val pos = IntArray(chs)

    override fun p(x: Float, ch: Int): Float {
        val b = buf[ch]
        val i = pos[ch]
        val d = b[i]
        b[i] = x + d * feedback
        pos[ch] = if (i + 1 >= n) 0 else i + 1
        return x * (1f - mix * 0.5f) + d * mix
    }
}

/** A small Schroeder reverb: four damped comb filters and two all-pass filters. [scale] stretches the room. */
private class ReverbStage(sr: Int, scale: Double, private val feedback: Float, private val damp: Float, private val wet: Float, chs: Int) : FxStage() {
    private val combMs = doubleArrayOf(29.7, 37.1, 41.1, 43.7)
    private val allMs = doubleArrayOf(5.0, 1.7)
    private val combN = IntArray(4) { max(8, (combMs[it] * scale * sr / 1000.0).toInt()) }
    private val allN = IntArray(2) { max(4, (allMs[it] * sr / 1000.0).toInt()) }
    private val combBuf = Array(chs) { Array(4) { k -> FloatArray(combN[k]) } }
    private val combPos = Array(chs) { IntArray(4) }
    private val combLp = Array(chs) { FloatArray(4) }
    private val allBuf = Array(chs) { Array(2) { k -> FloatArray(allN[k]) } }
    private val allPos = Array(chs) { IntArray(2) }

    override fun p(x: Float, ch: Int): Float {
        var sum = 0f
        for (k in 0 until 4) {
            val b = combBuf[ch][k]
            val i = combPos[ch][k]
            val d = b[i]
            val lp = d * (1f - damp) + combLp[ch][k] * damp
            combLp[ch][k] = lp
            b[i] = x * 0.25f + lp * feedback
            combPos[ch][k] = if (i + 1 >= b.size) 0 else i + 1
            sum += d
        }
        var y = sum
        for (k in 0 until 2) {
            val b = allBuf[ch][k]
            val i = allPos[ch][k]
            val d = b[i]
            val v = y + d * 0.5f
            b[i] = v
            y = d - v * 0.5f
            allPos[ch][k] = if (i + 1 >= b.size) 0 else i + 1
        }
        return x * (1f - wet * 0.4f) + y * wet
    }
}

/** Soft clipping: tanh with a gain in front. */
private class DriveStage(private val gain: Float, private val level: Float) : FxStage() {
    private val norm = 1f / tanh(gain.toDouble()).toFloat()
    override fun p(x: Float, ch: Int): Float = tanh((x * gain).toDouble()).toFloat() * norm * level
}

/** Robot voice: ring modulation with a low sine plus a very short comb. */
private class RingStage(private val sr: Int, private val freq: Double, private val mix: Float, chs: Int) : FxStage() {
    private val n = max(2, (sr * 0.004).toInt())
    private val buf = Array(chs) { FloatArray(n) }
    private val pos = IntArray(chs)
    private var t = 0L
    private var lastCh = -1

    override fun p(x: Float, ch: Int): Float {
        if (ch <= lastCh) t++
        lastCh = ch
        val m = sin(2.0 * PI * freq * t / sr).toFloat()
        val b = buf[ch]
        val i = pos[ch]
        val d = b[i]
        b[i] = x
        pos[ch] = if (i + 1 >= n) 0 else i + 1
        val ring = x * (1f - mix) + x * m * mix
        return (ring + d * 0.5f) * 0.8f
    }
}

/** Lo-fi: fewer bits and a held sample. */
private class CrushStage(bits: Int, private val hold: Int, chs: Int) : FxStage() {
    private val levels = (1 shl (bits - 1)).toFloat()
    private val held = FloatArray(chs)
    private val count = IntArray(chs)

    override fun p(x: Float, ch: Int): Float {
        if (count[ch] % hold == 0) held[ch] = Math.round(x * levels) / levels
        count[ch]++
        return held[ch]
    }
}

/** Deterministic noise in -1..1 (no random: the same sound every render). */
private fun noise(n: Long): Float {
    var h = n * -7046029254386353131L
    h = h xor (h ushr 32)
    h *= -4658895280553007687L
    h = h xor (h ushr 29)
    return ((h and 0xFFFFFFL).toFloat() / 0x7FFFFF) - 1f
}

/** Vinyl crackle: now and then a short click, plus a little hiss. */
private class CrackleStage(private val level: Float) : FxStage() {
    private var n = 0L
    private var lastCh = -1
    override fun p(x: Float, ch: Int): Float {
        if (ch <= lastCh) n++
        lastCh = ch
        val r = noise(n)
        val click = if (abs(noise(n * 31 + 7)) > 0.9985f) r * 4f else 0f
        return x + (r * 0.15f + click) * level
    }
}

/** Whisper: breath noise that follows the loudness of the voice, mixed in with the thinned voice. */
private class BreathStage(private val level: Float, chs: Int) : FxStage() {
    private val env = FloatArray(chs)
    private var n = 0L
    private var lastCh = -1
    override fun p(x: Float, ch: Int): Float {
        if (ch <= lastCh) n++
        lastCh = ch
        env[ch] = max(abs(x), env[ch] * 0.9993f)
        return x * (1f - level * 0.5f) + noise(n * 17 + ch) * min(1f, env[ch] * 2.5f) * level * 0.6f
    }
}

/** Downward gate (noise reduction): quiet passages are turned down, with smooth opening and closing. */
private class GateStage(private val threshold: Float, private val floor: Float, chs: Int) : FxStage() {
    private val env = FloatArray(chs)
    private val gain = FloatArray(chs) { 1f }
    override fun p(x: Float, ch: Int): Float {
        env[ch] = max(abs(x), env[ch] * 0.9995f)
        val target = if (env[ch] < threshold) floor else 1f
        gain[ch] += (target - gain[ch]) * (if (target > gain[ch]) 0.02f else 0.002f)
        return x * gain[ch]
    }
}

/** A simple compressor with make-up gain (voice evening-out). */
private class CompStage(private val threshold: Float, private val ratio: Float, private val makeup: Float, chs: Int) : FxStage() {
    private val env = FloatArray(chs)
    override fun p(x: Float, ch: Int): Float {
        env[ch] = max(abs(x), env[ch] * 0.9992f)
        val e = env[ch]
        val g = if (e > threshold) (threshold + (e - threshold) / ratio) / e else 1f
        return x * g * makeup
    }
}

private class GainStage(private val g: Float) : FxStage() {
    override fun p(x: Float, ch: Int): Float = x * g
}

/**
 * Applies one preset to 16-bit PCM. The presets are built when the audio format is known (the filters need the sample rate).
 */
@OptIn(UnstableApi::class)
internal class FxAudioProcessor(private val id: String, private val amount: Double) : BaseAudioProcessor() {
    private var stages: List<FxStage> = emptyList()
    private var channels = 2

    override fun onConfigure(inputAudioFormat: AudioProcessor.AudioFormat): AudioProcessor.AudioFormat {
        if (inputAudioFormat.encoding != C.ENCODING_PCM_16BIT) {
            throw AudioProcessor.UnhandledAudioFormatException(inputAudioFormat)
        }
        channels = max(1, inputAudioFormat.channelCount)
        stages = build(inputAudioFormat.sampleRate, channels)
        return inputAudioFormat
    }

    override fun queueInput(inputBuffer: ByteBuffer) {
        val size = inputBuffer.remaining()
        if (size == 0) return
        val out = replaceOutputBuffer(size)
        val chs = channels
        var ch = 0
        while (inputBuffer.remaining() >= 2) {
            var x = inputBuffer.short / 32768f
            for (s in stages) x = s.p(x, ch)
            if (x.isNaN()) x = 0f
            val v = (x.coerceIn(-1f, 1f) * 32767f).toInt()
            out.putShort(v.toShort())
            ch++
            if (ch >= chs) ch = 0
        }
        inputBuffer.position(inputBuffer.limit())
        out.flip()
    }

    private fun build(sr: Int, chs: Int): List<FxStage> {
        val a = amount
        val m = abs(a).toFloat()
        val list = ArrayList<FxStage>()
        fun bq(type: Int, f: Double, q: Double, g: Double = 0.0) = list.add(Biquad(type, f, q, g, sr, chs))
        val q = 0.707
        when (id) {
            "bass" -> bq(LOW_SHELF, 120.0, q, a * 12.0)
            "treble" -> bq(HIGH_SHELF, 4000.0, q, a * 10.0)
            "bright" -> {
                bq(HIGH_SHELF, 6000.0, q, a * 9.0)
                bq(PEAK, 3500.0, 1.0, a * 3.0)
            }
            "deep" -> bq(LOW_SHELF, 200.0, q, 4.0 + 4.0 * m)
            "chipmunk" -> bq(HIGH_SHELF, 3000.0, q, 3.0 * m)
            "sweet" -> {
                bq(HIGH_SHELF, 5000.0, q, 2.0 + 4.0 * m)
                bq(PEAK, 2500.0, 1.0, 2.0 * m)
            }
            "pitch" -> {}
            "robot" -> list.add(RingStage(sr, 55.0, 0.6f + 0.4f * m, chs))
            "distorted" -> {
                list.add(DriveStage(1f + 10f * m, 0.8f))
                bq(LP, 9000.0, q)
            }
            "echo" -> list.add(EchoStage((sr * 0.35).toInt(), 0.3f, 0.25f + 0.5f * m, chs))
            "room" -> list.add(ReverbStage(sr, 0.35, 0.7f, 0.25f, 0.15f + 0.5f * m, chs))
            "plate" -> {
                list.add(ReverbStage(sr, 0.5, 0.75f, 0.1f, 0.15f + 0.5f * m, chs))
                bq(HIGH_SHELF, 5000.0, q, 3.0)
            }
            "hall" -> list.add(ReverbStage(sr, 1.0, 0.82f, 0.3f, 0.15f + 0.5f * m, chs))
            "cathedral" -> list.add(ReverbStage(sr, 1.6, 0.88f, 0.35f, 0.15f + 0.55f * m, chs))
            "stadium" -> {
                list.add(EchoStage((sr * 0.22).toInt(), 0.4f, 0.2f + 0.3f * m, chs))
                list.add(ReverbStage(sr, 2.2, 0.9f, 0.4f, 0.15f + 0.55f * m, chs))
            }
            "lofi" -> {
                bq(HP, 200.0, q)
                bq(LP, 3500.0, q)
                list.add(CrushStage((12 - (6 * m).toInt()).coerceIn(5, 12), 1 + (3 * m).toInt(), chs))
            }
            "radio" -> {
                bq(HP, 400.0, q)
                bq(LP, 3400.0, q)
                list.add(DriveStage(2f, 0.9f))
            }
            "telephone" -> {
                bq(HP, 300.0, q); bq(HP, 300.0, q)
                bq(LP, 3400.0, q); bq(LP, 3400.0, q)
                list.add(GainStage(1.2f))
            }
            "megaphone" -> {
                bq(HP, 500.0, q)
                bq(LP, 3500.0, q)
                list.add(DriveStage(3f + 4f * m, 1.0f))
            }
            "underwater" -> {
                bq(LP, 1200.0 - 800.0 * m, q); bq(LP, 1200.0 - 800.0 * m, q)
                list.add(EchoStage((sr * 0.06).toInt(), 0.35f, 0.3f, chs))
            }
            "vinyl" -> {
                bq(HP, 60.0, q)
                bq(LP, 7000.0, q)
                bq(LOW_SHELF, 150.0, q, 3.0)
                list.add(CrackleStage(0.02f + 0.04f * m))
            }
            "whisper" -> {
                bq(HP, 700.0, q)
                bq(PEAK, 4000.0, 1.0, 5.0)
                list.add(BreathStage(0.4f + 0.6f * m, chs))
            }
            "denoise" -> {
                bq(HP, 80.0, q)
                bq(LP, 9000.0, q)
                list.add(GateStage(0.008f + 0.03f * m, 0.15f, chs))
            }
            "enhance-voice" -> {
                bq(HP, 90.0, q)
                bq(PEAK, 3000.0, 1.0, 2.0 + 4.0 * m)
                bq(LP, 12000.0, q)
                list.add(CompStage(0.25f, 2f + 2f * m, 1.15f, chs))
            }
        }
        return list
    }
}
