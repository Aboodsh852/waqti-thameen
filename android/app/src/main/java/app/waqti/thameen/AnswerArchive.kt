package app.waqti.thameen

import android.content.Context
import android.util.AtomicFile
import kotlinx.coroutines.*
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException

/** All reads, writes, legacy imports and erasures share one queue, even after activity recreation. */
@OptIn(ExperimentalCoroutinesApi::class)
internal val studyDisk = Dispatchers.IO.limitedParallelism(1)

internal class AnswerArchive(ctx: Context, owner: String) {
    private val file = AtomicFile(File(ctx.noBackupFilesDir, "study/" + fileName(owner) + ".json"))
    private val legacy = File(ctx.filesDir, "asks.json")
    private val index = ctx.getSharedPreferences("study.migration", Context.MODE_PRIVATE)
    private val identity = fileName(owner)

    private fun fileName(id: String): String {
        require(id.isNotBlank() && id.length <= 100 && id.all { it.isLetterOrDigit() || it == '-' || it == '_' })
        return id
    }

    // Old shared history has no reliable owner. Don't expose its contents as search suggestions.
    // Only the profile present during the upgrade can explicitly take it over, once.
    fun legacyAvailable(): Boolean {
        if (!legacy.isFile) return false
        if (!index.contains("holder")) index.edit().putString("holder",identity).commit()
        return index.getString("holder",null) == identity
    }

    private fun parse(text: String): List<JSONObject> {
        val seen = HashSet<String>()
        return arr(JSONArray(text)).mapNotNull { item ->
            val q = item.optJSONObject("q") ?: return@mapNotNull null
            val r = item.optJSONObject("r") ?: return@mapNotNull null
            if (r.optBoolean("none") || r.optBoolean("plain") || r.optString("t") == "error") return@mapNotNull null
            if (runCatching { Reply(r) }.isFailure) return@mapNotNull null
            val key = requestId(q)
            if (!seen.add(key)) return@mapNotNull null
            item.put("i", key)
        }.take(60)
    }

    fun load(): List<JSONObject> = try {
        parse(file.openRead().bufferedReader().use { it.readText() })
    } catch (_: FileNotFoundException) { emptyList() }

    fun importOld(): List<JSONObject> {
        if (!legacyAvailable()) return load()
        val merged = (load() + parse(legacy.readText())).distinctBy { it.optString("i") }.take(60)
        save(merged)
        check(legacy.delete())
        return merged
    }

    fun save(items: List<JSONObject>) {
        if (items.isEmpty()) { file.delete(); return }
        val lean = JSONArray()
        items.take(60).forEach { item ->
            // The request id can contain the entire page. Reconstruct it on load.
            lean.put(obj("q" to item.getJSONObject("q"),"r" to item.getJSONObject("r"),"d" to item.optString("d")))
        }
        file.baseFile.parentFile?.mkdirs()
        val stream = file.startWrite()
        try {
            stream.write(lean.toString().toByteArray())
            file.finishWrite(stream)
        } catch (t: Throwable) {
            file.failWrite(stream)
            throw t
        }
    }

    fun erase() {
        file.delete()
        if (legacyAvailable()) check(legacy.delete())
    }
}
