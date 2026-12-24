package dev.lelonio.square.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class GenresTest {
    private fun song(name: String, artist: String, ms: Long = 200_000) =
        CatalogTrack(uri = "ytmusic:track:$name-$artist", name = name, artist = artist, durationMs = ms)

    @Test fun readsPlaysInBothLanguages() {
        assertEquals(399_000_000, Genres.plays("Tocou 399\u00a0mi vezes"))
        assertEquals(680_000, Genres.plays("Tocou 680 mil vezes"))
        assertEquals(1_200_000_000, Genres.plays("Tocou 1,2 bi vezes"))
        assertEquals(1_500_000_000, Genres.plays("1.5B plays"))
        assertEquals(24_000_000, Genres.plays("24M plays"))
        assertEquals(1_234, Genres.plays("Tocou 1.234 vezes"))
        assertEquals(0, Genres.plays(null))
        assertEquals(0, Genres.plays("Raridade"))
    }

    @Test fun tellsTheKindByTheSingers() {
        val heard = listOf(song("a", "Gabriela Rocha"), song("b", "Anderson Freire"))
        assertEquals("Gospel", Genres.of(heard, emptyList())?.name)
        assertEquals("Sertanejo", Genres.of(listOf(song("a", "Alguém")), List(6) { song("$it", "Marilia Mendonça") })?.name)
        assertNull(Genres.of(listOf(song("a", "Alguém")), emptyList()))
    }

    @Test fun ranksByPlaysOneEntryASong() {
        val ranked = Genres.ranked(
            listOf(
                song("Raridade", "Anderson Freire") to 399L,
                song("Raridade (Ao Vivo)", "Anderson Freire") to 100L,
                song("Goodness of God", "CeCe Winans") to 513L,
                song("Uma hora de louvor", "X", 60 * 60_000L) to 900L,
                song("Sem número", "Y") to 0L,
            ),
            20,
        )
        assertEquals(listOf("Goodness of God", "Raridade"), ranked.map { it.name })
    }
}
