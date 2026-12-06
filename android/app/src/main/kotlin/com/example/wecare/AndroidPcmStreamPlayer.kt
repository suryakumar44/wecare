package com.example.wecare

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import java.util.ArrayDeque
import java.util.concurrent.TimeUnit
import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock

/**
 * Low-overhead native Android streaming PCM player backed by a 1-second
 * [AudioTrack] kernel ring buffer and a dedicated [Process.THREAD_PRIORITY_URGENT_AUDIO]
 * writer thread. Eliminates buffer underruns caused by tiny plugin slice sizes,
 * O(N) queue scans, and per-chunk Dart/JNI overhead during long spoken responses.
 */
class AndroidPcmStreamPlayer(
    private val onPlaybackIdle: (() -> Unit)? = null,
) {
    private val lock = ReentrantLock()
    private val dataReady = lock.newCondition()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val queue = ArrayDeque<ByteArray>()

    private var audioTrack: AudioTrack? = null
    private var writerThread: Thread? = null

    private var sampleRate: Int = 24000
    private var channelCount: Int = 1
    private var frameBytes: Int = 2
    private var prebufferBytes: Int = 12000 // 250 ms at 24 kHz mono 16-bit

    private var queuedBytes: Int = 0
    private var carryBuffer = ByteArray(4)
    private var carryLen: Int = 0

    private var isPlaying: Boolean = false
    private var released: Boolean = false
    private var playbackGen: Long = 0L
    private var totalFramesWritten: Long = 0L

    fun init(sampleRate: Int, channelCount: Int) {
        lock.withLock {
            if (audioTrack != null &&
                !released &&
                this.sampleRate == sampleRate &&
                this.channelCount == channelCount
            ) {
                return
            }
        }

        release()

        val safeChannels = if (channelCount == 2) 2 else 1
        val channelConfig = if (safeChannels == 2) {
            AudioFormat.CHANNEL_OUT_STEREO
        } else {
            AudioFormat.CHANNEL_OUT_MONO
        }
        val fBytes = 2 * safeChannels
        val minBuf = AudioTrack.getMinBufferSize(
            sampleRate,
            channelConfig,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        require(minBuf > 0) { "Invalid AudioTrack min buffer size: $minBuf" }

        val bytesPerSecond = sampleRate * fBytes
        val targetBuf = maxOf(minBuf * 8, bytesPerSecond)
        val alignedBuf = ((targetBuf + fBytes - 1) / fBytes) * fBytes

        val track = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build(),
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(sampleRate)
                        .setChannelMask(channelConfig)
                        .build(),
                )
                .setBufferSizeInBytes(alignedBuf)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
        } else {
            @Suppress("DEPRECATION")
            AudioTrack(
                AudioManager.STREAM_MUSIC,
                sampleRate,
                channelConfig,
                AudioFormat.ENCODING_PCM_16BIT,
                alignedBuf,
                AudioTrack.MODE_STREAM,
            )
        }

        check(track.state == AudioTrack.STATE_INITIALIZED) {
            track.release()
            "AudioTrack failed to initialize"
        }

        lock.withLock {
            this.sampleRate = sampleRate
            this.channelCount = safeChannels
            this.frameBytes = fBytes
            this.prebufferBytes = ((bytesPerSecond / 4) / fBytes) * fBytes // 250 ms
            this.audioTrack = track
            this.released = false
            this.isPlaying = false
            this.queuedBytes = 0
            this.carryLen = 0
            this.totalFramesWritten = 0L
            this.queue.clear()

            writerThread = Thread({ writerLoop() }, "WeCarePcmWriter").apply {
                priority = Thread.MAX_PRIORITY
                start()
            }
        }
    }

    fun feed(bytes: ByteArray) {
        if (bytes.isEmpty()) return
        lock.withLock {
            val track = audioTrack ?: return
            if (released) return

            val combinedLen = carryLen + bytes.size
            val alignedLen = (combinedLen / frameBytes) * frameBytes
            val nextCarryLen = combinedLen - alignedLen

            if (alignedLen > 0) {
                val alignedChunk = ByteArray(alignedLen)
                var offset = 0
                if (carryLen > 0) {
                    System.arraycopy(carryBuffer, 0, alignedChunk, 0, carryLen)
                    offset = carryLen
                }
                val takeFromInput = alignedLen - offset
                System.arraycopy(bytes, 0, alignedChunk, offset, takeFromInput)
                if (nextCarryLen > 0) {
                    System.arraycopy(bytes, takeFromInput, carryBuffer, 0, nextCarryLen)
                }
                carryLen = nextCarryLen
                queue.addLast(alignedChunk)
                queuedBytes += alignedChunk.size
            } else {
                System.arraycopy(bytes, 0, carryBuffer, carryLen, bytes.size)
                carryLen = combinedLen
            }

            if (!isPlaying && queuedBytes >= prebufferBytes) {
                startTrackLocked(track)
            } else if (isPlaying) {
                dataReady.signalAll()
            }
        }
    }

    fun flush() {
        lock.withLock {
            val track = audioTrack ?: return
            if (released) return
            if (!isPlaying && queuedBytes > 0) {
                startTrackLocked(track)
            } else {
                dataReady.signalAll()
            }
        }
    }

    fun interrupt() {
        val trackToReset: AudioTrack?
        lock.withLock {
            playbackGen++
            isPlaying = false
            queue.clear()
            queuedBytes = 0
            carryLen = 0
            totalFramesWritten = 0L
            trackToReset = audioTrack
            dataReady.signalAll()
        }
        pauseAndFlushQuietly(trackToReset)
    }

    fun release() {
        val threadToJoin: Thread?
        val trackToRelease: AudioTrack?
        lock.withLock {
            released = true
            playbackGen++
            isPlaying = false
            queue.clear()
            queuedBytes = 0
            carryLen = 0
            totalFramesWritten = 0L
            threadToJoin = writerThread
            writerThread = null
            trackToRelease = audioTrack
            dataReady.signalAll()
        }

        pauseAndFlushQuietly(trackToRelease)
        try {
            threadToJoin?.join(500)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }

        lock.withLock {
            try {
                audioTrack?.stop()
            } catch (_: IllegalStateException) {
            }
            try {
                audioTrack?.release()
            } catch (_: Exception) {
            }
            audioTrack = null
        }
    }

    private fun startTrackLocked(track: AudioTrack) {
        try {
            if (track.playState != AudioTrack.PLAYSTATE_PLAYING) {
                track.play()
            }
            isPlaying = true
            dataReady.signalAll()
        } catch (_: IllegalStateException) {
        }
    }

    private fun pauseAndFlushQuietly(track: AudioTrack?) {
        if (track == null) return
        try {
            if (track.playState == AudioTrack.PLAYSTATE_PLAYING) {
                track.pause()
            }
            track.flush()
        } catch (_: IllegalStateException) {
        }
    }

    private fun writerLoop() {
        try {
            Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
        } catch (_: Exception) {
        }

        val scratch = ByteArray(8192)
        var lastHeadPos = 0L
        var lastHeadMoveMs = SystemClock.elapsedRealtime()

        while (true) {
            var track: AudioTrack? = null
            var bytesToWrite = 0
            var activeGen = 0L
            var becameIdle = false

            lock.withLock {
                while (!released && (!isPlaying || queue.isEmpty())) {
                    if (isPlaying && queue.isEmpty()) {
                        val currentTrack = audioTrack
                        if (currentTrack == null) {
                            isPlaying = false
                            totalFramesWritten = 0L
                            break
                        }

                        val headPos = try {
                            currentTrack.playbackHeadPosition.toLong() and 0xFFFFFFFFL
                        } catch (_: Exception) {
                            totalFramesWritten
                        }

                        val nowMs = SystemClock.elapsedRealtime()
                        if (headPos != lastHeadPos) {
                            lastHeadPos = headPos
                            lastHeadMoveMs = nowMs
                        }

                        val finishedAllFrames = totalFramesWritten == 0L || headPos >= totalFramesWritten
                        val stalledOut = (nowMs - lastHeadMoveMs) >= 450L
                        if (finishedAllFrames || stalledOut) {
                            pauseAndFlushQuietly(currentTrack)
                            isPlaying = false
                            totalFramesWritten = 0L
                            lastHeadPos = 0L
                            becameIdle = true
                            break
                        }

                        dataReady.await(40, TimeUnit.MILLISECONDS)
                    } else {
                        lastHeadPos = 0L
                        lastHeadMoveMs = SystemClock.elapsedRealtime()
                        dataReady.await()
                    }
                }

                if (released) return

                if (!becameIdle && isPlaying && queue.isNotEmpty()) {
                    track = audioTrack
                    activeGen = playbackGen
                    bytesToWrite = pullFromQueueLocked(scratch)
                }
            }

            if (becameIdle) {
                onPlaybackIdle?.let { callback ->
                    mainHandler.post { callback() }
                }
                continue
            }

            val currentTrack = track ?: continue
            if (bytesToWrite <= 0) continue

            var writtenTotal = 0
            while (writtenTotal < bytesToWrite) {
                val res = try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        currentTrack.write(
                            scratch,
                            writtenTotal,
                            bytesToWrite - writtenTotal,
                            AudioTrack.WRITE_BLOCKING,
                        )
                    } else {
                        currentTrack.write(scratch, writtenTotal, bytesToWrite - writtenTotal)
                    }
                } catch (_: Exception) {
                    -1
                }

                if (res <= 0) break
                writtenTotal += res

                val aborted = lock.withLock { released || playbackGen != activeGen }
                if (aborted) break
            }

            if (writtenTotal > 0) {
                lock.withLock {
                    if (!released && playbackGen == activeGen) {
                        totalFramesWritten += (writtenTotal / frameBytes).toLong()
                        lastHeadMoveMs = SystemClock.elapsedRealtime()
                    }
                }
            }
        }
    }

    private fun pullFromQueueLocked(dest: ByteArray): Int {
        var filled = 0
        val maxAligned = (dest.size / frameBytes) * frameBytes
        while (filled < maxAligned && queue.isNotEmpty()) {
            val head = queue.first()
            val spaceLeft = maxAligned - filled
            if (head.size <= spaceLeft) {
                System.arraycopy(head, 0, dest, filled, head.size)
                filled += head.size
                queue.removeFirst()
                queuedBytes -= head.size
            } else {
                val take = (spaceLeft / frameBytes) * frameBytes
                if (take <= 0) break
                System.arraycopy(head, 0, dest, filled, take)
                val remaining = ByteArray(head.size - take)
                System.arraycopy(head, take, remaining, 0, remaining.size)
                queue.removeFirst()
                queue.addFirst(remaining)
                filled += take
                queuedBytes -= take
                break
            }
        }
        return filled
    }
}
