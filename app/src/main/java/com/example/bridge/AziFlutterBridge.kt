package com.example.bridge

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import android.util.LruCache
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.credentials.CredentialManager
import com.example.R
import com.example.auth.attemptAutoSignIn
import com.example.auth.authStateFlow
import com.example.auth.getFirebaseAuthOrNull
import com.example.auth.isGoogleSignInConfigured
import com.example.auth.onGoogleSignInClicked
import com.example.auth.signOutUser
import com.example.data.AuthenticatedPrefsStore
import com.example.data.LocalAudioRepository
import com.example.data.LocalGuestPrefsStore
import com.example.data.PrefsStore
import com.example.model.AudioTrack
import com.example.model.UserPrefs
import com.example.player.PlaybackController
import com.example.player.PlaybackSnapshot
import com.example.rust.AziNativeCore
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.FirebaseFirestoreException
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.Collections

class AziFlutterBridge(
    private val activity: Activity,
    messenger: BinaryMessenger
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val appContext = activity.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val audioRepository = LocalAudioRepository(appContext)
    private val playbackController = PlaybackController(appContext)
    private val credentialManager = CredentialManager.create(activity)
    private val auth: FirebaseAuth? = getFirebaseAuthOrNull(appContext)

    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL)
    private var eventSink: EventChannel.EventSink? = null

    private val artCache = object : LruCache<String, ByteArray>(24 * 1024 * 1024) {
        override fun sizeOf(key: String, value: ByteArray): Int = value.size
    }
    private val missingArtKeys: MutableSet<String> = Collections.synchronizedSet(HashSet())

    private var prefsStore: PrefsStore? = null
    private var prefsJob: Job? = null
    private var authJob: Job? = null
    private var playbackJob: Job? = null

    private var allTracks: List<AudioTrack> = emptyList()
    private var trackByKey: Map<String, AudioTrack> = emptyMap()
    private var visibleTracks: List<AudioTrack> = emptyList()
    private var currentPrefs: UserPrefs = UserPrefs(darkTheme = true)
    private var currentPlayback: PlaybackSnapshot = PlaybackSnapshot()
    private var searchQuery: String = ""
    private var favoritesOnly: Boolean = false
    private var sortOrder: String = "title"
    private var isGuestMode: Boolean = LocalGuestPrefsStore.isGuestSessionActive(appContext)
    private var currentUid: String? = auth?.currentUser?.uid
    private var currentEmail: String? = auth?.currentUser?.email
    private var hasAudioPermission: Boolean = checkAudioPermission()
    private var isLoadingTracks: Boolean = false
    private var restoredInitialQueue: Boolean = false
    private var lastSavedTrackKey: String? = null
    private var lastWasPlaying: Boolean = false

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
        AziNativeCore.setFavorites(currentPrefs.favoriteTrackKeys)
        startObservers()
    }

    private fun startObservers() {
        val firebaseAuth = auth
        if (firebaseAuth != null) {
            authJob = scope.launch {
                firebaseAuth.authStateFlow().collectLatest { user ->
                    val uid = user?.uid
                    if (uid != null) {
                        if (isGuestMode) {
                            LocalGuestPrefsStore.setGuestSessionActive(appContext, false)
                            isGuestMode = false
                        }
                        currentUid = uid
                        currentEmail = user.email
                        attachAuthenticatedSession(uid)
                    } else if (isGuestMode) {
                        currentUid = null
                        currentEmail = null
                        attachGuestSession()
                    } else {
                        currentUid = null
                        currentEmail = null
                        detachPrefs()
                    }
                    emitState()
                }
            }
        } else {
            currentUid = null
            currentEmail = null
            if (isGuestMode) {
                attachGuestSession()
            } else {
                detachPrefs()
            }
            emitState()
        }

        playbackJob = scope.launch {
            playbackController.snapshot.collect { snap ->
                val trackKey = snap.currentTrackKey
                val pausedAfterPlay = lastWasPlaying && !snap.isPlaying
                val trackChanged = trackKey != null && trackKey != lastSavedTrackKey
                if (trackKey != null && (trackChanged || pausedAfterPlay)) {
                    lastSavedTrackKey = trackKey
                    prefsStore?.savePlaybackPosition(trackKey, snap.positionMs)
                }
                lastWasPlaying = snap.isPlaying
                currentPlayback = snap
                emitState()
            }
        }
    }

    private fun attachAuthenticatedSession(uid: String) {
        val databaseId = appContext.getString(R.string.firestore_database_id)
        val db = FirebaseFirestore.getInstance(databaseId)
        attachPrefsStore(AuthenticatedPrefsStore(db, uid))
        onAudioPermissionResult(checkAudioPermission())
    }

    private fun attachGuestSession() {
        attachPrefsStore(LocalGuestPrefsStore(appContext))
        onAudioPermissionResult(checkAudioPermission())
    }

    private fun detachPrefs() {
        prefsJob?.cancel()
        prefsJob = null
        prefsStore = null
        restoredInitialQueue = false
    }

    private fun attachPrefsStore(store: PrefsStore) {
        prefsJob?.cancel()
        prefsStore = store
        restoredInitialQueue = false
        prefsJob = scope.launch {
            store.ensureInitialized()
            store.observePrefs()
                .catch { error ->
                    val firestoreError = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (firestoreError == null && error is CancellationException) throw error
                    Log.w("AziBridge", "Prefs stream error", firestoreError ?: error)
                }
                .collect { prefs ->
                    currentPrefs = prefs
                    AziNativeCore.setFavorites(prefs.favoriteTrackKeys)
                    applyRustFilter()
                    maybeRestoreInitialQueue()
                    emitState()
                }
        }
    }

    private fun maybeRestoreInitialQueue() {
        if (!restoredInitialQueue &&
            allTracks.isNotEmpty() &&
            !currentPlayback.hasActiveQueue
        ) {
            val lastKey = currentPrefs.lastTrackKey
            if (!lastKey.isNullOrBlank()) {
                val idx = allTracks.indexOfFirst { it.trackKey == lastKey }
                if (idx >= 0) {
                    restoredInitialQueue = true
                    playbackController.playQueue(
                        tracks = allTracks,
                        startIndex = idx,
                        startPositionMs = currentPrefs.lastPositionMs,
                        autoPlay = false
                    )
                }
            }
        }
    }

    private fun applyRustFilter() {
        visibleTracks = if (AziNativeCore.isLoaded) {
            AziNativeCore.filterTracks(searchQuery, favoritesOnly, sortOrder)
        } else {
            val q = searchQuery.trim()
            val favs = currentPrefs.favoriteTrackKeys.toSet()
            val filtered = allTracks.filter { track ->
                (!favoritesOnly || track.trackKey in favs) &&
                    (q.isEmpty() ||
                        track.title.contains(q, ignoreCase = true) ||
                        track.artist.contains(q, ignoreCase = true) ||
                        track.album.contains(q, ignoreCase = true))
            }
            when (sortOrder) {
                "artist" -> filtered.sortedWith(
                    compareBy<AudioTrack>({ it.artist.lowercase() }, { it.title.lowercase() })
                )
                "duration" -> filtered.sortedByDescending { it.durationMs }
                "recent" -> filtered.sortedByDescending { it.id }
                else -> filtered.sortedWith(
                    compareBy<AudioTrack>({ it.title.lowercase() }, { it.artist.lowercase() })
                )
            }
        }
    }

    fun onAudioPermissionResult(granted: Boolean) {
        hasAudioPermission = granted || checkAudioPermission()
        if (hasAudioPermission && allTracks.isEmpty()) {
            refreshTracks()
        } else {
            emitState()
        }
    }

    private fun refreshTracks() {
        if (!hasAudioPermission) return
        scope.launch {
            isLoadingTracks = true
            emitState()
            runCatching {
                val loaded = audioRepository.loadLocalTracks()
                withContext(Dispatchers.Default) {
                    AziNativeCore.setTracks(loaded)
                }
                loaded
            }.onSuccess { loaded ->
                allTracks = loaded
                trackByKey = loaded.associateBy { it.trackKey }
                missingArtKeys.clear()
                applyRustFilter()
                maybeRestoreInitialQueue()
            }.onFailure { err ->
                Log.e("AziBridge", "Failed to load local tracks", err)
            }
            isLoadingTracks = false
            emitState()
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getInitialState" -> {
                result.success(buildStateMap())
            }
            "attemptAutoSignIn" -> {
                attemptAutoSignIn(
                    context = activity,
                    credentialManager = credentialManager,
                    onAuthSuccess = { emitState() },
                    onUnauthenticated = {},
                    scope = scope
                )
                result.success(true)
            }
            "signInWithGoogle" -> {
                onGoogleSignInClicked(
                    context = activity,
                    credentialManager = credentialManager,
                    onAuthSuccess = {
                        emitState()
                        result.success(mapOf("status" to "success"))
                    },
                    onAuthError = { msg ->
                        result.success(mapOf("status" to "error", "message" to msg))
                    },
                    scope = scope,
                    onAuthCancelled = {
                        result.success(mapOf("status" to "cancelled"))
                    }
                )
            }
            "continueAsGuest" -> {
                LocalGuestPrefsStore.setGuestSessionActive(appContext, true)
                isGuestMode = true
                attachGuestSession()
                emitState()
                result.success(true)
            }
            "signOut" -> {
                val snap = currentPlayback
                val key = snap.currentTrackKey
                scope.launch {
                    if (key != null) {
                        prefsStore?.savePlaybackPosition(key, snap.positionMs)
                    }
                    if (isGuestMode) {
                        LocalGuestPrefsStore.setGuestSessionActive(appContext, false)
                        isGuestMode = false
                        detachPrefs()
                        emitState()
                        result.success(true)
                    } else {
                        signOutUser(credentialManager = credentialManager, scope = scope) {
                            result.success(true)
                        }
                    }
                }
            }
            "requestAudioPermission" -> {
                requestPermissions()
                result.success(true)
            }
            "refreshTracks" -> {
                refreshTracks()
                result.success(true)
            }
            "setSearchQuery" -> {
                searchQuery = call.argument<String>("query") ?: ""
                applyRustFilter()
                emitState()
                result.success(true)
            }
            "setSortOrder" -> {
                val raw = call.argument<String>("sortOrder") ?: "title"
                sortOrder = when (raw) {
                    "artist", "duration", "recent" -> raw
                    else -> "title"
                }
                applyRustFilter()
                emitState()
                result.success(sortOrder)
            }
            "toggleFavoritesFilter" -> {
                favoritesOnly = !favoritesOnly
                applyRustFilter()
                emitState()
                result.success(favoritesOnly)
            }
            "toggleTheme" -> {
                val next = !currentPrefs.darkTheme
                currentPrefs = currentPrefs.copy(darkTheme = next)
                emitState()
                scope.launch {
                    prefsStore?.setDarkTheme(next)
                }
                result.success(next)
            }
            "setAccentPalette" -> {
                val normalized = UserPrefs.normalizePalette(call.argument<String>("accentPalette"))
                currentPrefs = currentPrefs.copy(accentPalette = normalized)
                emitState()
                scope.launch {
                    prefsStore?.setAccentPalette(normalized)
                }
                result.success(normalized)
            }
            "toggleFavorite" -> {
                val trackKey = call.argument<String>("trackKey") ?: ""
                if (trackKey.isNotBlank()) {
                    val updated = currentPrefs.favoriteTrackKeys.toMutableList()
                    if (trackKey in updated) updated.remove(trackKey) else updated.add(trackKey)
                    scope.launch {
                        prefsStore?.setFavorites(updated)
                    }
                }
                result.success(true)
            }
            "playTrack" -> {
                val trackKey = call.argument<String>("trackKey") ?: ""
                val queue = visibleTracks.ifEmpty { allTracks }
                val index = queue.indexOfFirst { it.trackKey == trackKey }
                if (index >= 0) {
                    playbackController.playQueue(queue, index, 0L, autoPlay = true)
                }
                result.success(true)
            }
            "togglePlayPause" -> {
                playbackController.togglePlayPause()
                result.success(true)
            }
            "seekTo" -> {
                val pos = (call.argument<Number>("positionMs"))?.toLong() ?: 0L
                playbackController.seekTo(pos)
                result.success(true)
            }
            "skipNext" -> {
                playbackController.skipNext()
                result.success(true)
            }
            "skipPrevious" -> {
                val forceTrack = call.argument<Boolean>("forceTrack") ?: false
                playbackController.skipPrevious(forcePreviousTrack = forceTrack)
                result.success(true)
            }
            "toggleShuffle" -> {
                playbackController.toggleShuffle()
                result.success(true)
            }
            "cycleRepeatMode" -> {
                playbackController.cycleRepeatMode()
                result.success(true)
            }
            "getAlbumArt" -> {
                val trackKey = call.argument<String>("trackKey")
                val artUri = call.argument<String>("albumArtUri")
                val track = trackKey?.let { trackByKey[it] }
                val cacheKey = trackKey?.takeIf { it.isNotBlank() } ?: artUri
                if (cacheKey.isNullOrBlank()) {
                    result.success(null)
                } else {
                    val cached = artCache.get(cacheKey)
                    if (cached != null) {
                        result.success(cached)
                    } else if (missingArtKeys.contains(cacheKey)) {
                        result.success(null)
                    } else {
                        scope.launch {
                            val bytes = audioRepository.loadTrackArtwork(
                                contentUri = track?.contentUri,
                                fallbackAlbumArtUri = artUri ?: track?.albumArtUri,
                                albumTitle = track?.album
                            )
                            if (bytes != null && bytes.isNotEmpty()) {
                                artCache.put(cacheKey, bytes)
                                result.success(bytes)
                            } else {
                                missingArtKeys.add(cacheKey)
                                result.success(null)
                            }
                        }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun checkAudioPermission(): Boolean {
        val perm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        return ContextCompat.checkSelfPermission(appContext, perm) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestPermissions() {
        val perms = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            arrayOf(Manifest.permission.READ_MEDIA_AUDIO, Manifest.permission.POST_NOTIFICATIONS)
        } else {
            arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        ActivityCompat.requestPermissions(activity, perms, REQ_AUDIO_PERMISSION)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        emitState()
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private fun emitState() {
        eventSink?.success(buildStateMap())
    }

    private fun buildStateMap(): Map<String, Any?> {
        val authMode = when {
            currentUid != null -> "google"
            isGuestMode -> "guest"
            else -> "none"
        }
        val activeTrack = currentPlayback.currentTrackKey?.let { key ->
            trackByKey[key] ?: allTracks.firstOrNull { it.trackKey == key }
        }
        return mapOf(
            "authMode" to authMode,
            "userEmail" to currentEmail,
            "googleSignInAvailable" to isGoogleSignInConfigured(appContext),
            "darkTheme" to currentPrefs.darkTheme,
            "accentPalette" to currentPrefs.accentPalette,
            "sortOrder" to sortOrder,
            "hasAudioPermission" to hasAudioPermission,
            "isLoadingTracks" to isLoadingTracks,
            "searchQuery" to searchQuery,
            "favoritesOnly" to favoritesOnly,
            "rustLoaded" to AziNativeCore.isLoaded,
            "favoriteTrackKeys" to currentPrefs.favoriteTrackKeys,
            "tracks" to visibleTracks.map { track ->
                mapOf(
                    "trackKey" to track.trackKey,
                    "title" to track.title,
                    "artist" to track.artist,
                    "album" to track.album,
                    "durationMs" to track.durationMs,
                    "durationLabel" to AziNativeCore.formatDuration(track.durationMs),
                    "albumArtUri" to track.albumArtUri
                )
            },
            "currentTrack" to activeTrack?.let { track ->
                mapOf(
                    "trackKey" to track.trackKey,
                    "title" to track.title,
                    "artist" to track.artist,
                    "album" to track.album,
                    "durationMs" to track.durationMs,
                    "durationLabel" to AziNativeCore.formatDuration(track.durationMs),
                    "albumArtUri" to track.albumArtUri
                )
            },
            "playback" to mapOf(
                "currentTrackKey" to currentPlayback.currentTrackKey,
                "isPlaying" to currentPlayback.isPlaying,
                "positionMs" to currentPlayback.positionMs,
                "durationMs" to currentPlayback.durationMs,
                "shuffleEnabled" to currentPlayback.shuffleEnabled,
                "repeatMode" to currentPlayback.repeatMode,
                "hasActiveQueue" to currentPlayback.hasActiveQueue
            )
        )
    }

    fun release() {
        authJob?.cancel()
        prefsJob?.cancel()
        playbackJob?.cancel()
        playbackController.release()
        scope.cancel()
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
    }

    companion object {
        private const val METHOD_CHANNEL = "com.azi.player/commands"
        private const val EVENT_CHANNEL = "com.azi.player/events"
        const val REQ_AUDIO_PERMISSION = 4091
    }
}
