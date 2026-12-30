package com.personal.kiku

import okhttp3.Request
import org.junit.Assert.*
import org.junit.Test
import java.net.ServerSocket
import kotlin.concurrent.thread

/** A server that sends empty or half pictures first: only whole ones may come through. */
class PictureTest {
    private val jpg = byteArrayOf(-1, 0xD8.toByte()) + ByteArray(5000) { 7 } + byteArrayOf(-1, 0xD9.toByte())
    private val png = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 13, 10, 26, 10) + ByteArray(5000) { 7 } + "IEND".toByteArray() + ByteArray(4)
    private val half = jpg.copyOf(2500)

    /** Each answer is the bytes and the length it claims. Gives back the picture (null = failed) and how often it was asked for. */
    private fun ask(vararg answers: Pair<ByteArray, Int>, path: String = "/Items/x/Images/Primary"): Pair<ByteArray?, Int> {
        var n = 0; val s = ServerSocket(0)
        thread(isDaemon = true) { runCatching { while (true) s.accept().use { c ->
            val r = c.getInputStream().bufferedReader(); while (!r.readLine().isNullOrEmpty()) Unit
            val (b, l) = answers[minOf(n++, answers.size - 1)]
            c.getOutputStream().run { write("HTTP/1.1 200 OK\r\nContent-Type: image/jpeg\r\nContent-Length: $l\r\nConnection: close\r\n\r\n".toByteArray()); write(b); flush() }
        } } }
        val got = runCatching { Api.http.newCall(Request.Builder().url("http://127.0.0.1:${s.localPort}$path").build()).execute().use { it.body!!.bytes() } }.getOrNull()
        s.close(); return got to n
    }
    private fun full(b: ByteArray) = b to b.size

    @Test fun wholePicturesComeAtOnce() { for (p in listOf(jpg, png)) ask(full(p)).let { assertArrayEquals(p, it.first); assertEquals(1, it.second) } }
    @Test fun emptyIsAskedAgain() = ask(full(ByteArray(0)), full(ByteArray(0)), full(jpg)).let { assertArrayEquals(jpg, it.first); assertEquals(3, it.second) }
    @Test fun halfIsAskedAgain() = ask(full(half), full(half), full(jpg)).let { assertArrayEquals(jpg, it.first); assertEquals(3, it.second) }
    @Test fun cutOffIsAskedAgain() = ask(half to jpg.size, full(jpg)).let { assertArrayEquals(jpg, it.first) }
    @Test fun neverWholeFails() = ask(full(ByteArray(0))).let { assertNull(it.first); assertEquals(4, it.second) }
    @Test fun otherRequestsAreLeftAlone() = ask(full(half), path = "/Items/x/Lyrics").let { assertArrayEquals(half, it.first); assertEquals(1, it.second) }
}
