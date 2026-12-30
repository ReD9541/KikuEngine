package com.personal.kiku

import org.json.JSONArray
import org.json.JSONObject
import kotlinx.coroutines.currentCoroutineContext

/** Someone who worked on a song. [id] is there for its artists, who have a page of their own. */
data class Credit(val name: String, val roles: List<String>, val id: String?)

/** Who made a song, from its tags on your server. Kept on the phone like pages are. */
object Credits {
    suspend fun of(id: String): List<Credit> {
        val key = "credits:$id"; if (currentCoroutineContext()[Pages.Only] != null) return Pages.note(key)?.let { read(JSONObject(it)) } ?: throw Pages.Missing()
        val o = Api.whole(id); val small = JSONObject(); for (k in listOf("People", "ArtistItems", "AlbumArtists")) small.put(k, o.optJSONArray(k) ?: JSONArray())
        Pages.note(key, small.toString()); return read(small)
    }
    /** One line per person with everything they did. The album's artist comes first, then the other artists, then the rest. */
    fun read(o: JSONObject): List<Credit> {
        fun all(k: String) = o.optJSONArray(k)?.let { a -> (0 until a.length()).mapNotNull(a::optJSONObject) }.orEmpty()
        val roles = LinkedHashMap<String, LinkedHashSet<String>>(); val names = HashMap<String, String>(); val ids = HashMap<String, String>()
        fun add(name: String, role: String, id: String? = null) { val n = name.trim(); if (n.isEmpty()) return; val k = n.lowercase(); names.getOrPut(k) { n }; roles.getOrPut(k) { LinkedHashSet() } += role; if (id != null) ids[k] = id }
        val artists = all("ArtistItems"); val main = all("AlbumArtists").map { it.optString("Id") }.filter { m -> artists.any { it.optString("Id") == m } }.ifEmpty { listOfNotNull(artists.firstOrNull()?.optString("Id")) }
        artists.sortedBy { it.optString("Id") !in main }.forEach { add(it.optString("Name"), if (it.optString("Id") in main) "Main Artist" else "Artist", it.optString("Id").ifEmpty { null }) }
        // Some files have all their names in one tag.
        all("People").forEach { p -> val role = p.optString("Type"); if (role != "Artist" && role != "AlbumArtist" && role.isNotEmpty()) p.optString("Name").split(";").forEach { add(it, role) } }
        return roles.map { (k, r) -> Credit(names[k]!!, r.toList(), ids[k]) }
    }
}
