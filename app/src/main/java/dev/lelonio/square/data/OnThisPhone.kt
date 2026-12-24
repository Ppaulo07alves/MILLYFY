package dev.lelonio.square.data

/**
 * What can be played with no connection: downloaded songs and the phone's own
 * files. One rule, for the lists that are drawn and for the queue that is
 * played: where they disagreed, tapping a song that was not here played
 * another one.
 */
object OnThisPhone {

    fun has(track: CatalogTrack, downloaded: Set<String>): Boolean =
        track.uri.startsWith("local:") || track.localFile != null || track.uri in downloaded

    /** [tracks] as they are online, and only the ones on the phone when [offline]. */
    fun reachable(tracks: List<CatalogTrack>, offline: Boolean, downloaded: Set<String>): List<CatalogTrack> =
        if (offline) tracks.filter { has(it, downloaded) } else tracks

    /**
     * Where to start in [playable] when [index] of [tracks] was asked for.
     *
     * Null when that song cannot be played: another must not start in its
     * place. The first is the exception, because it is also what a "play all"
     * button asks for, and that means whatever of the list is here.
     */
    fun startOf(tracks: List<CatalogTrack>, index: Int, playable: List<CatalogTrack>): Int? {
        if (playable.isEmpty()) return null
        val wanted = tracks.getOrNull(index)?.uri
        val at = playable.indexOfFirst { it.uri == wanted }
        return if (at >= 0) at else 0.takeIf { index <= 0 }
    }
}
