package com.personal.kiku

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ActsTest {
    private val song = Item("s", "Song", "Audio", "A, B", "ar", album = "Album", albumId = "al", imageId = "al", tag = "t", lead = "A")

    @Test fun aSongsAlbumKeepsItsCover() { val a = song.itsAlbum()!!; assertEquals(listOf("al", "Album", "MusicAlbum", "al", "t"), listOf(a.id, a.name, a.type, a.imageId, a.tag)) }
    @Test fun aSongsOwnPictureIsNotItsAlbums() { val a = song.copy(imageId = "s").itsAlbum()!!; assertNull(a.imageId); assertNull(a.tag) }
    @Test fun theArtistIsTheFirstOne() { assertEquals("A", song.itsArtist()?.name); assertNull(Item("ar", "A", "MusicArtist", artistId = "ar").itsArtist()) }
    @Test fun theLineBeingSung() { val l = listOf(LyricLine(1000, "a"), LyricLine(3000, "b"), LyricLine(null, "")); assertEquals(listOf(-1, 0, 1), listOf(0L, 1000L, 9000L).map { sung(l, it) }) }
    @Test fun heartsSaySomethingFitting() = assertEquals(listOf("Added to Liked Songs", "Following A", "Removed from saved"), listOf(Likes.said(song, true), Likes.said(Item("x", "A", "MusicArtist"), true), Likes.said(Item("x", "A", "MusicAlbum"), false)))
}
