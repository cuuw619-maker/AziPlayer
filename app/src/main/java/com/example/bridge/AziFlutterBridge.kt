package com.example.bridge

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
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
import com.example.data.ArtworkPalette
import com.example.data.AuthenticatedPrefsStore
import com.example.data.LocalAudioRepository
import com.example.data.LocalGuestPrefsStore
import com.example.data.PrefsStore
import com.example.data.ProcessedBanner
import com.example.data.ProfileMediaProcessor
import com.example.data.UserProfileRepository
import com.example.model.AudioTrack
import com.example.model.BadgeCatalog
import com.example.model.ChiefAdminConfig
import com.example.model.NicknameRequest
import com.example.model.ProfileBadgeGrant
import com.example.model.ProfileMediaPayload
import com.example.model.PublicProfile
import com.example.model.UserPrefs
import com.example.player.PlaybackController
import com.example.player.PlaybackSnapshot
import com.example.rust.AziNativeCore
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseUser
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.FirebaseFirestoreException
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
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
import java.util.concurrent.atomic.AtomicBoolean

class AziFlutterBridge(
    private val activity: Activity,
    messenger: BinaryMessenger,
    textureRegistry: TextureRegistry,
    private val onLaunchMediaPicker: (target: String, allowVideo: Boolean) -> Unit
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val appContext = activity.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val audioRepository = LocalAudioRepository(appContext)
    private val playbackController = PlaybackController(appContext)
    private val mediaProcessor = ProfileMediaProcessor(appContext)
    private val videoBannerManager = VideoBannerTextureManager(appContext, textureRegistry)
    private val credentialManager = CredentialManager.create(activity)
    private val auth: FirebaseAuth? = getFirebaseAuthOrNull(appContext)
    private val audioManager = appContext.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    private val databaseId: String = appContext.getString(R.string.firestore_database_id)
    private val firestore: FirebaseFirestore? = runCatching {
        FirebaseFirestore.getInstance(databaseId)
    }.getOrNull()
    private val profileRepo: UserProfileRepository? = firestore?.let { db ->
        val a = auth
        if (a != null) UserProfileRepository(db, a) else UserProfileRepository(db)
    }

    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL)
    private var eventSink: EventChannel.EventSink? = null

    private val artCache = object : LruCache<String, ByteArray>(24 * 1024 * 1024) {
        override fun sizeOf(key: String, value: ByteArray): Int = value.size
    }
    private val paletteCache = object : LruCache<String, ArtworkPalette>(128) {}
    private val missingArtKeys: MutableSet<String> = Collections.synchronizedSet(HashSet())
    private val mediaMemoryCache = object : LruCache<String, ProfileMediaPayload>(24) {}

    private var prefsStore: PrefsStore? = null
    private var prefsJob: Job? = null
    private var profileJob: Job? = null
    private var badgesJob: Job? = null
    private var myReqJob: Job? = null
    private var adminReqJob: Job? = null
    private var authJob: Job? = null
    private var autoSignInJob: Job? = null
    private var playbackJob: Job? = null
    private var listenDoneJob: Job? = null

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
    private var currentEmailVerified: Boolean = auth?.currentUser?.isEmailVerified == true
    private var hasAudioPermission: Boolean = checkAudioPermission()
    private var isLoadingTracks: Boolean = false
    private var restoredInitialQueue: Boolean = false
    private var lastSavedTrackKey: String? = null
    private var lastWasPlaying: Boolean = false

    // Profile states
    private var profileStatus: String = "none" // none | loading | ready | error
    private var profileError: String? = null
    private var myProfile: PublicProfile? = null
    private var myBadgeGrants: List<ProfileBadgeGrant> = emptyList()
    private var myProfileMedia: ProfileMediaPayload? = null
    private var myNicknameRequests: List<NicknameRequest> = emptyList()
    private var adminPendingRequests: List<NicknameRequest> = emptyList()
    private var pendingPickerResult: MethodChannel.Result? = null
    private var isProcessingMedia: Boolean = false
    private var lastUnlockedBadgeId: String? = null
    private var unlockedBadgeNonce: Long = 0L

    private val volumeObserver = object : ContentObserver(Handler(Looper.getMainLooper())) {
        override fun onChange(selfChange: Boolean) {
            super.onChange(selfChange)
            emitState()
        }
    }

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
        AziNativeCore.setFavorites(currentPrefs.favoriteTrackKeys)
        appContext.contentResolver.registerContentObserver(
            Settings.System.CONTENT_URI,
            true,
            volumeObserver
        )
        startObservers()
    }

    private fun startObservers() {
        val firebaseAuth = auth
        if (firebaseAuth != null) {
            authJob = scope.launch {
                firebaseAuth.authStateFlow().collectLatest { user ->
                    if (user != null) {
                        if (isGuestMode) {
                            LocalGuestPrefsStore.setGuestSessionActive(appContext, false)
                            isGuestMode = false
                        }
                        currentUid = user.uid
                        currentEmail = user.email
                        currentEmailVerified = user.isEmailVerified
                        attachAuthenticatedSession(user)
                    } else if (isGuestMode) {
                        currentUid = null
                        currentEmail = null
                        currentEmailVerified = false
                        detachProfileObservers()
                        attachGuestSession()
                    } else {
                        currentUid = null
                        currentEmail = null
                        currentEmailVerified = false
                        detachProfileObservers()
                        detachPrefs()
                    }
                    emitState()
                }
            }
        } else {
            currentUid = null
            currentEmail = null
            currentEmailVerified = false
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

        listenDoneJob = scope.launch {
            playbackController.fullListenCompleted.collect { _ ->
                val uid = currentUid ?: return@collect
                val repo = profileRepo ?: return@collect
                val unlockedRes = repo.recordFullListen(uid)
                val unlocked = unlockedRes.getOrNull()
                if (unlocked != null) {
                    lastUnlockedBadgeId = unlocked
                    unlockedBadgeNonce = System.currentTimeMillis()
                    emitState()
                }
            }
        }
    }

    private var activeSessionUid: String? = null

    private fun attachAuthenticatedSession(user: FirebaseUser, forceReload: Boolean = false) {
        val db = firestore ?: return
        if (!forceReload &&
            activeSessionUid == user.uid &&
            profileJob?.isActive == true &&
            profileStatus != "error"
        ) {
            return
        }
        activeSessionUid = user.uid
        attachPrefsStore(AuthenticatedPrefsStore(db, user.uid), user.email)
        attachProfileObservers(user)
        onAudioPermissionResult(checkAudioPermission())
    }

    private fun attachGuestSession() {
        activeSessionUid = null
        profileStatus = "guest"
        profileError = null
        myProfile = null
        attachPrefsStore(LocalGuestPrefsStore(appContext), null)
        onAudioPermissionResult(checkAudioPermission())
    }

    private fun detachPrefs() {
        activeSessionUid = null
        prefsJob?.cancel()
        prefsJob = null
        prefsStore = null
        restoredInitialQueue = false
    }

    private fun detachProfileObservers() {
        activeSessionUid = null
        profileJob?.cancel()
        badgesJob?.cancel()
        myReqJob?.cancel()
        adminReqJob?.cancel()
        profileJob = null
        badgesJob = null
        myReqJob = null
        adminReqJob = null
        profileStatus = "none"
        profileError = null
        myProfile = null
        myBadgeGrants = emptyList()
        myProfileMedia = null
        myNicknameRequests = emptyList()
        adminPendingRequests = emptyList()
    }

    private fun attachPrefsStore(store: PrefsStore, email: String?) {
        prefsJob?.cancel()
        prefsStore = store
        restoredInitialQueue = false
        prefsJob = scope.launch {
            val initResult = store.ensureInitialized(email)
            if (initResult.isFailure) {
                Log.w("AziBridge", "Prefs ensureInitialized failed", initResult.exceptionOrNull())
            }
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

    private fun attachProfileObservers(user: FirebaseUser) {
        val repo = profileRepo ?: run {
            profileStatus = "error"
            profileError = "Не удалось подключиться к базе профилей."
            emitState()
            return
        }
        profileJob?.cancel()
        badgesJob?.cancel()
        myReqJob?.cancel()
        adminReqJob?.cancel()

        profileStatus = "loading"
        profileError = null
        emitState()

        profileJob = scope.launch {
            val initRes = repo.ensureProfileInitialized(user)
            initRes.onFailure { err ->
                profileStatus = "error"
                profileError = err.localizedMessage ?: "Ошибка загрузки профиля."
                emitState()
                return@launch
            }
            val initialProfile = initRes.getOrNull()
            if (initialProfile != null) {
                myProfile = initialProfile
                profileStatus = "ready"
                profileError = null
                emitState()
            }

            // Fetch avatar & banner media cleanly in parallel
            launch {
                val media = repo.loadProfileMedia(user.uid).getOrNull()
                myProfileMedia = media
                if (media != null) mediaMemoryCache.put(user.uid, media)
                emitState()
            }

            repo.observePublicProfile(user.uid)
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    profileStatus = "error"
                    profileError = (fsErr ?: error).localizedMessage ?: "Поток профиля прерван."
                    emitState()
                }
                .collect { profile ->
                    if (profile != null) {
                        val oldAvatarTs = myProfile?.avatarUpdatedAt
                        val oldBannerTs = myProfile?.bannerUpdatedAt
                        myProfile = profile
                        profileStatus = "ready"
                        profileError = null
                        if (oldAvatarTs != profile.avatarUpdatedAt || oldBannerTs != profile.bannerUpdatedAt) {
                            launch {
                                val refreshed = repo.loadProfileMedia(user.uid).getOrNull()
                                myProfileMedia = refreshed
                                if (refreshed != null) mediaMemoryCache.put(user.uid, refreshed)
                                emitState()
                            }
                        } else {
                            emitState()
                        }
                    }
                }
        }

        badgesJob = scope.launch {
            repo.observeProfileBadges(user.uid).collect { grants ->
                myBadgeGrants = grants
                emitState()
            }
        }

        myReqJob = scope.launch {
            repo.observeMyNicknameRequests(user.uid).collect { reqs ->
                myNicknameRequests = reqs
                emitState()
            }
        }

        if (ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified)) {
            adminReqJob = scope.launch {
                repo.observePendingRequestsForAdmin().collect { pending ->
                    adminPendingRequests = pending
                    emitState()
                }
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
            AziNativeCore.filterTracks(searchQuery, favoritesOnly, sortOrder).map { t ->
                trackByKey[t.trackKey] ?: t
            }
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

    fun onProfileMediaPicked(target: String, uri: Uri?) {
        val resCallback = pendingPickerResult
        pendingPickerResult = null
        val uid = currentUid
        val repo = profileRepo
        if (uri == null) {
            resCallback?.success(mapOf("status" to "cancelled"))
            return
        }
        if (uid == null || repo == null) {
            resCallback?.success(mapOf("status" to "error", "message" to "Требуется вход через Google."))
            return
        }

        scope.launch {
            isProcessingMedia = true
            emitState()
            try {
                if (target == "avatar") {
                    val processed = mediaProcessor.processAvatar(uri).getOrThrow()
                    repo.uploadAvatar(uid, processed).getOrThrow()
                } else {
                    val processed = mediaProcessor.processBanner(uri).getOrThrow()
                    repo.uploadBanner(uid, processed).getOrThrow()
                }
                val refreshed = repo.loadProfileMedia(uid).getOrNull()
                myProfileMedia = refreshed
                if (refreshed != null) mediaMemoryCache.put(uid, refreshed)
                emitState()
                resCallback?.success(mapOf("status" to "success"))
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                resCallback?.success(
                    mapOf(
                        "status" to "error",
                        "message" to (e.localizedMessage ?: "Не удалось обработать выбранный файл.")
                    )
                )
            } finally {
                isProcessingMedia = false
                emitState()
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getInitialState" -> {
                result.success(buildStateMap())
            }
            "attemptAutoSignIn" -> {
                autoSignInJob?.cancel()
                autoSignInJob = attemptAutoSignIn(
                    context = activity,
                    credentialManager = credentialManager,
                    onAuthSuccess = {
                        auth?.currentUser?.let { attachAuthenticatedSession(it) }
                        emitState()
                    },
                    onUnauthenticated = {},
                    scope = scope
                )
                result.success(true)
            }
            "signInWithGoogle" -> {
                autoSignInJob?.cancel()
                autoSignInJob = null
                val replied = AtomicBoolean(false)
                onGoogleSignInClicked(
                    context = activity,
                    credentialManager = credentialManager,
                    onAuthSuccess = {
                        auth?.currentUser?.let { user ->
                            currentUid = user.uid
                            currentEmail = user.email
                            currentEmailVerified = user.isEmailVerified
                            attachAuthenticatedSession(user)
                        }
                        emitState()
                        if (replied.compareAndSet(false, true)) {
                            result.success(mapOf("status" to "success"))
                        }
                    },
                    onAuthError = { msg ->
                        if (replied.compareAndSet(false, true)) {
                            result.success(mapOf("status" to "error", "message" to msg))
                        }
                    },
                    scope = scope,
                    onAuthCancelled = {
                        if (replied.compareAndSet(false, true)) {
                            result.success(mapOf("status" to "cancelled"))
                        }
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
                    videoBannerManager.releaseAll()
                    if (isGuestMode) {
                        LocalGuestPrefsStore.setGuestSessionActive(appContext, false)
                        isGuestMode = false
                        detachProfileObservers()
                        detachPrefs()
                        emitState()
                        result.success(true)
                    } else {
                        signOutUser(credentialManager = credentialManager, scope = scope) {
                            detachProfileObservers()
                            detachPrefs()
                            emitState()
                            result.success(true)
                        }
                    }
                }
            }
            "retryProfileSync" -> {
                val user = auth?.currentUser
                if (user != null) {
                    attachAuthenticatedSession(user, forceReload = true)
                }
                result.success(true)
            }
            "updateProfileInfo" -> {
                val uid = currentUid
                val repo = profileRepo
                val displayName = call.argument<String>("displayName") ?: ""
                val bio = call.argument<String>("bio") ?: ""
                if (uid == null || repo == null) {
                    result.success(mapOf("status" to "error", "message" to "Требуется аккаунт Google."))
                    return
                }
                scope.launch {
                    repo.updateDisplayNameAndBio(uid, displayName, bio)
                        .onSuccess { result.success(mapOf("status" to "success")) }
                        .onFailure {
                            result.success(
                                mapOf("status" to "error", "message" to (it.localizedMessage ?: "Ошибка сохранения"))
                            )
                        }
                }
            }
            "pickProfileMedia" -> {
                val target = call.argument<String>("target") ?: "avatar"
                if (currentUid == null) {
                    result.success(mapOf("status" to "error", "message" to "Требуется вход через Google."))
                    return
                }
                if (pendingPickerResult != null) {
                    result.success(mapOf("status" to "busy"))
                    return
                }
                pendingPickerResult = result
                onLaunchMediaPicker(target, target == "banner")
            }
            "clearProfileBanner" -> {
                val uid = currentUid
                val repo = profileRepo
                if (uid == null || repo == null) {
                    result.success(false)
                    return
                }
                scope.launch {
                    repo.clearBanner(uid)
                    val refreshed = repo.loadProfileMedia(uid).getOrNull()
                    myProfileMedia = refreshed
                    if (refreshed != null) mediaMemoryCache.put(uid, refreshed)
                    emitState()
                    result.success(true)
                }
            }
            "searchUsers" -> {
                val query = call.argument<String>("query") ?: ""
                val repo = profileRepo
                if (repo == null || currentUid == null) {
                    result.success(emptyList<Map<String, Any?>>())
                    return
                }
                scope.launch {
                    val found = repo.searchUsers(query).getOrDefault(emptyList())
                    val mapped = found.map { profile ->
                        val cachedMedia = mediaMemoryCache.get(profile.uid)
                            ?: repo.loadProfileMedia(profile.uid).getOrNull()?.also {
                                mediaMemoryCache.put(profile.uid, it)
                            }
                        profile.toBridgeMap(
                            avatarBytes = cachedMedia?.avatarBytes,
                            bannerBytes = null
                        )
                    }
                    result.success(mapped)
                }
            }
            "getUserProfileDetail" -> {
                val uid = call.argument<String>("uid") ?: ""
                val repo = profileRepo
                if (uid.isBlank() || repo == null || currentUid == null) {
                    result.success(null)
                    return
                }
                scope.launch {
                    val triple = repo.getPublicProfileWithMedia(uid).getOrNull()
                    val profile = triple?.first
                    if (profile == null) {
                        result.success(null)
                    } else {
                        val grants = triple.second
                        val media = triple.third
                        if (media != null) {
                            mediaMemoryCache.put(uid, media)
                        }
                        result.success(
                            profile.toBridgeMap(
                                badgeGrants = grants,
                                avatarBytes = media?.avatarBytes,
                                bannerBytes = media?.bannerBytes
                            )
                        )
                    }
                }
            }
            "createVideoBannerTexture" -> {
                val uid = call.argument<String>("uid") ?: ""
                val repo = profileRepo
                if (uid.isBlank() || repo == null) {
                    result.success(-1L)
                    return
                }
                scope.launch {
                    val media = mediaMemoryCache.get(uid)
                        ?: repo.loadProfileMedia(uid).getOrNull()?.also {
                            mediaMemoryCache.put(uid, it)
                        }
                    val bytes = media?.bannerBytes
                    if (media?.bannerKind == "video" && bytes != null && bytes.isNotEmpty()) {
                        val textureId = videoBannerManager.createOrReplaceVideoBanner(uid, bytes)
                        result.success(textureId)
                    } else {
                        result.success(-1L)
                    }
                }
            }
            "disposeVideoBannerTexture" -> {
                val textureId = call.argument<Number>("textureId")?.toLong() ?: -1L
                if (textureId >= 0) {
                    videoBannerManager.releaseTexture(textureId)
                }
                result.success(true)
            }
            "submitNicknameRequest" -> {
                val user = auth?.currentUser
                val repo = profileRepo
                val nickname = call.argument<String>("nickname") ?: ""
                val kind = call.argument<String>("kind") ?: "primary"
                val reason = call.argument<String>("reason")
                if (user == null || repo == null) {
                    result.success(mapOf("status" to "error", "message" to "Требуется аккаунт Google."))
                    return
                }
                scope.launch {
                    repo.submitNicknameRequest(
                        user = user,
                        requesterDisplayName = myProfile?.displayName ?: user.displayName ?: "Слушатель",
                        nicknameRaw = nickname,
                        kind = kind,
                        reasonRaw = reason
                    ).onSuccess {
                        result.success(mapOf("status" to "success"))
                    }.onFailure { err ->
                        result.success(
                            mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка отправки заявки"))
                        )
                    }
                }
            }
            "cancelNicknameRequest" -> {
                val uid = currentUid
                val repo = profileRepo
                val requestId = call.argument<String>("requestId") ?: ""
                if (uid == null || repo == null || requestId.isBlank()) {
                    result.success(false)
                    return
                }
                scope.launch {
                    repo.cancelNicknameRequest(uid, requestId)
                    result.success(true)
                }
            }
            "claimAdminOwnNickname" -> {
                val user = auth?.currentUser
                val repo = profileRepo
                val nickname = call.argument<String>("nickname") ?: ""
                val kind = call.argument<String>("kind") ?: "extra"
                if (user == null || repo == null) {
                    result.success(mapOf("status" to "error", "message" to "Нет активной сессии."))
                    return
                }
                scope.launch {
                    repo.claimAdminOwnNickname(user, nickname, kind)
                        .onSuccess { result.success(mapOf("status" to "success")) }
                        .onFailure { err ->
                            result.success(
                                mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка закрепления никнейма"))
                            )
                        }
                }
            }
            "approveNicknameRequest" -> {
                val user = auth?.currentUser
                val repo = profileRepo
                val requestId = call.argument<String>("requestId") ?: ""
                if (user == null || repo == null || requestId.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Недоступно."))
                    return
                }
                scope.launch {
                    repo.approveNicknameRequest(user, requestId)
                        .onSuccess { result.success(mapOf("status" to "success")) }
                        .onFailure { err ->
                            result.success(
                                mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка одобрения"))
                            )
                        }
                }
            }
            "rejectNicknameRequest" -> {
                val user = auth?.currentUser
                val repo = profileRepo
                val requestId = call.argument<String>("requestId") ?: ""
                val reason = call.argument<String>("rejectionReason") ?: ""
                if (user == null || repo == null || requestId.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Недоступно."))
                    return
                }
                scope.launch {
                    repo.rejectNicknameRequest(user, requestId, reason)
                        .onSuccess { result.success(mapOf("status" to "success")) }
                        .onFailure { err ->
                            result.success(
                                mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка отклонения"))
                            )
                        }
                }
            }
            "grantBadge" -> {
                val user = auth?.currentUser
                val repo = profileRepo
                val targetUid = call.argument<String>("targetUid") ?: ""
                val badgeId = call.argument<String>("badgeId") ?: ""
                val title = call.argument<String>("title")
                val description = call.argument<String>("description")
                val iconKey = call.argument<String>("iconKey")
                if (user == null || repo == null || targetUid.isBlank() || badgeId.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Некорректные параметры."))
                    return
                }
                scope.launch {
                    repo.grantBadge(user, targetUid, badgeId, title, description, iconKey)
                        .onSuccess { result.success(mapOf("status" to "success")) }
                        .onFailure { err ->
                            result.success(
                                mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка выдачи значка"))
                            )
                        }
                }
            }
            "revokeBadge" -> {
                val user = auth?.currentUser
                val repo = profileRepo
                val targetUid = call.argument<String>("targetUid") ?: ""
                val badgeId = call.argument<String>("badgeId") ?: ""
                if (user == null || repo == null || targetUid.isBlank() || badgeId.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Некорректные параметры."))
                    return
                }
                scope.launch {
                    repo.revokeBadge(user, targetUid, badgeId)
                        .onSuccess { result.success(mapOf("status" to "success")) }
                        .onFailure { err ->
                            result.success(
                                mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка отзыва значка"))
                            )
                        }
                }
            }
            "ackUnlockedBadge" -> {
                lastUnlockedBadgeId = null
                emitState()
                result.success(true)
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
                } else {
                    val allIndex = allTracks.indexOfFirst { it.trackKey == trackKey }
                    if (allIndex >= 0) {
                        playbackController.playQueue(allTracks, allIndex, 0L, autoPlay = true)
                    }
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
            "setVolume" -> {
                val normalized = (call.argument<Number>("volume"))?.toDouble()?.coerceIn(0.0, 1.0) ?: 0.5
                val maxVol = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                val targetVol = kotlin.math.round(normalized * maxVol).toInt().coerceIn(0, maxVol)
                audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, targetVol, 0)
                emitState()
                result.success(normalized)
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
            "getAlbumArtPalette" -> {
                val trackKey = call.argument<String>("trackKey")
                val artUri = call.argument<String>("albumArtUri")
                val track = trackKey?.let { trackByKey[it] }
                val cacheKey = trackKey?.takeIf { it.isNotBlank() } ?: artUri
                if (cacheKey.isNullOrBlank()) {
                    result.success(null)
                } else {
                    val cachedPal = paletteCache.get(cacheKey)
                    if (cachedPal != null) {
                        result.success(
                            mapOf(
                                "dominantArgb" to cachedPal.dominantArgb,
                                "deepBottomArgb" to cachedPal.deepBottomArgb,
                                "accentArgb" to cachedPal.accentArgb
                            )
                        )
                    } else {
                        scope.launch {
                            val bytes = artCache.get(cacheKey) ?: audioRepository.loadTrackArtwork(
                                contentUri = track?.contentUri,
                                fallbackAlbumArtUri = artUri ?: track?.albumArtUri,
                                albumTitle = track?.album
                            )?.also { artCache.put(cacheKey, it) }
                            val pal = audioRepository.extractPaletteFromBytes(bytes)
                            paletteCache.put(cacheKey, pal)
                            result.success(
                                mapOf(
                                    "dominantArgb" to pal.dominantArgb,
                                    "deepBottomArgb" to pal.deepBottomArgb,
                                    "accentArgb" to pal.accentArgb
                                )
                            )
                        }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun readNormalizedVolume(): Double {
        val maxVol = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
        val curVol = audioManager.getStreamVolume(AudioManager.STREAM_MUSIC).coerceIn(0, maxVol)
        return curVol.toDouble() / maxVol.toDouble()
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

    private fun trackToMap(track: AudioTrack): Map<String, Any?> = mapOf(
        "trackKey" to track.trackKey,
        "title" to track.title,
        "artist" to track.artist,
        "album" to track.album,
        "durationMs" to track.durationMs,
        "durationLabel" to AziNativeCore.formatDuration(track.durationMs),
        "albumArtUri" to track.albumArtUri,
        "qualityLabel" to track.qualityLabel
    )

    private fun buildStateMap(): Map<String, Any?> {
        val authMode = when {
            currentUid != null -> "google"
            isGuestMode -> "guest"
            else -> "none"
        }
        val activeTrack = currentPlayback.currentTrackKey?.let { key ->
            trackByKey[key] ?: allTracks.firstOrNull { it.trackKey == key }
        }
        val isChiefAdmin = ChiefAdminConfig.isChiefAdminEmail(currentEmail, currentEmailVerified)
        return mapOf(
            "authMode" to authMode,
            "currentUid" to currentUid,
            "userEmail" to currentEmail,
            "isChiefAdmin" to isChiefAdmin,
            "googleSignInAvailable" to isGoogleSignInConfigured(appContext),
            "profileStatus" to profileStatus,
            "profileError" to profileError,
            "isProcessingMedia" to isProcessingMedia,
            "lastUnlockedBadgeId" to lastUnlockedBadgeId,
            "unlockedBadgeNonce" to unlockedBadgeNonce,
            "myProfile" to myProfile?.toBridgeMap(
                badgeGrants = myBadgeGrants,
                avatarBytes = myProfileMedia?.avatarBytes,
                bannerBytes = myProfileMedia?.bannerBytes
            ),
            "myNicknameRequests" to myNicknameRequests.map { it.toBridgeMap() },
            "adminPendingRequests" to if (isChiefAdmin) {
                adminPendingRequests.map { it.toBridgeMap() }
            } else {
                emptyList()
            },
            "badgeCatalog" to BadgeCatalog.PRESETS.map { entry ->
                mapOf(
                    "badgeId" to entry.badgeId,
                    "title" to entry.title,
                    "description" to entry.description,
                    "iconKey" to entry.iconKey
                )
            },
            "darkTheme" to currentPrefs.darkTheme,
            "accentPalette" to currentPrefs.accentPalette,
            "sortOrder" to sortOrder,
            "hasAudioPermission" to hasAudioPermission,
            "isLoadingTracks" to isLoadingTracks,
            "searchQuery" to searchQuery,
            "favoritesOnly" to favoritesOnly,
            "rustLoaded" to AziNativeCore.isLoaded,
            "volume" to readNormalizedVolume(),
            "favoriteTrackKeys" to currentPrefs.favoriteTrackKeys,
            "tracks" to visibleTracks.map(::trackToMap),
            "currentTrack" to activeTrack?.let(::trackToMap),
            "playback" to mapOf(
                "currentTrackKey" to currentPlayback.currentTrackKey,
                "isPlaying" to currentPlayback.isPlaying,
                "positionMs" to currentPlayback.positionMs,
                "durationMs" to currentPlayback.durationMs,
                "shuffleEnabled" to currentPlayback.shuffleEnabled,
                "repeatMode" to currentPlayback.repeatMode,
                "hasActiveQueue" to currentPlayback.hasActiveQueue,
                "disqualifiedBySkip" to currentPlayback.disqualifiedBySkip
            )
        )
    }

    fun release() {
        runCatching { appContext.contentResolver.unregisterContentObserver(volumeObserver) }
        videoBannerManager.releaseAll()
        autoSignInJob?.cancel()
        authJob?.cancel()
        prefsJob?.cancel()
        profileJob?.cancel()
        badgesJob?.cancel()
        myReqJob?.cancel()
        adminReqJob?.cancel()
        playbackJob?.cancel()
        listenDoneJob?.cancel()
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
