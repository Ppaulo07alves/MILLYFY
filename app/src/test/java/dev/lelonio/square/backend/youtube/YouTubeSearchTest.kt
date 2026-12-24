package dev.lelonio.square.backend.youtube

import com.metrolist.innertube.YouTube
import com.metrolist.innertube.models.Artist
import com.metrolist.innertube.models.SongItem
import com.metrolist.innertube.models.YTItem
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.util.concurrent.atomic.AtomicInteger

class YouTubeSearchTest {
    private val song = SongItem(
        id = "abc",
        title = "Creio Que Tu És a Cura",
        artists = listOf(Artist("Gabriela Rocha", null)),
        thumbnail = "",
    )
    private val refused = Result.failure<List<YTItem>>(IllegalStateException("403"))

    @Test
    fun `a refusal is asked again and the song is found`() = runBlocking {
        val asked = AtomicInteger()
        val found = YouTubeSearch(
            filtered = { _, filter ->
                if (filter == YouTube.SearchFilter.FILTER_SONG && asked.incrementAndGet() > 1) Result.success(listOf(song)) else refused
            },
            everything = { refused },
            another = { Result.success(emptyList()) },
            waits = listOf(1L, 1L),
        ).search("creio")
        assertEquals(listOf("abc"), found.songs.map { it.id })
    }

    @Test
    fun `the unfiltered page answers when the song filter is refused`() = runBlocking {
        val found = YouTubeSearch({ _, _ -> refused }, { Result.success(listOf(song)) }, waits = listOf(1L)).search("creio")
        assertEquals(listOf("abc"), found.songs.map { it.id })
    }

    @Test
    fun `everything refused is a failure and not an empty answer`() = runBlocking {
        try {
            YouTubeSearch({ _, _ -> refused }, { refused }, { Result.failure(IllegalStateException("x")) }, listOf(1L)).search("creio")
            fail("should have thrown")
        } catch (e: IllegalStateException) {
            assertEquals("403", e.message)
        }
    }

    @Test
    fun `the other way in answers when both are refused`() = runBlocking {
        val found = YouTubeSearch({ _, _ -> refused }, { refused }, { Result.success(listOf(song)) }, listOf(1L)).search("creio")
        assertEquals(listOf("abc"), found.songs.map { it.id })
    }

    @Test
    fun `nothing found without an error is an empty answer`() = runBlocking {
        val none = Result.success(emptyList<YTItem>())
        assertTrue(YouTubeSearch({ _, _ -> none }, { none }).search("zzz").songs.isEmpty())
    }

    @Test
    fun `never more than two requests at once`() = runBlocking {
        val now = AtomicInteger()
        val most = AtomicInteger()
        suspend fun request(): Result<List<YTItem>> {
            most.accumulateAndGet(now.incrementAndGet(), ::maxOf)
            delay(10)
            now.decrementAndGet()
            return Result.success(listOf(song))
        }
        YouTubeSearch({ _, _ -> request() }, { request() }).search("creio")
        assertEquals(2, most.get())
    }
}
