package com.example.lumen.data

import android.content.Context
import com.example.lumen.data.model.LumenData
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import java.io.File

/**
 * Local, file-backed app store.
 *
 * The whole data set is small (semester, periods, courses, items) and is always
 * read/written as one consistent document. Writes are serialized and atomic so
 * a process death cannot leave a half-written JSON file behind.
 *
 * A developer-preview overlay can be installed in memory. While it is active,
 * reads and writes are redirected to the overlay and the real JSON file is
 * never touched. Clearing the overlay restores the untouched base snapshot.
 */
class LumenRepository(context: Context) {

    private val appContext = context.applicationContext
    private val file = File(appContext.filesDir, "lumen_data.json")
    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
        explicitNulls = false
        prettyPrint = false
    }
    private val writeMutex = Mutex()

    private var baseData: LumenData = load()
    private var previewData: LumenData? = null
    private val _data = MutableStateFlow(baseData)
    val data: StateFlow<LumenData> = _data.asStateFlow()

    /** The data currently shown by the UI; may be a temporary developer overlay. */
    fun snapshot(): LumenData = _data.value

    /** The real, persisted data. Used only to build a preview overlay. */
    fun baseSnapshot(): LumenData = baseData

    suspend fun setPreview(next: LumenData?) {
        withContext(Dispatchers.IO) {
            writeMutex.withLock {
                previewData = next?.let(CourseMigration::migrate)
                _data.value = previewData ?: baseData
            }
        }
    }

    suspend fun update(transform: (LumenData) -> LumenData) {
        withContext(Dispatchers.IO) {
            writeMutex.withLock {
                val current = previewData
                if (current != null) {
                    // Preview edits are intentionally memory-only.
                    val next = CourseMigration.migrate(transform(current))
                    previewData = next
                    _data.value = next
                } else {
                    val next = CourseMigration.migrate(transform(baseData))
                    write(next)
                    baseData = next
                    _data.value = next
                }
            }
        }
    }

    suspend fun replace(next: LumenData) = update { next }

    private fun load(): LumenData {
        if (!file.exists()) return LumenData()
        return runCatching {
            val raw = json.decodeFromString<LumenData>(file.readText())
            val migrated = CourseMigration.migrate(raw)
            if (migrated != raw) {
                runCatching { write(migrated) }
            }
            migrated
        }.getOrElse {
            // Keep the unreadable file for diagnostics, but never crash the app.
            runCatching { file.copyTo(File(appContext.filesDir, "lumen_data.corrupt.json"), overwrite = true) }
            LumenData()
        }
    }

    private fun write(next: LumenData) {
        val payload = json.encodeToString(LumenData.serializer(), next)
        val temp = File(appContext.filesDir, "lumen_data.json.tmp")
        temp.writeText(payload)
        if (!temp.renameTo(file)) {
            file.writeText(payload)
            temp.delete()
        }
    }
}
