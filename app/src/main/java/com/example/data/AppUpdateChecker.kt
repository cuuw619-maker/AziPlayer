package com.example.data

import android.app.DownloadManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Environment
import com.example.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

data class AppReleaseInfo(
    val currentVersion: String,
    val latestTag: String,
    val latestName: String,
    val changelog: String,
    val apkUrl: String,
    val htmlUrl: String,
    val isUpdateAvailable: Boolean,
    val isPrerelease: Boolean,
    val repo: String
) {
    fun toBridgeMap(): Map<String, Any?> = mapOf(
        "currentVersion" to currentVersion,
        "latestVersion" to latestName,
        "tagName" to latestTag,
        "releaseNotes" to changelog,
        "downloadUrl" to apkUrl.takeIf { it.isNotBlank() },
        "htmlUrl" to htmlUrl,
        "hasUpdate" to isUpdateAvailable,
        "isPrerelease" to isPrerelease,
        "repo" to repo
    )
}

/**
 * Checks GitHub Releases API for newer Azi Player APK releases (including alpha/beta prereleases).
 */
class AppUpdateChecker(private val appContext: Context) {

    private val prefs = appContext.getSharedPreferences("azi_updater_prefs", Context.MODE_PRIVATE)

    fun getConfiguredRepo(): String {
        val fromBuild = runCatching {
            val f = BuildConfig::class.java.getField("GITHUB_RELEASES_REPO")
            (f.get(null) as? String)?.trim().orEmpty()
        }.getOrNull().orEmpty()
        val saved = prefs.getString(KEY_REPO, "")?.trim().orEmpty()
        return saved.ifBlank { fromBuild }
    }

    fun saveConfiguredRepo(repo: String) {
        val cleaned = normalizeRepo(repo)
        prefs.edit().putString(KEY_REPO, cleaned).apply()
    }

    suspend fun checkForUpdates(explicitRepo: String? = null): Result<AppReleaseInfo> =
        withContext(Dispatchers.IO) {
            runCatching {
                val repo = normalizeRepo(explicitRepo?.takeIf { it.isNotBlank() } ?: getConfiguredRepo())
                if (repo.isBlank() || !repo.contains('/')) {
                    error("Укажите репозиторий GitHub в формате владелец/репозиторий.")
                }
                if (explicitRepo != null && explicitRepo.isNotBlank()) {
                    saveConfiguredRepo(repo)
                }
                val current = BuildConfig.VERSION_NAME
                val url = URL("https://api.github.com/repos/$repo/releases?per_page=8")
                val conn = (url.openConnection() as HttpURLConnection).apply {
                    requestMethod = "GET"
                    connectTimeout = 8000
                    readTimeout = 8000
                    setRequestProperty("Accept", "application/vnd.github+json")
                    setRequestProperty("User-Agent", "AziPlayer/$current")
                }
                val code = conn.responseCode
                val body = (if (code in 200..299) conn.inputStream else conn.errorStream)
                    ?.bufferedReader()?.use { it.readText() }.orEmpty()
                conn.disconnect()
                if (code !in 200..299) {
                    error("GitHub API вернул HTTP $code")
                }
                val array = JSONArray(body)
                if (array.length() == 0) {
                    return@runCatching AppReleaseInfo(
                        currentVersion = current,
                        latestTag = current,
                        latestName = current,
                        changelog = "Опубликованных релизов пока нет.",
                        apkUrl = "",
                        htmlUrl = "https://github.com/$repo/releases",
                        isUpdateAvailable = false,
                        isPrerelease = false,
                        repo = repo
                    )
                }

                var best: JSONObject? = null
                var bestParsed: ParsedVersion? = null
                for (i in 0 until array.length()) {
                    val obj = array.optJSONObject(i) ?: continue
                    if (obj.optBoolean("draft", false)) continue
                    val tag = obj.optString("tag_name", obj.optString("name", ""))
                    if (tag.isBlank()) continue
                    val parsed = parseVersion(tag)
                    if (best == null || (bestParsed != null && compareParsed(parsed, bestParsed) > 0)) {
                        best = obj
                        bestParsed = parsed
                    }
                }
                val chosen = best ?: return@runCatching AppReleaseInfo(
                    currentVersion = current,
                    latestTag = current,
                    latestName = current,
                    changelog = "Опубликованных релизов пока нет.",
                    apkUrl = "",
                    htmlUrl = "https://github.com/$repo/releases",
                    isUpdateAvailable = false,
                    isPrerelease = false,
                    repo = repo
                )
                val latestTag = chosen.optString("tag_name", "").ifBlank { chosen.optString("name", "") }
                val latestName = chosen.optString("name", latestTag).ifBlank { latestTag }
                val changelog = chosen.optString("body", "").trim()
                val htmlUrl = chosen.optString("html_url", "https://github.com/$repo/releases")
                val isPrerelease = chosen.optBoolean("prerelease", false)

                var apkUrl = ""
                val assets = chosen.optJSONArray("assets")
                if (assets != null) {
                    for (j in 0 until assets.length()) {
                        val a = assets.optJSONObject(j) ?: continue
                        val name = a.optString("name", "").lowercase()
                        if (name.endsWith(".apk")) {
                            apkUrl = a.optString("browser_download_url", "")
                            break
                        }
                    }
                }

                val isNewer = isVersionNewer(current = current, candidate = latestTag.ifBlank { latestName })
                AppReleaseInfo(
                    currentVersion = current,
                    latestTag = latestTag,
                    latestName = latestName,
                    changelog = changelog,
                    apkUrl = apkUrl,
                    htmlUrl = htmlUrl,
                    isUpdateAvailable = isNewer,
                    isPrerelease = isPrerelease,
                    repo = repo
                )
            }
        }

