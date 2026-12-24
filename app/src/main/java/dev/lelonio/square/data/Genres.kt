package dev.lelonio.square.data

import dev.lelonio.square.playback.SmartQueue
import java.text.Normalizer

/** The most played of one kind of music; see YouTubeBackend.charts. */
@kotlinx.serialization.Serializable
data class Charts(
    /** The kind, as shown; empty when it is the general chart of every kind. */
    val genre: String = "",
    val brazil: List<CatalogTrack> = emptyList(),
    val world: List<CatalogTrack> = emptyList(),
    val at: Long = 0,
)

/**
 * The kinds of music the charts are made for, and who sings each.
 *
 * YouTube does not say what kind a song is, nor where its singer is from, so
 * both are told by the singers: the ones listened to, and those YouTube itself
 * plays after them, are looked up here.
 */
data class Genre(
    val name: String,
    /** What finds its songs, here and abroad. */
    val here: List<String>,
    val abroad: List<String>,
    val brazilians: List<String>,
    val foreigners: List<String>,
) {
    private val local = brazilians.mapTo(HashSet(), Genres::plain)
    private val all = local + foreigners.map(Genres::plain)

    fun isBrazilian(track: CatalogTrack): Boolean = Genres.singersOf(track).any { it in local }
    fun sings(track: CatalogTrack): Boolean = Genres.singersOf(track).any { it in all }
}

object Genres {

    /** Lower case and without accents: names are written both ways. */
    fun plain(name: String): String =
        Normalizer.normalize(name.trim().lowercase(), Normalizer.Form.NFD).replace(MARKS, "").replace(" e ", " & ")

    fun singersOf(track: CatalogTrack): List<String> =
        (track.artists.map { it.name } +
            // A duo comes now and then as two people: "Jorge", "Mateus".
            track.artists.zipWithNext { a, b -> a.name.trim() + " & " + b.name.trim() } + track.artist.split(',') + track.artist + SmartQueue.mainArtist(track))
            .map(::plain).filter { it.isNotEmpty() }.distinct()

    /**
     * The kind most listened to, or null when none stands out.
     *
     * @param heard the recent plays, newest first, which count for more
     * @param similar what YouTube plays after them
     */
    fun of(heard: List<CatalogTrack>, similar: List<CatalogTrack>): Genre? {
        val votes = all.associateWith { genre ->
            heard.withIndex().sumOf { (at, track) -> if (genre.sings(track)) 6.0 / (1.0 + at / 8.0) else 0.0 } +
                similar.count(genre::sings)
        }
        val (best, count) = votes.maxByOrNull { it.value } ?: return null
        return best.takeIf { count >= ENOUGH }
    }

    /**
     * How many times a song was played, from the line YouTube writes: "Tocou
     * 399 mi vezes", "399M plays". Zero when it is not one of those.
     */
    fun plays(line: String?): Long {
        val found = COUNT.find(line.orEmpty().replace('\u00a0', ' ').lowercase()) ?: return 0
        val unit = when (found.groupValues[2]) {
            "bi", "b" -> 1e9
            "mi", "m" -> 1e6
            "mil", "k" -> 1e3
            else -> 1.0
        }
        val digits = found.groupValues[1]
        // With a unit the mark is a decimal one; without, it parts thousands.
        val number = if (unit > 1.0) digits.replace(',', '.').toDoubleOrNull()
        else digits.filter(Char::isDigit).toDoubleOrNull()
        return ((number ?: 0.0) * unit).toLong()
    }

    /**
     * [songs], each with its plays, most played first: one entry a song, and
     * no hour-long mixes. Those with no count have no place in a ranking, and
     * no singer has more than [PER_SINGER] or a row would be three people.
     */
    fun ranked(songs: List<Pair<CatalogTrack, Long>>, limit: Int): List<CatalogTrack> =
        songs.filter { (track, plays) -> plays > 0 && track.durationMs <= LONGEST_MS }
            .sortedByDescending { it.second }
            .distinctBy { it.first.uri }
            .distinctBy { (track, _) -> titleOf(track) + "|" + plain(SmartQueue.mainArtist(track)) }
            .let { all ->
                val seen = HashMap<String, Int>()
                all.filter { (track, _) -> seen.merge(plain(SmartQueue.mainArtist(track)), 1, Int::plus)!! <= PER_SINGER }
            }
            .take(limit)
            .map { it.first }

