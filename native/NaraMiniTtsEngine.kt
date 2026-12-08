package com.dramaflow.aistudio

import ai.onnxruntime.OnnxJavaType
import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.LongBuffer
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Nara Mini v1 (Kokoro-based Burmese TTS, (c) Nara contributors, Apache-2.0) on the phone with onnxruntime-android.
 * Text -> phoneme tokens is done in Dart (lib/core/nara/nara_frontend.dart); this runs encoder + decoder and writes a 24 kHz mono WAV.
 * The flow follows third_party/nara-mini-v1/synthesize.py: encoder(tokens [1,N+2], style [1,256]) -> durations, prosody, text;
 * prosody and text are repeated by durations along time; decoder(prosody, text, style) -> samples; pieces are joined by 4800 zeros.
 * The model files come from the user's download (never from the APK). Channel: com.dramaflow.ai/nara_tts.
 */
class NaraMiniTtsEngine(private val context: Context) {
    private val exec = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val env: OrtEnvironment by lazy { OrtEnvironment.getEnvironment() }

    private class Loaded(val encoder: OrtSession, val decoder: OrtSession, val styles: Array<FloatArray>, val sampleRate: Int) {
        fun close() {
            try { encoder.close() } catch (e: Exception) {}
            try { decoder.close() } catch (e: Exception) {}
        }
    }

