package dev.lelonio.square.playback

import dev.lelonio.square.data.CatalogTrack

/**
 * What to play after the song the listener chose: more of the same singer
 * first, then songs of the same kind.
 *
 * Only the choosing is here, with nothing of Android or the network in it, so
 * it can be tested; PlaybackService fetches the two lists and adds the answer.
 */
object SmartQueue {

    /** How many songs of the chosen singer play before the related ones. */
    const val SAME_ARTIST = 8

    /** Songs added at a time. */
    const val BATCH = 20

    /**
     * @param anchor the last song the listener chose themselves
     * @param sinceAnchor what the queue holds after it
     * @param queued every song in the queue, heard or to come
     * @param byArtist the singer's songs, best known first
     * @param related the radio of the anchor: songs of the same category
     */
    fun next(
        anchor: CatalogTrack,
        sinceAnchor: List<CatalogTrack>,
        queued: List<CatalogTrack>,
        byArtist: List<CatalogTrack>,
        related: List<CatalogTrack>,
        room: Int = BATCH,
    ): List<CatalogTrack> {
        val uris = queued.mapTo(HashSet()) { it.uri }
        val songs = queued.mapTo(HashSet(), ::songKey)
        fun fresh(track: CatalogTrack) = uris.add(track.uri) && songs.add(songKey(track))
        uris.add(anchor.uri)
        songs.add(songKey(anchor))

        val owed = (SAME_ARTIST - sinceAnchor.count { sameArtist(anchor, it) }).coerceIn(0, room)
        // The singer's own page first; their songs in the radio make up for a
        // page that could not be read.
        val own = (byArtist + related).filter { sameArtist(anchor, it) }.filter(::fresh).take(owed)
        val ownUris = own.mapTo(HashSet()) { it.uri }
        // Judged again from the start: a song passed over above for want of
        // room is still one to play later, among the related.
        val taken = queued.mapTo(HashSet(), ::songKey).apply {
            add(songKey(anchor))
            own.forEach { add(songKey(it)) }
        }
        val known = queued.mapTo(HashSet()) { it.uri }.apply { add(anchor.uri) }
        val rest = related
            .filter { it.uri !in ownUris && known.add(it.uri) && taken.add(songKey(it)) }
            .take(room - own.size)
        return own + rest
    }

    /**
     * Whether the queue is to be carried on, repeat being what it is.
     *
     * Repeating the queue is for a list. Left on with one song chosen by
     * itself, it played that song over and over, since nothing was looked for
     * to follow it.
     */
    fun carriesOn(repeatOne: Boolean, repeatAll: Boolean, chosen: Int): Boolean =
        !repeatOne && (!repeatAll || chosen <= 1)

    /** Whether [other] is sung by the main singer of [anchor], alone or with others. */
    fun sameArtist(anchor: CatalogTrack, other: CatalogTrack): Boolean {
        val uri = anchor.artistUri ?: anchor.artists.firstOrNull()?.uri
        if (uri != null && (other.artistUri == uri || other.artists.any { it.uri == uri })) return true
        val name = mainArtist(anchor).lowercase()
        if (name.isEmpty()) return false
        val names = other.artists.map { it.name.trim().lowercase() } + namesIn(other.artist)
        return names.any { it == name }
    }

    /** The singer the song is filed under: the first of those credited. */
    fun mainArtist(track: CatalogTrack): String =
        track.artists.firstOrNull()?.name?.trim()?.takeIf { it.isNotEmpty() }
            ?: track.artist.split(',').first().trim()

    // By comma alone: "Jorge & Mateus" is one name, not two singers.
    private fun namesIn(artist: String): List<String> =
        artist.lowercase().split(',').map { it.trim() } + artist.trim().lowercase()

    /** The same song under another address: a video of it, or a second upload. */
    private fun songKey(track: CatalogTrack): String =
        track.name.lowercase().substringBefore('(').substringBefore('[').trim() + "|" + mainArtist(track).lowercase()
}