    private fun titleOf(track: CatalogTrack) =
        plain(track.name.substringBefore('(').substringBefore('[').substringBefore(" - "))

    private val MARKS = Regex("\\p{Mn}+")
    private val COUNT = Regex("(\\d[\\d.,]*)\\s*(bi|mil|mi|b|m|k)?(?![a-z])")
    private const val ENOUGH = 5.0
    private const val PER_SINGER = 3
    private const val LONGEST_MS = 15 * 60_000L

    val all: List<Genre> = listOf(
        Genre(
            "Gospel",
            listOf("gospel brasileiro", "música gospel", "louvores"),
            listOf("worship songs", "christian hits", "gospel music"),
            listOf(
                "Gabriela Rocha", "Aline Barros", "Fernandinho", "Anderson Freire", "Bruna Karla", "Cassiane",
                "Diante do Trono", "Ana Paula Valadão", "Isadora Pompeo", "Julliany Souza", "Maria Marçal",
                "Valesca Mayssa", "Kailane Frauches", "Julia Vitória", "Casa Worship", "Preto no Branco",
                "Morada", "Ministério Zoe", "Ministério Morada", "Eli Soares", "Thalles Roberto", "Sarah Beatriz",
                "Kemilly Santos", "Midian Lima", "Damares", "Fernanda Brum", "Eyshila", "Rose Nascimento",
                "Shirley Carvalhaes", "Elaine Martins", "Jessé Aguiar", "Gabriel Guedes", "Gabriel Guedes de Almeida",
                "Nívea Soares", "Davi Sacer", "Trazendo a Arca", "Toque no Altar", "Regis Danese", "Marquinhos Gomes",
                "Leandro Borges", "Samuel Messias", "Theo Rubia", "Laura Souguellis", "fhop music", "Rachel Novaes",
                "Vitor Santana", "Alexsander Lucio", "Delino Marçal", "Lukas Agustinho", "Oficina G3", "Marcos Freire",
                "Mattos Nascimento", "Lauriete", "Som Da Adoração Brasil", "Nair Nany", "Get Worship", "Israel Salazar",
                "Priscilla Alcantara", "Paulo César Baruk", "André Valadão", "Arianne", "Heloisa Rosa", "Canção e Louvor",
                "Stella Laura", "Gabriela Gomes", "Voz da Verdade", "Harpa Cristã", "Felipe Rodrigues", "Todah Music",
            ),
            listOf(
                "Hillsong Worship", "Hillsong UNITED", "Elevation Worship", "Bethel Music", "Maverick City Music",
                "CeCe Winans", "Kirk Franklin", "Lauren Daigle", "Casting Crowns", "Chris Tomlin", "Phil Wickham",
                "Brandon Lake", "Forrest Frank", "MercyMe", "Cory Asbury", "Tasha Cobbs Leonard", "Marvin Sapp",
                "Don Moen", "Sinach", "Leeland", "Matthew West", "Jeremy Camp", "TobyMac", "for KING & COUNTRY",
                "Chandler Moore", "Naomi Raine", "Pat Barrett", "Kari Jobe", "Michael W. Smith", "Matt Redman",
                "Marcos Witt", "Jesús Adrián Romero", "Christine D'Clario", "Miel San Marcos", "Barak", "Marco Barrientos",
                "Planetshakers", "Jesus Culture", "UPPERROOM", "Josiah Queen", "Passion", "Charity Gayle",
            ),
        ),
        Genre(
            "Sertanejo",
            listOf("sertanejo", "sertanejo universitário", "modão sertanejo"),
            listOf("country hits", "country music", "country classics"),
            listOf(
                "Marília Mendonça", "Henrique & Juliano", "Jorge & Mateus", "Gusttavo Lima", "Zé Neto & Cristiano",
                "Maiara & Maraisa", "Bruno & Marrone", "Zezé Di Camargo & Luciano", "Chitãozinho & Xororó", "Leonardo",
                "Leandro & Leonardo", "Milionário & José Rico", "Simone & Simaria", "Simone Mendes", "Luan Santana",
                "Michel Teló", "Matheus & Kauan", "Israel & Rodolffo", "Hugo & Guilherme", "Ana Castela", "Murilo Huff",
                "Eduardo Costa", "Cristiano Araújo", "Fernando & Sorocaba", "Victor & Leo", "César Menotti & Fabiano",
                "João Bosco & Vinícius", "Edson & Hudson", "Rionegro & Solimões", "Trio Parada Dura", "Daniel",
                "João Paulo & Daniel", "Tião Carreiro & Pardinho", "Sérgio Reis", "Almir Sater", "Roberta Miranda",
                "Diego & Victor Hugo", "Guilherme & Benuto", "Clayton & Romário", "Felipe & Rodrigo", "Felipe e Rodrigo",
                "Lauana Prado", "Gustavo Mioto", "Luan Pereira", "Matogrosso & Mathias", "Gino & Geno", "Munhoz & Mariano",
                "Cleber & Cauan", "Jads & Jadson", "Marcos & Belutti", "Paula Fernandes",
                "Panda", "Danilo e Davi", "Léo Foguete", "Humberto & Ronaldo", "Bruno & Barretto", "Thaeme & Thiago",
            ),
            listOf(
                "Morgan Wallen", "Luke Combs", "Chris Stapleton", "Zach Bryan", "Luke Bryan", "Jason Aldean",
                "Blake Shelton", "Carrie Underwood", "Johnny Cash", "Dolly Parton", "Willie Nelson", "Shania Twain",
                "Alan Jackson", "George Strait", "Garth Brooks", "Kenny Rogers", "Lainey Wilson", "Ella Langley",
                "Cody Johnson", "Thomas Rhett", "Tim McGraw", "Brantley Gilbert", "Jelly Roll", "Dan + Shay",
            ),
        ),
        Genre(
            "Funk",
            listOf("funk brasileiro", "mc funk", "funk ao vivo"),
            listOf("brazilian funk", "dance hits", "reggaeton hits"),
            listOf(
                "MC Ryan SP", "Mc Livinho", "MC Hariel", "MC Davi", "MC Don Juan", "MC Kevin o Chris", "Mc Kevin",
                "MC Kevinho", "MC Pedrinho", "MC IG", "MC PH", "MC Tuto", "MC Lele JP", "MC Jvila", "MC Marks",
                "MC Poze do Rodo", "MC Cabelinho", "MC Paiva ZS", "MC Menor da VG", "MC Neguinho do Kaxeta", "MC GP",
                "Mc Gw", "MC Luan da BS", "MC Joãozinho VT", "MC Fioti", "MC G15", "MC Guimê", "MC Daleste", "MC Loma",
                "MC Jacaré", "MC Meno K", "MC Negão Original", "Mc Rodolfinho", "MC Bruninho", "Anitta", "Ludmilla",
                "Lexa", "Pocah", "Valesca Popozuda", "DENNIS", "DJ Guuga", "DJ GBR", "Pedro Sampaio", "Kevin O Chris",
                "Tati Quebra Barraco", "Nego do Borel", "Naldo Benny", "Claudinho & Buchecha", "Bonde do Tigrão",
                "DJ Japa NK", "Oruam", "Biel do Furduncinho", "MC Dricka", "MC Mari", "DJ Arana", "DG e Batidão Stronda",
            ),
            listOf(
                "Bad Bunny", "J Balvin", "Daddy Yankee", "Ozuna", "Farruko", "Maluma", "KAROL G", "Nicky Jam",
                "Don Omar", "Rauw Alejandro", "Anuel AA", "Wisin & Yandel", "Major Lazer",
            ),
        ),
        Genre(
            "Pagode e samba",
            listOf("pagode", "samba", "pagode anos 90"),
            listOf("salsa hits", "bachata hits", "latin hits"),
            listOf(
                "Thiaguinho", "Péricles", "Exaltasamba", "Sorriso Maroto", "Ferrugem", "Dilsinho", "Menos É Mais",
                "Grupo Menos É Mais", "Turma do Pagode", "Raça Negra", "Só Pra Contrariar", "Alexandre Pires", "Belo",
                "Soweto", "Pixote", "Revelação", "Grupo Revelação", "Xande de Pilares", "Zeca Pagodinho", "Fundo de Quintal",
                "Arlindo Cruz", "Jorge Aragão", "Beth Carvalho", "Alcione", "Martinho da Vila", "Cartola", "Diogo Nogueira",
                "Mumuzinho", "Molejo", "Katinguelê", "Art Popular", "Os Travessos", "Os Morenos", "Bezerra da Silva",
                "Clara Nunes", "Rodriguinho", "Imaginasamba", "Suel", "Vou pro Sereno", "Di Propósito", "Tiee", "Harmonia do Samba",
                "Bom Gosto", "Seu Jorge", "Almir Guineto", "Leci Brandão", "Negritude Júnior", "Kamisa 10", "Gamadinho",
            ),
            listOf(
                "Marc Anthony", "Romeo Santos", "Aventura", "Celia Cruz", "Prince Royce", "Juan Luis Guerra 4.40",
                "Héctor Lavoe", "Willie Colón", "Rubén Blades", "Oscar D'León", "Gilberto Santa Rosa", "Buena Vista Social Club",
            ),
        ),
        Genre(
            "Forró e piseiro",
            listOf("forró", "piseiro", "arrocha"),
            listOf("bachata hits", "cumbia hits", "latin hits"),
            listOf(
                "Wesley Safadão", "Xand Avião", "João Gomes", "Zé Vaqueiro", "Os Barões da Pisadinha", "Tarcísio do Acordeon",
                "Vitor Fernandes", "Nattan", "Mari Fernandez", "Calcinha Preta", "Aviões do Forró", "Garota Safada",
                "Mastruz com Leite", "Limão com Mel", "Magníficos", "Banda Magníficos", "Luiz Gonzaga", "Dominguinhos",
                "Falamansa", "Alceu Valença", "Elba Ramalho", "Flávio José", "Solange Almeida", "Pablo", "Natanzinho Lima",
                "Henry Freitas", "Matheus Fernandes", "Felipe Amorim", "Taty Girl", "Dorgival Dantas", "Rastapé",
                "Desejo de Menina", "Cavaleiros do Forró", "Saia Rodada", "Jonas Esticado", "Avine Vinny", "Iguinho e Lulinha",
                "Raí Saia Rodada", "Netto Brito", "J. Eskine", "Toque Dez", "Silvanno Salles", "Thiago Aquino", "Grelo",
                "Tierry", "Unha Pintada", "Nadson O Ferinha", "Heitor Costa", "Trio Nordestino", "Jackson do Pandeiro",
            ),
            listOf(
                "Romeo Santos", "Aventura", "Prince Royce", "Los Ángeles Azules", "Grupo Frontera", "Celso Piña",
                "Selena", "Carlos Vives", "Elvis Crespo",
            ),
        ),
        Genre(
            "MPB",
            listOf("mpb", "música popular brasileira", "bossa nova brasileira"),
            listOf("soul classics", "jazz vocal classics", "acoustic hits"),
            listOf(
                "Djavan", "Caetano Veloso", "Gilberto Gil", "Chico Buarque", "Maria Bethânia", "Gal Costa", "Elis Regina",
                "Milton Nascimento", "Tom Jobim", "Antônio Carlos Jobim", "João Gilberto", "Vinicius de Moraes", "Toquinho",
                "Marisa Monte", "Tribalistas", "Ana Carolina", "Seu Jorge", "Vanessa da Mata", "Adriana Calcanhotto",
                "Jorge Vercillo", "Zé Ramalho", "Fagner", "Belchior", "Roberto Carlos", "Tim Maia", "Jorge Ben Jor", "Jorge Ben",
                "Ivan Lins", "Guilherme Arantes", "Flávio Venturini", "Beto Guedes", "Lenine", "Zeca Baleiro", "Simone",
                "Fábio Jr.", "Emílio Santiago", "Nara Leão", "Ney Matogrosso", "Oswaldo Montenegro", "ANAVITÓRIA", "Tiago Iorc",
                "Silva", "Rubel", "Liniker", "Melim", "Maria Gadú", "Vanessa Rangel", "14 Bis", "Vander Lee",
            ),
            listOf(
                "Frank Sinatra", "Nat King Cole", "Ella Fitzgerald", "Louis Armstrong", "Etta James", "Marvin Gaye",
                "Al Green", "Stevie Wonder", "Bill Withers", "Norah Jones", "Nina Simone", "Sam Cooke", "Tracy Chapman",
            ),
        ),
        Genre(
            "Pop",
            listOf("pop brasileiro", "pop nacional", "pop brasil hits"),
            listOf("pop hits", "pop music", "top pop songs"),
            listOf(
                "Jão", "Luísa Sonza", "IZA", "Pabllo Vittar", "Gloria Groove", "Marina Sena", "Vitor Kley", "Manu Gavassi",
                "Giulia Be", "Lulu Santos", "Kid Abelha", "Skank", "Jota Quest", "Ivete Sangalo", "Claudia Leitte", "Sandy",
                "Sandy e Junior", "Wanessa Camargo", "KLB", "Rouge", "Xuxa", "Lagum", "Vitão", "Duda Beat", "Anavitória",
                "Ritchie", "Roupa Nova", "Rosana", "Luiza Possi", "Kelly Key", "Latino", "Carol Biazin", "Melim", "Ana Vilela",
            ),
            listOf(
                "Taylor Swift", "Ed Sheeran", "Ariana Grande", "Justin Bieber", "Rihanna", "Katy Perry", "Lady Gaga",
                "Bruno Mars", "The Weeknd", "Dua Lipa", "Billie Eilish", "Adele", "Shawn Mendes", "Selena Gomez",
                "Miley Cyrus", "Harry Styles", "One Direction", "Maroon 5", "Michael Jackson", "Madonna", "Beyoncé",
                "Sabrina Carpenter", "Olivia Rodrigo", "Coldplay", "Shakira", "Camila Cabello", "Britney Spears", "Sia",
                "Charlie Puth", "Whitney Houston", "Backstreet Boys", "BTS", "BLACKPINK", "Alex Warren", "Benson Boone",
                "Demi Lovato", "Doja Cat", "Halsey", "Conan Gray", "Lana Del Rey", "Imagine Dragons", "Sam Smith",
            ),
        ),
        Genre(
            "Rock",
            listOf("rock brasileiro", "rock nacional brasil", "pop rock nacional"),
            listOf("rock classics", "rock hits", "alternative rock hits"),
            listOf(
                "Legião Urbana", "Charlie Brown Jr.", "Charlie Brown Jr", "Capital Inicial", "Os Paralamas Do Sucesso",
                "Titãs", "Barão Vermelho", "Cazuza", "Engenheiros Do Hawaii", "Raul Seixas", "Rita Lee", "CPM 22", "NX Zero",
                "Pitty", "Raimundos", "O Rappa", "Detonautas", "Detonautas Roque Clube", "Skank", "Los Hermanos", "Biquini Cavadão",
                "Biquini", "Ira!", "Ultraje a Rigor", "RPM", "Nenhum de Nós", "Fresno", "Sepultura", "Angra", "Natiruts",
                "Mamonas Assassinas", "Nando Reis", "Cássia Eller", "Tihuana", "Restart", "Strike", "Uns e Outros", "Plebe Rude",
                "Camisa de Vênus", "Lobão", "Kiko Zambianchi", "Supercombo", "Maneva", "Planet Hemp",
            ),
            listOf(
                "Queen", "AC/DC", "Guns N' Roses", "Metallica", "Nirvana", "Pink Floyd", "Led Zeppelin", "The Beatles",
                "The Rolling Stones", "Linkin Park", "Red Hot Chili Peppers", "Foo Fighters", "Pearl Jam", "U2", "Bon Jovi",
                "Aerosmith", "Scorpions", "Eagles", "Creedence Clearwater Revival", "The Police", "Green Day", "blink-182",
                "System Of A Down", "Iron Maiden", "Black Sabbath", "Ozzy Osbourne", "Evanescence", "Radiohead", "Oasis",
                "The Cranberries", "Arctic Monkeys", "David Bowie", "Deep Purple", "KISS", "Journey", "Dire Straits", "The Doors",
                "The Smiths", "The Cure", "Elton John", "Phil Collins", "Lynyrd Skynyrd", "Muse", "Paramore", "My Chemical Romance",
            ),
        ),
        Genre(
            "Rap e trap",
            listOf("rap nacional", "trap brasileiro", "hip hop brasileiro"),
            listOf("hip hop hits", "rap hits", "trap hits"),
            listOf(
                "Racionais MC's", "Racionais MCs", "Mano Brown", "Emicida", "Criolo", "Projota", "Hungria", "Hungria Hip Hop",
                "Djonga", "BK", "BK'", "Matuê", "Orochi", "L7NNON", "Filipe Ret", "Xamã", "Teto", "WIU", "Veigh", "KayBlack",
                "Kayblack", "Orochi", "Chefin", "Oruam", "Costa Gold", "Haikaiss", "Sabotage", "MV Bill", "Marcelo D2",
                "Gabriel O Pensador", "Rael", "Rashid", "Karol Conká", "Tasha & Tracie", "Major RD", "Baco Exu do Blues",
                "Froid", "Sant", "Delacruz", "Poesia Acústica", "Pineapple StormTv", "Negra Li", "RZO", "Facção Central",
                "Realidade Cruel", "Trilha Sonora do Gueto", "Expressão Ativa", "509-E", "Detentos do Rap", "Cacife Clandestino",
                "3030", "Tribo da Periferia", "Derek", "Brandão85", "Yunk Vino", "Alee", "Ryu, the Runner", "Vulgo FK", "Borges",
            ),
            listOf(
                "Eminem", "Drake", "Kendrick Lamar", "Travis Scott", "50 Cent", "2Pac", "The Notorious B.I.G.", "Snoop Dogg",
                "Dr. Dre", "JAY-Z", "Kanye West", "Post Malone", "Future", "Lil Wayne", "J. Cole", "Juice WRLD", "XXXTENTACION",
                "Nicki Minaj", "Cardi B", "21 Savage", "A\$AP Rocky", "Wiz Khalifa", "Coolio", "Lil Baby", "Migos", "Tyler, The Creator",
                "Metro Boomin", "Playboi Carti", "Lil Nas X", "Akon", "Missy Elliott", "Megan Thee Stallion", "Central Cee",
            ),
        ),
        Genre(
            "Eletrônica",
            listOf("eletrônica brasileira", "brazilian bass", "música eletrônica brasil"),
            listOf("edm hits", "electronic dance hits", "house music hits"),
            listOf(
                "Alok", "Vintage Culture", "KVSH", "Bhaskar", "Cat Dealers", "Dubdogz", "Bruno Martini", "Liu", "JØRD",
                "Santti", "Zerb", "Mochakk", "Illusionize", "Gabe", "Zeeba", "Felguk", "Chemical Surf", "FTampa", "Sevenn",
                "Jetlag Music", "Vinne", "Pontifexx", "Öwnboss", "Selva", "Gustavo Mota", "Rooftime", "Deorro",
            ),
            listOf(
                "David Guetta", "Calvin Harris", "Avicii", "Tiësto", "Marshmello", "The Chainsmokers", "Martin Garrix",
                "Kygo", "Zedd", "Skrillex", "Daft Punk", "Alan Walker", "Swedish House Mafia", "Robin Schulz", "Major Lazer",
                "Diplo", "Fred again..", "Armin van Buuren", "Steve Aoki", "deadmau5", "Clean Bandit", "DJ Snake", "Galantis",
                "Eric Prydz", "Faithless", "Fisher", "John Summit", "Dom Dolla", "Disclosure", "Topic", "Meduza", "Lost Frequencies",
            ),
        ),
    )
}
