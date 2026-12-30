package com.personal.kiku

import android.content.Context
import coil.imageLoader
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.security.MessageDigest
import kotlin.coroutines.AbstractCoroutineContextElement
import kotlin.coroutines.CoroutineContext

/** Answers the server gave before, kept on the phone so a page you've already seen opens at once while a fresh copy loads. */
object Pages {
    /** Work run with this reads only what is kept here and never asks the server. */
    class Only : AbstractCoroutineContextElement(Only) { companion object Key : CoroutineContext.Key<Only> }
    class Missing : Exception("Not kept on this phone")

    private lateinit var dir: File
    private lateinit var app: Context
    private const val MOST = 60_000_000L
    private val ready = object : LinkedHashMap<String, List<Item>>(64, .75f, true) { override fun removeEldestEntry(e: MutableMap.MutableEntry<String, List<Item>>) = size > 80 }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    fun init(c: Context) {
        app = c; dir = File(c.cacheDir, "pages").apply { mkdirs() }
        scope.launch(Dispatchers.IO) { val all = dir.listFiles().orEmpty().sortedByDescending { it.lastModified() }; var sum = 0L; all.forEach { sum += it.length(); if (sum > MOST) it.delete() } }
    }
    private fun key(path: String) = Store.userId + path
    private fun file(key: String) = File(dir, MessageDigest.getInstance("SHA-1").digest(key.toByteArray()).joinToString("") { "%02x".format(it) })
    private fun held(key: String) = synchronized(ready) { ready[key] }

    suspend fun read(path: String): List<Item> {
        val k = key(path); held(k)?.let { return it }
        return withContext(Dispatchers.IO) { runCatching { Api.parse(file(k).readText()) }.getOrNull() }?.also { synchronized(ready) { ready[k] = it } } ?: throw Missing()
    }
    suspend fun keep(path: String, text: String, items: List<Item>) {
        val k = key(path); val same = held(k) == items; synchronized(ready) { ready[k] = items }
        withContext(Dispatchers.IO) { runCatching { val f = file(k); if (same && f.exists()) f.setLastModified(System.currentTimeMillis()) else { val t = File.createTempFile("new", null, dir); t.writeText(text); t.renameTo(f) } } }
    }
    /** Small texts, such as lyrics and artists' stories, kept next to the pages. */
    suspend fun note(k: String): String? = withContext(Dispatchers.IO) { runCatching { file(k).takeIf { it.exists() }?.readText() }.getOrNull() }
    suspend fun note(k: String, text: String) { withContext(Dispatchers.IO) { runCatching { val t = File.createTempFile("new", null, dir); t.writeText(text); t.renameTo(file(k)) } } }
    /** What is kept for [block], or the server's answer when nothing is. For small extras that hardly ever change. */
    suspend fun <T> keptOr(block: suspend () -> T): T = try { withContext(Only()) { block() } } catch (_: Missing) { block() }

    suspend fun bytes() = withContext(Dispatchers.IO) { dir.listFiles().orEmpty().sumOf { it.length() } + (app.imageLoader.diskCache?.size ?: 0) }
    suspend fun clear() { ahead?.cancel(); fetched.clear(); synchronized(ready) { ready.clear() }; app.imageLoader.memoryCache?.clear(); withContext(Dispatchers.IO) { dir.listFiles()?.forEach { it.delete() }; app.imageLoader.diskCache?.clear() } }

    private var ahead: Job? = null; private val fetched = HashSet<String>()
    /** Quietly fetches the pages you're most likely to open next. Only on Wi-Fi. */
    fun ahead(items: List<Item>) {
        ahead?.cancel(); ahead = scope.launch {
            delay(1200)
            for (i in items) { if (Net.metered) return@launch; if (i.type == "Mix" || i.type == "Saved" || !fetched.add(i.id)) continue; if (runCatching { detail(i) }.isFailure) fetched.remove(i.id) }
            if (!Net.metered && fetched.add("artists")) runCatching { Api.artists(null, ARTISTS) }
        }
    }
}