    fun startDownloadOrOpen(url: String, fileName: String): Result<String> {
        return runCatching {
            val trimmed = url.trim()
            require(trimmed.startsWith("https://")) { "Поддерживаются только HTTPS-ссылки." }
            val uri = Uri.parse(trimmed)
            if (trimmed.lowercase().contains(".apk")) {
                val dm = appContext.getSystemService(Context.DOWNLOAD_SERVICE) as? DownloadManager
                if (dm != null) {
                    val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_").ifBlank { "azi_player_update.apk" }
                    val request = DownloadManager.Request(uri)
                        .setTitle("Azi Player обновление")
                        .setDescription(safeName)
                        .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                        .setMimeType("application/vnd.android.package-archive")
                        .setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, safeName)
                    dm.enqueue(request)
                    return@runCatching "started_download"
                }
            }
            val intent = Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            appContext.startActivity(intent)
            "opened_browser"
        }
    }

    companion object {
        private const val KEY_REPO = "github_releases_repo"

        fun normalizeRepo(input: String): String {
            var s = input.trim()
                .removePrefix("https://github.com/")
                .removePrefix("http://github.com/")
                .removePrefix("github.com/")
                .trim('/')
            if (s.endsWith(".git")) s = s.removeSuffix(".git")
            val parts = s.split('/').filter { it.isNotBlank() }
            return if (parts.size >= 2) "${parts[0]}/${parts[1]}" else s
        }

        private data class ParsedVersion(
            val major: Int,
            val minor: Int,
            val patch: Int,
            val channelRank: Int, // 0=alpha, 1=beta, 2=rc, 3=stable
            val preNum: Int
        )

        private fun parseVersion(raw: String): ParsedVersion {
            val clean = raw.trim().lowercase().removePrefix("v")
            val numMatch = Regex("(\\d+)(?:\\.(\\d+))?(?:\\.(\\d+))?").find(clean)
            val major = numMatch?.groupValues?.getOrNull(1)?.toIntOrNull() ?: 0
            val minor = numMatch?.groupValues?.getOrNull(2)?.toIntOrNull() ?: 0
            val patch = numMatch?.groupValues?.getOrNull(3)?.toIntOrNull() ?: 0
            val channelRank = when {
                clean.contains("alpha") || clean.contains("aplha") -> 0
                clean.contains("beta") -> 1
                clean.contains("rc") -> 2
                else -> 3
            }
            val preNum = Regex("(?:alpha|aplha|beta|rc)[.\\-_\\s]*(\\d+)").find(clean)
                ?.groupValues?.getOrNull(1)?.toIntOrNull() ?: 0
            return ParsedVersion(major, minor, patch, channelRank, preNum)
        }

        private fun compareParsed(a: ParsedVersion, b: ParsedVersion): Int {
            if (a.major != b.major) return a.major.compareTo(b.major)
            if (a.minor != b.minor) return a.minor.compareTo(b.minor)
            if (a.patch != b.patch) return a.patch.compareTo(b.patch)
            if (a.channelRank != b.channelRank) return a.channelRank.compareTo(b.channelRank)
            return a.preNum.compareTo(b.preNum)
        }

        fun isVersionNewer(current: String, candidate: String): Boolean {
            return compareParsed(parseVersion(candidate), parseVersion(current)) > 0
        }
    }
}
