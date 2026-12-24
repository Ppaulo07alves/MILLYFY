package dev.lelonio.square.data

import dev.lelonio.square.playback.SmartQueue

/** The home page's rows made from what was played lately. */
@kotlinx.serialization.Serializable
data class ForYou(
    /** Whose songs these follow from, most played first. */
    val singers: List<String> = emptyList(),
    val newest: List<CatalogTrack> = emptyList(),
    val similar: List<CatalogTrack> = emptyList(),
    val classics: List<CatalogPlaylist> = emptyList(),
    val charts: Charts = Charts(),
    /** When it was put together. */
    val at: Long = 0,
) {
    val isEmpty: Boolean get() = newest.isEmpty() && similar.isEmpty() && classics.isEmpty() &&
        charts.brazil.isEmpty() && charts.world.isEmpty()
}

/**
 * What the recent plays say about the listener.
 *
 * Only the choosing, with no network in it; YouTubeBackend.forYou fetches.
 */
object Taste {

    /** A record on a singer's page; [singer] ranks them, [place] is its order on the page. */
    data class Release<T>(val item: T, val title: String, val singer: Int, val year: Int, val place: Int)

    /**
     * The last song played of each of the [count] singers listened to most.
     *
     * [recent] is newest first, and a play counts for less the older it is, so
     * the page follows a change of taste within a few songs.
     */
    fun seeds(recent: List<CatalogTrack>, count: Int): List<CatalogTrack> =
        recent.withIndex()
            .filter { SmartQueue.mainArtist(it.value).isNotEmpty() }
            .groupBy { SmartQueue.mainArtist(it.value).lowercase() }
            .values
            .sortedByDescending { plays -> plays.sumOf { 1.0 / (1.0 + it.index / 8.0) } }
            .take(count)
            .map { it.first().value }

    /** This year's and last year's, newest first, and no singer filling the row. */
    fun <T> newest(releases: List<Release<T>>, thisYear: Int, limit: Int): List<T> =
        releases.filter { it.year >= thisYear - 1 }
            .sortedWith(compareByDescending<Release<T>> { it.year }.thenBy { it.place }.thenBy { it.singer })
            .distinctBy { it.singer to it.title.lowercase() }
            .atMost(PER_SINGER)
            .take(limit)
            .map { it.item }

    /** Records ten years old and more: each singer's oldest, taking turns. */
    fun <T> classics(releases: List<Release<T>>, thisYear: Int, limit: Int): List<T> {
        val bySinger = releases.filter { it.year in 1..(thisYear - CLASSIC_YEARS) }
            .sortedBy { it.year }
            .distinctBy { it.singer to it.title.lowercase() }
            .groupBy { it.singer }
            .toSortedMap()
            .values
            .map { it.take(PER_SINGER) }
        return takingTurns(bySinger).take(limit).map { it.item }
    }

    /** One from each list, then the second of each, and so on. */
    fun <T> takingTurns(lists: List<List<T>>): List<T> =
        (0 until (lists.maxOfOrNull { it.size } ?: 0)).flatMap { at -> lists.mapNotNull { it.getOrNull(at) } }

    private fun <T> List<Release<T>>.atMost(each: Int): List<Release<T>> {
        val seen = HashMap<Int, Int>()
        return filter { release -> seen.merge(release.singer, 1, Int::plus)!! <= each }
    }

    private const val PER_SINGER = 3
    private const val CLASSIC_YEARS = 10
}
