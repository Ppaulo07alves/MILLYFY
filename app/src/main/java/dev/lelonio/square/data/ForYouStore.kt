package dev.lelonio.square.data

import kotlinx.serialization.json.Json
import java.io.File

/** The last [ForYou], kept so the home page opens with it; see MainViewModel.forYou. */
class ForYouStore(folder: File) {
    private val file = File(folder, "for-you.json")
    private val json = Json { ignoreUnknownKeys = true }

    fun load(): ForYou =
        runCatching { json.decodeFromString(ForYou.serializer(), file.readText()) }.getOrDefault(ForYou())

    fun save(value: ForYou) {
        runCatching { file.writeText(json.encodeToString(ForYou.serializer(), value)) }
    }

    fun clear() {
        file.delete()
    }
}
