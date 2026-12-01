package com.psyche.ryan.voice

import android.media.AudioFormat
import android.speech.tts.SynthesisCallback
import android.speech.tts.SynthesisRequest
import android.speech.tts.TextToSpeech
import android.speech.tts.TextToSpeechService
import android.speech.tts.Voice
import android.util.Log
import androidx.annotation.Keep
import com.k2fsa.sherpa.onnx.GenerationConfig
import com.k2fsa.sherpa.onnx.OfflineTts
import com.k2fsa.sherpa.onnx.OfflineTtsConfig
import com.k2fsa.sherpa.onnx.OfflineTtsModelConfig
import com.k2fsa.sherpa.onnx.OfflineTtsZipVoiceModelConfig
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.roundToInt

class RyanSpeechService : TextToSpeechService() {
    private val version = AtomicInteger()
    private val lifecycle = Any()
    private var synthesizing = false
    private var destroyed = false
    private var engine: OfflineTts? = null
    private val references = mutableMapOf<String, FloatArray>()

    private fun referenceFor(profile: Profile): FloatArray = references.getOrPut(profile.id) {
        val bytes = assets.open("$ASSETS/reference-${profile.id}.pcm").use { it.readBytes() }
        val pcm = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        FloatArray(pcm.remaining()) { pcm.get() / 32768f }
    }

    @Deprecated("Required by TextToSpeechService")
    override fun onGetLanguage(): Array<String> = arrayOf("zho", "CHN", "")

    override fun onIsLanguageAvailable(lang: String, country: String, variant: String): Int =
        if (voiceFor(lang) == null) TextToSpeech.LANG_NOT_SUPPORTED else TextToSpeech.LANG_AVAILABLE

    override fun onLoadLanguage(lang: String, country: String, variant: String): Int =
        onIsLanguageAvailable(lang, country, variant)

    override fun onGetVoices(): List<Voice> = VOICES

    override fun onGetDefaultVoiceNameFor(lang: String, country: String, variant: String): String? =
        voiceFor(lang)?.name

    override fun onIsValidVoiceName(voiceName: String): Int =
        if (VOICES.any { it.name == voiceName }) TextToSpeech.SUCCESS else TextToSpeech.ERROR

    override fun onLoadVoice(voiceName: String): Int = onIsValidVoiceName(voiceName)

    override fun onStop() {
        version.incrementAndGet()
    }

    override fun onSynthesizeText(request: SynthesisRequest, callback: SynthesisCallback) {
        val requestVersion = version.get()
        synchronized(lifecycle) {
            if (destroyed) {
                callback.error()
                callback.done()
                return
            }
            synthesizing = true
        }
        try {
            val profile = PROFILES.firstOrNull { request.voiceName?.startsWith("${it.id}-") == true }
                ?: PROFILES.first()
            val tts = engine ?: createEngine().also { engine = it }
            if (version.get() != requestVersion) return

            val output = ByteArray(callback.maxBufferSize / 2 * 2)
            var playbackStarted = false
            fun send(samples: FloatArray): Boolean {
                if (samples.isEmpty()) return true
                if (version.get() != requestVersion) return false
                if (!playbackStarted) {
                    playbackStarted = callback.start(
                        tts.sampleRate(), AudioFormat.ENCODING_PCM_16BIT, 1,
                    ) == TextToSpeech.SUCCESS
                    if (!playbackStarted) return false
                }
                var offset = 0
                while (offset < samples.size) {
                    if (version.get() != requestVersion) return false
                    val count = minOf(output.size / 2, samples.size - offset)
                    for (i in 0 until count) {
                        val sample = (samples[offset + i] * 32768).roundToInt().coerceIn(-32768, 32767)
                        output[i * 2] = sample.toByte()
                        output[i * 2 + 1] = (sample shr 8).toByte()
                    }
                    if (callback.audioAvailable(output, 0, count * 2) != TextToSpeech.SUCCESS) return false
                    offset += count
                }
                return true
            }
            if (output.isEmpty()) {
                callback.error()
                return
            }

            var streamed = false
            var accepted = true
            val audio = tts.generateWithConfigAndCallback(
                request.charSequenceText.toString(),
                GenerationConfig(
                    speed = (request.speechRate / 100f * profile.speed).coerceIn(0.35f, 2f),
                    referenceAudio = referenceFor(profile),
                    referenceSampleRate = 22050,
                    referenceText = REFERENCE_TEXT,
                    numSteps = 4,
                ),
                PcmCallback { samples ->
                    streamed = streamed || samples.isNotEmpty()
                    accepted = accepted && send(samples)
                    accepted
                },
            )
            if (version.get() != requestVersion) return
            if (!accepted || (!streamed && (audio.samples.isEmpty() || !send(audio.samples)))) {
                callback.error()
            }
        } catch (error: Exception) {
            Log.e(TAG, "Offline voice synthesis failed", error)
            if (version.get() == requestVersion) callback.error()
        } catch (error: LinkageError) {
            Log.e(TAG, "Offline voice engine unavailable", error)
            if (version.get() == requestVersion) callback.error()
        } finally {
            synchronized(lifecycle) {
                synthesizing = false
                if (destroyed) releaseEngine()
            }
            callback.done()
        }
    }

