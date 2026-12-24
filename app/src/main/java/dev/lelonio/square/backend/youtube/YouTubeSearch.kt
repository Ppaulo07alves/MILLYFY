package dev.lelonio.square.backend.youtube

import com.metrolist.innertube.YouTube
import com.metrolist.innertube.models.AlbumItem
import com.metrolist.innertube.models.Artist
import com.metrolist.innertube.models.ArtistItem
import com.metrolist.innertube.models.EpisodeItem
import com.metrolist.innertube.models.PlaylistItem
import com.metrolist.innertube.models.PodcastItem
import com.metrolist.innertube.models.SongItem
import com.metrolist.innertube.models.YTItem
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.search.SearchInfo
import org.schabi.newpipe.extractor.services.youtube.linkHandler.YoutubeSearchQueryHandlerFactory
import org.schabi.newpipe.extractor.stream.StreamInfoItem

/**
 * A search of YouTube Music that does not get itself refused.
 *
 * It used to be seven requests at once for every pause in the typing, and
 * YouTube answers a burst like that with a refusal. Each refusal was read as
 * "nothing of this kind", so the page said that a song everybody knows does
 * not exist. This asks for less, two requests at a time, asks again when
 * refused, and fails out loud when nothing at all came back.
 */
class YouTubeSearch(
    private val filtered: suspend (String, YouTube.SearchFilter) -> Result<List<YTItem>> = { query, filter ->
        YouTube.search(query, filter).map { it.items }
    },
    /** The page with no filter: a few rows of every kind in one answer. */
    private val everything: suspend (String) -> Result<List<YTItem>> = { query ->
        YouTube.searchSummary(query).map { page -> page.summaries.flatMap { it.items } }
    },
    /** Another way in, for when both of those are refused; see [throughNewPipe]. */
    private val another: suspend (String) -> Result<List<SongItem>> = ::throughNewPipe,
    private val waits: List<Long> = listOf(700L, 1_800L),
) {
    class Found(
        val songs: List<SongItem>,
        val videos: List<SongItem>,
        val albums: List<AlbumItem>,
        val artists: List<ArtistItem>,
        val playlists: List<PlaylistItem>,
        val podcasts: List<PodcastItem>,
        val episodes: List<EpisodeItem>,
    )

    suspend fun search(query: String): Found = coroutineScope {
        // Two requests at a time, never more. First the two that matter:
        // either is enough to answer with.
        val songs = async { patiently { filtered(query, YouTube.SearchFilter.FILTER_SONG) } }
        val mixed = async { patiently { everything(query) } }
        val first = listOf(songs.await(), mixed.await())
        if (first.all { it.isFailure }) {
            val found = another(query).getOrDefault(emptyList())
            if (found.isEmpty()) throw first.first().exceptionOrNull()!!
            return@coroutineScope Found(found, emptyList(), emptyList(), emptyList(), emptyList(), emptyList(), emptyList())
        }

        val videos = async { filtered(query, YouTube.SearchFilter.FILTER_VIDEO) }
        val albums = async { filtered(query, YouTube.SearchFilter.FILTER_ALBUM) }
        val items = (first + videos.await() + albums.await()).map { it.getOrDefault(emptyList()) }

        val (ofSongs, ofAll, ofVideos, ofAlbums) = items
        val loose = ofAll.filterIsInstance<SongItem>().filterNot { it.isEpisode }
        Found(
            songs = (ofSongs.filterIsInstance<SongItem>() + loose.filterNot { it.isVideoSong }).distinctBy { it.id },
            videos = (ofVideos.filterIsInstance<SongItem>() + loose.filter { it.isVideoSong }).distinctBy { it.id },
            albums = (ofAlbums + ofAll).filterIsInstance<AlbumItem>().distinctBy { it.id },
            artists = ofAll.filterIsInstance<ArtistItem>().filterNot { it.isProfile },
            playlists = ofAll.filterIsInstance<PlaylistItem>(),
            podcasts = ofAll.filterIsInstance<PodcastItem>(),
            episodes = ofAll.filterIsInstance<EpisodeItem>(),
        )
    }

    /** Asked again, after a moment, when the answer was a refusal or a dropped line. */
    private suspend fun patiently(request: suspend () -> Result<List<YTItem>>): Result<List<YTItem>> {
        var answer = request()
        for (wait in waits) {
            val error = answer.exceptionOrNull() ?: return answer
            // The listener typed another letter: not a failure to insist on.
            if (error is CancellationException) throw error
            delay(wait)
            answer = request()
        }
        answer.exceptionOrNull()?.let { if (it is CancellationException) throw it }
        return answer
    }
}

/** The search of the engine that already fetches the music, by YouTube's own page. */
private suspend fun throughNewPipe(query: String): Result<List<SongItem>> =
    withContext(Dispatchers.IO) {
        runCatching {
            YouTubeStreams.ensureNewPipe()
            val service = ServiceList.YouTube
            val asked = service.searchQHFactory
                .fromQuery(query, listOf(YoutubeSearchQueryHandlerFactory.VIDEOS), "")
            SearchInfo.getInfo(service, asked).relatedItems
                .filterIsInstance<StreamInfoItem>()
                .mapNotNull { item ->
                    SongItem(
                        id = VIDEO_ID.find(item.url)?.groupValues?.get(1) ?: return@mapNotNull null,
                        title = item.name,
                        artists = listOf(Artist(item.uploaderName.orEmpty().removeSuffix(" - Topic"), null)),
                        duration = item.duration.toInt().takeIf { it > 0 },
                        thumbnail = item.thumbnails.maxByOrNull { it.width }?.url.orEmpty(),
                    )
                }
        }
    }

private val VIDEO_ID = Regex("[?&]v=([\\w-]{11})")