    /** Two voices stay loaded (dual-voice banter alternates between them); the least recently used one is freed. */
    private val cache = object : LinkedHashMap<String, Loaded>(4, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Loaded>?): Boolean {
            if (size > 2) {
                eldest?.value?.close()
                return true
            }
            return false
        }
    }

    fun handle(method: String, args: Map<*, *>?, result: MethodChannel.Result): Boolean {
        when (method) {
            "synthesizeToWav" -> {
                val a = args ?: return fail(result, "bad_args", "arguments မပါပါ")
                val modelDir = a["modelDir"] as? String ?: ""
                val outputPath = a["outputPath"] as? String ?: ""
                val speed = (a["speed"] as? Number)?.toFloat() ?: 1f
                val tokens = (a["tokens"] as? List<*>)?.map { piece -> (piece as List<*>).map { (it as Number).toInt() }.toIntArray() }
                val styleIdx = (a["styleIndexes"] as? List<*>)?.map { (it as Number).toInt() }
                if (modelDir.isEmpty() || outputPath.isEmpty() || tokens == null || styleIdx == null || tokens.isEmpty() || tokens.size != styleIdx.size) {
                    return fail(result, "bad_args", "Nara request မပြည့်စုံပါ")
                }
                if (!inside(File(modelDir), File(context.filesDir, "models")) || !inside(File(outputPath), context.filesDir)) {
                    return fail(result, "bad_path", "ဖိုင်လမ်းကြောင်း မမှန်ပါ")
                }
                exec.execute {
                    try {
                        val r = synthesize(File(modelDir), tokens, styleIdx, speed.coerceIn(0.5f, 2f), File(outputPath))
                        main.post { result.success(r) }
                    } catch (e: Throwable) {
                        val msg = if (e is OutOfMemoryError) "ဖုန်း memory မလုံလောက်ပါ" else (e.message ?: e.javaClass.simpleName)
                        if (e is OutOfMemoryError) dropAll()
                        main.post { result.error("nara_failed", msg, null) }
                    }
                }
            }
            "sha256" -> {
                val path = (args?.get("path") as? String) ?: return fail(result, "bad_args", "path မပါပါ")
                exec.execute {
                    try {
                        val md = MessageDigest.getInstance("SHA-256")
                        File(path).inputStream().use { s ->
                            val buf = ByteArray(1 shl 16)
                            while (true) {
                                val n = s.read(buf)
                                if (n < 0) break
                                md.update(buf, 0, n)
                            }
                        }
                        val hex = md.digest().joinToString("") { "%02x".format(it) }
                        main.post { result.success(hex) }
                    } catch (e: Exception) {
                        main.post { result.error("sha_failed", e.message ?: "hash မတွက်နိုင်ပါ", null) }
                    }
                }
            }
            "release" -> {
                exec.execute {
                    dropAll()
                    main.post { result.success(true) }
                }
            }
            else -> return false
        }
        return true
    }

    private fun fail(result: MethodChannel.Result, code: String, msg: String): Boolean {
        result.error(code, msg, null)
        return true
    }

    private fun inside(f: File, root: File): Boolean = f.canonicalPath.startsWith(root.canonicalPath + File.separator)

    private fun dropAll() {
        synchronized(cache) {
            cache.values.forEach { it.close() }
            cache.clear()
        }
    }

    private fun load(dir: File): Loaded {
        synchronized(cache) {
            cache[dir.canonicalPath]?.let { return it }
        }
        val meta = JSONObject(File(dir, "voice.json").readText(Charsets.UTF_8))
        val rows = meta.getJSONArray("styles")
        val styles = Array(rows.length()) { i ->
            val row = rows.getJSONArray(i)
            FloatArray(row.length()) { j -> row.getDouble(j).toFloat() }
        }
        val threads = Runtime.getRuntime().availableProcessors().coerceIn(1, 4)
        val (enc, dec) = OrtSession.SessionOptions().use { o ->
            o.setIntraOpNumThreads(threads)
            o.setInterOpNumThreads(1)
            val e = env.createSession(File(dir, "encoder.onnx").absolutePath, o)
            val d = try {
                env.createSession(File(dir, "decoder.onnx").absolutePath, o)
            } catch (x: Throwable) {
                e.close()
                throw x
            }
            Pair(e, d)
        }
        val l = Loaded(enc, dec, styles, meta.optInt("sample_rate", 24000))
        synchronized(cache) { cache[dir.canonicalPath] = l }
        return l
    }

    private fun synthesize(dir: File, pieces: List<IntArray>, styleIdx: List<Int>, speed: Float, out: File): Map<String, Any> {
        val v = load(dir)
        val parts = ArrayList<FloatArray>()
        for ((k, toks) in pieces.withIndex()) {
            if (toks.isEmpty() || toks.size > 508) throw IllegalArgumentException("passage ရဲ့ phoneme အရေအတွက် မမှန်ပါ (${toks.size})")
            val idx = styleIdx[k]
            if (idx < 0 || idx >= v.styles.size) throw IllegalArgumentException("style index မမှန်ပါ")
            if (parts.isNotEmpty()) parts.add(FloatArray(4800))
            parts.add(runPiece(v, toks, v.styles[idx], speed))
        }
        val total = parts.sumOf { it.size }
        out.parentFile?.mkdirs()
        val tmp = File(out.parentFile, out.name + ".tmp")
        FileOutputStream(tmp).use { fos ->
            val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
            val dataBytes = total * 2
            header.put("RIFF".toByteArray()).putInt(36 + dataBytes).put("WAVE".toByteArray())
            header.put("fmt ".toByteArray()).putInt(16).putShort(1).putShort(1)
            header.putInt(v.sampleRate).putInt(v.sampleRate * 2).putShort(2).putShort(16)
            header.put("data".toByteArray()).putInt(dataBytes)
            fos.write(header.array())
            val buf = ByteBuffer.allocate(1 shl 16).order(ByteOrder.LITTLE_ENDIAN)
            for (p in parts) {
                for (s in p) {
                    if (buf.remaining() < 2) {
                        fos.write(buf.array(), 0, buf.position())
                        buf.clear()
                    }
                    val c = if (s > 1f) 1f else if (s < -1f) -1f else s
                    buf.putShort((c * 32767f).toInt().toShort())
                }
            }
            fos.write(buf.array(), 0, buf.position())
        }
        if (out.exists()) out.delete()
        if (!tmp.renameTo(out)) throw IllegalStateException("WAV ဖိုင် မသိမ်းနိုင်ပါ")
        return hashMapOf("path" to out.absolutePath, "durationMs" to (total * 1000L / v.sampleRate), "sizeBytes" to out.length())
    }

    private fun runPiece(v: Loaded, tokens: IntArray, style: FloatArray, speed: Float): FloatArray {
        val n = tokens.size + 2
        val ids = LongArray(n)
        for (i in tokens.indices) ids[i + 1] = tokens[i].toLong()
        val encIn = v.encoder.inputNames.toList()
        val decIn = v.decoder.inputNames.toList()
        val tokT = OnnxTensor.createTensor(env, LongBuffer.wrap(ids), longArrayOf(1, n.toLong()))
        val styT = OnnxTensor.createTensor(env, FloatBuffer.wrap(style), longArrayOf(1, style.size.toLong()))
        try {
            val er = v.encoder.run(mapOf(pick(encIn, "tokens", 0) to tokT, pick(encIn, "style", 1) to styT))
            val (pro, txt, t) = try {
                val raw = durationsOf(out(er, "durations", 0))
                if (raw.size != n) throw IllegalStateException("durations ပမာဏ မကိုက်ပါ (${raw.size} / $n)")
                val dur = IntArray(n) { i -> if (speed == 1f) raw[i] else Math.round(raw[i] / speed) }
                var sum = 0L
                for (d in dur) {
                    if (d < 1) throw IllegalStateException("Invalid predicted duration")
                    sum += d
                }
                if (sum < 1 || sum > 20000) throw IllegalStateException("Invalid predicted duration")
                val tt = sum.toInt()
                Triple(expand(out(er, "prosody", 1), n, dur, tt), expand(out(er, "text", 2), n, dur, tt), tt)
            } finally {
                er.close()
            }
            val pT = OnnxTensor.createTensor(env, FloatBuffer.wrap(pro), longArrayOf(1, (pro.size / t).toLong(), t.toLong()))
            val xT = OnnxTensor.createTensor(env, FloatBuffer.wrap(txt), longArrayOf(1, (txt.size / t).toLong(), t.toLong()))
            try {
                val dr = v.decoder.run(mapOf(pick(decIn, "prosody", 0) to pT, pick(decIn, "text", 1) to xT, pick(decIn, "style", 2) to styT))
                try {
                    val fb = (dr.get(0) as OnnxTensor).floatBuffer
                    val samples = FloatArray(fb.remaining())
                    fb.get(samples)
                    if (samples.size < 2400) throw IllegalStateException("The model produced invalid audio")
                    for (x in samples) if (x.isNaN() || x.isInfinite()) throw IllegalStateException("The model produced invalid audio")
                    return samples
                } finally {
                    dr.close()
                }
            } finally {
                pT.close()
                xT.close()
            }
        } finally {
            tokT.close()
            styT.close()
        }
    }

    /** Input name from the real model if it differs from synthesize.py's, else by position. */
    private fun pick(names: List<String>, wanted: String, index: Int): String =
        if (names.contains(wanted)) wanted else names.getOrElse(index) { wanted }

    private fun out(r: OrtSession.Result, name: String, index: Int): OnnxTensor {
        val byName = r.get(name)
        return (if (byName.isPresent) byName.get() else r.get(index)) as OnnxTensor
    }

    private fun durationsOf(t: OnnxTensor): IntArray = when (t.info.type) {
        OnnxJavaType.INT64 -> t.longBuffer.let { b -> IntArray(b.remaining()) { b.get(it).toInt() } }
        OnnxJavaType.INT32 -> t.intBuffer.let { b -> IntArray(b.remaining()) { b.get(it) } }
        OnnxJavaType.FLOAT -> t.floatBuffer.let { b -> IntArray(b.remaining()) { Math.round(b.get(it)) } }
        OnnxJavaType.DOUBLE -> t.doubleBuffer.let { b -> IntArray(b.remaining()) { Math.round(b.get(it)).toInt() } }
        else -> throw IllegalStateException("durations type မသိပါ: ${t.info.type}")
    }

    /** np.repeat(x, durations, axis=2) for x shaped [1, C, N] -> flat [C * T]. */
    private fun expand(t: OnnxTensor, n: Int, dur: IntArray, total: Int): FloatArray {
        val src = t.floatBuffer
        val c = src.remaining() / n
        if (c * n != src.remaining()) throw IllegalStateException("tensor ပုံသဏ္ဍာန် မကိုက်ပါ")
        val o = FloatArray(c * total)
        for (ch in 0 until c) {
            var pos = ch * total
            val base = ch * n
            for (j in 0 until n) {
                val x = src.get(base + j)
                for (r in 0 until dur[j]) o[pos++] = x
            }
        }
        return o
    }
}