    override fun onDestroy() {
        synchronized(lifecycle) {
            destroyed = true
            onStop()
            if (!synthesizing) releaseEngine()
        }
        super.onDestroy()
    }

    private fun releaseEngine() {
        engine?.release()
        engine = null
    }

    // Open large ONNX files through the filesystem loader. The asset loader
    // reads an entire compressed model into a buffer before creating its session.
    private fun modelPath(name: String): String {
        val directory = File(codeCacheDir, "ryan-zipvoice-int8")
        check(directory.isDirectory || directory.mkdirs()) { "Could not create voice cache" }
        val target = File(directory, name)
        if (target.isFile && target.length() > 0) return target.absolutePath
        val pending = File(directory, "$name.partial")
        try {
            assets.open("$ASSETS/$name").use { input ->
                pending.outputStream().use { output -> input.copyTo(output) }
            }
            check(pending.length() > 0 && pending.renameTo(target)) { "Could not prepare $name" }
            return target.absolutePath
        } finally {
            pending.delete()
        }
    }

    private fun createEngine() = OfflineTts(
        config = OfflineTtsConfig(
            model = OfflineTtsModelConfig(
                zipvoice = OfflineTtsZipVoiceModelConfig(
                    tokens = modelPath("tokens.txt"),
                    encoder = modelPath("encoder.int8.onnx"),
                    decoder = modelPath("decoder.int8.onnx"),
                    vocoder = modelPath("vocos_24khz.onnx"),
                    lexicon = listOf(modelPath("lexicon.txt"), modelPath("lexicon-en-us.txt"))
                        .joinToString(","),
                ),
                numThreads = 2,
            ),
        ),
    )

    private fun voiceFor(lang: String): Voice? = when (lang) {
        "zh", "zho", "chi" -> VOICES[0]
        "en", "eng" -> VOICES[1]
        else -> null
    }

    // Sherpa JNI looks up invoke(float[]): Integer on the concrete callback.
    // A Kotlin lambda only guarantees the erased invoke(Object) bridge.
    @Keep
    private class PcmCallback(private val send: (FloatArray) -> Boolean) : (FloatArray) -> Int {
        override fun invoke(samples: FloatArray): Int = if (send(samples)) 1 else 0
    }

    private data class Profile(val id: String, val speed: Float)

    private companion object {
        const val TAG = "RyanSpeechService"
        const val ASSETS = "voices"
        const val REFERENCE_TEXT = "Hello, I can read a message aloud for you. Let us begin."
        val PROFILES = listOf("male", "female").flatMap { group ->
            listOf(.86f, .8f, .83f, .74f, .65f).mapIndexed { index, speed ->
                Profile("$group${index + 1}", speed)
            }
        }
        val VOICES = PROFILES.flatMap { profile ->
            listOf(
                "${profile.id}-zh" to Locale.SIMPLIFIED_CHINESE,
                "${profile.id}-en" to Locale.US,
            ).map { (name, locale) ->
                Voice(name, locale, Voice.QUALITY_HIGH, Voice.LATENCY_HIGH, false, emptySet())
            }
        }
    }
}
