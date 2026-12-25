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
import android.util.Base64
import android.util.Log
import android.util.LruCache
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.credentials.CredentialManager
import com.example.BuildConfig
import com.example.R
import com.example.auth.attemptAutoSignIn
import com.example.auth.authStateFlow
import com.example.auth.getFirebaseAuthOrNull
import com.example.auth.isGoogleSignInConfigured
import com.example.auth.onGoogleSignInClicked
import com.example.auth.signOutUser
import android.content.Intent
import com.example.data.AppUpdateChecker
import com.example.data.ArtworkPalette
import com.example.data.AuthenticatedPrefsStore
import com.example.data.ChatAudioPlayer
import com.example.data.ChatRepository
import com.example.data.FriendCallManager
import com.example.data.LocalAudioRepository
import com.example.data.LocalGuestPrefsStore
import com.example.data.OnlineMusicClient
import com.example.data.OnlineTrackResult
import com.example.data.PrefsStore
import com.example.data.ProcessedBanner
import com.example.data.ProfileMediaProcessor
import com.example.data.ScreenShareManager
import com.example.data.SpotifyAuthManager
import com.example.data.SyncLrcClient
import com.example.data.SyncLrcFetchResult
import com.example.data.UserProfileRepository
import com.example.data.VoiceNoteRecorder
import java.io.File
import com.example.model.AudioTrack
import com.example.model.BadgeCatalog
import com.example.model.ChatConversationRecord
import com.example.model.ChatRequestRecord
import com.example.model.ChiefAdminConfig
import com.example.model.CustomEmojiRecord
import com.example.model.MessageReportRecord
import com.example.model.NicknameRequest
import com.example.model.PendingProfileMediaItem
import com.example.model.ProfileBadgeGrant
import com.example.model.ProfileMediaPayload
import com.example.model.PublicProfile
import com.example.model.ShortNicknameAccessRequest
import com.example.model.UserPrefs
import com.example.model.VoiceCallRecord
import com.example.player.AziAudioEffectsManager
import com.example.player.AziPlaybackService
import com.example.player.PlaybackController
import com.example.player.PlaybackSnapshot
import com.example.rust.AziNativeCore
import com.example.util.CrashShield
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
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.util.Collections
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean

class AziFlutterBridge(
    private val activity: Activity,
    messenger: BinaryMessenger,
    textureRegistry: TextureRegistry,
    private val onLaunchMediaPicker: (target: String, allowVideo: Boolean) -> Unit,
    private val onLaunchScreenCapture: (Intent) -> Unit = {}
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val appContext = activity.applicationContext
    private val scope = CoroutineScope(
        SupervisorJob() + Dispatchers.Main.immediate + CrashShield.coroutineExceptionHandler
    )
    private val audioRepository = LocalAudioRepository(appContext)
    private val playbackController = PlaybackController(appContext).apply {
        crossfadeSec = 0
    }
    private val audioEffects: AziAudioEffectsManager = AziAudioEffectsManager(appContext).also { fx ->
        playbackController.crossfadeSec = fx.crossfadeSec
        AziPlaybackService.applyCrossfadeSec(fx.crossfadeSec)
        AziPlaybackService.applySkipSilence(fx.skipSilenceEnabled)
        AziPlaybackService.onActiveSessionChanged = { newSessionId: Int ->
            scope.launch {
                fx.attachSessionIfNeeded(newSessionId)
            }
        }
    }
    private val mediaProcessor = ProfileMediaProcessor(appContext)
    private val syncLrcClient = SyncLrcClient(File(appContext.filesDir, "lyrics_cache"))
    private val updateChecker = AppUpdateChecker(appContext)
    private val onlineMusicClient = OnlineMusicClient(appContext)
    private val spotifyAuth = SpotifyAuthManager(appContext)
    private val voiceRecorder = VoiceNoteRecorder(appContext)
    private val chatAudioPlayer = ChatAudioPlayer(appContext)
    private val friendCallManager = FriendCallManager(appContext)
    private val videoBannerManager = VideoBannerTextureManager(appContext, textureRegistry)
    private val credentialManager = CredentialManager.create(activity)
    private var onlineTracksCache: List<OnlineTrackResult> = emptyList()
    @Volatile private var remoteScreenFrameBytes: ByteArray? = null
    @Volatile private var remoteScreenActive: Boolean = false
    @Volatile private var localScreenSharing: Boolean = false
    private var screenShareManager: ScreenShareManager? = null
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
    private val chatRepo: ChatRepository? = firestore?.let { db ->
        val a = auth
        if (a != null) ChatRepository(appContext, db, a) else ChatRepository(appContext, db)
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
    private val peerProfileCache = ConcurrentHashMap<String, PublicProfile>()
    private val lyricsMemoryCache = object : LruCache<String, SyncLrcFetchResult>(48) {}

    private var prefsStore: PrefsStore? = null
    private var prefsJob: Job? = null
    private var profileJob: Job? = null
    private var badgesJob: Job? = null
    private var myReqJob: Job? = null
    private var myShortNickJob: Job? = null
    private var adminReqJob: Job? = null
    private var adminShortNickJob: Job? = null
    private var adminPendingMediaJob: Job? = null
    private var authJob: Job? = null
    private var autoSignInJob: Job? = null
    private var sessionInitJob: Job? = null
    private var playbackJob: Job? = null
    private var listenDoneJob: Job? = null

    // Chat observers
    private var chatIncomingJob: Job? = null
    private var chatOutgoingJob: Job? = null
    private var chatListJob: Job? = null
    private var chatMessagesJob: Job? = null
    private var approvedEmojisJob: Job? = null
    private var myEmojisJob: Job? = null
    private var adminEmojisJob: Job? = null
    private var adminReportsJob: Job? = null
    private var voiceTimerJob: Job? = null
    private var myCallsJob: Job? = null
    private var callFramesJob: Job? = null
    private var callTimerJob: Job? = null
    private var sleepTimerJob: Job? = null
    private var sleepTimerEndMs: Long = 0L
    private var sleepTimerEndOfTrack: Boolean = false
    private var sleepTimerRemainingSec: Int = 0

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

    // Profile & Moderation state
    private var profileStatus: String = "none" // none | loading | ready | error | guest
    private var profileError: String? = null
    private var myProfile: PublicProfile? = null
    private var myBadgeGrants: List<ProfileBadgeGrant> = emptyList()
    private var myProfileMedia: ProfileMediaPayload? = null
    private var myPendingMedia: PendingProfileMediaItem? = null
    private var myNicknameRequests: List<NicknameRequest> = emptyList()
    private var myShortNickAccessRequests: List<ShortNicknameAccessRequest> = emptyList()
    private var adminPendingRequests: List<NicknameRequest> = emptyList()
    private var adminPendingShortNickRequests: List<ShortNicknameAccessRequest> = emptyList()
    private var adminPendingMediaItems: List<PendingProfileMediaItem> = emptyList()
    private var pendingPickerResult: MethodChannel.Result? = null
    private var pendingEmojiTitle: String? = null
    private var pendingChatVideoContext: Pair<String, String>? = null // (chatId, peerUid)
    private var pendingRecordPermissionResult: MethodChannel.Result? = null
    private var pendingRecordAudioAction: String = "voice" // voice | start_call | accept_call
    private var pendingCallArgs: Triple<String, String, String>? = null
    private var isProcessingMedia: Boolean = false
    private var lastUnlockedBadgeId: String? = null
    private var unlockedBadgeNonce: Long = 0L

    // Chat & E2EE state
    private var chatKeysReady: Boolean = false
    private var incomingChatRequests: List<ChatRequestRecord> = emptyList()
    private var outgoingChatRequests: List<ChatRequestRecord> = emptyList()
    private var myChats: List<ChatConversationRecord> = emptyList()
    private var activeChatId: String? = null
    private var activeChatPeerUid: String? = null
    private var activeChatFingerprint: String = ""
    private var activeChatMessages: List<Map<String, Any?>> = emptyList()
    private var approvedCustomEmojis: List<CustomEmojiRecord> = emptyList()
    private var myCustomEmojis: List<CustomEmojiRecord> = emptyList()
    private var adminPendingCustomEmojis: List<CustomEmojiRecord> = emptyList()
    private var adminMessageReports: List<MessageReportRecord> = emptyList()

    // Voice recording & playback state
    private var isRecordingVoice: Boolean = false
    private var recordingElapsedMs: Long = 0L
    private var playingVoiceMessageId: String? = null
    private var voicePlaybackPosMs: Int = 0
    private var voicePlaybackDurMs: Int = 0L.toInt()
    private var isVoicePlaying: Boolean = false

    // Friend-to-friend E2EE voice call state
    private var activeCallRecord: VoiceCallRecord? = null
    private var incomingCallRecord: VoiceCallRecord? = null
    private var activeCallAudioRunningId: String? = null
    private var callMuted: Boolean = false
    private var callSpeaker: Boolean = false
    private var callFingerprint: String = ""
    private var callDurationSec: Int = 0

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
        playbackController.onTrackStarted = { key ->
            audioEffects.recordTrackStarted(key)
            audioEffects.attachSessionIfNeeded(AziPlaybackService.currentAudioSessionId)
            emitState()
        }
        playbackController.onTrackTransitionForSleep = {
            if (sleepTimerEndOfTrack) {
                clearSleepTimerInternal(restoreVolume = true)
                emitState()
                true
            } else {
                false
            }
        }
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
                        detachChatObservers()
                        attachGuestSession()
                    } else {
                        currentUid = null
                        currentEmail = null
                        currentEmailVerified = false
                        detachProfileObservers()
                        detachChatObservers()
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
                if (snap.isPlaying) {
                    audioEffects.attachSessionIfNeeded(AziPlaybackService.currentAudioSessionId)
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
        sessionInitJob?.cancel()
        sessionInitJob = scope.launch {
            // Ensure Firebase Auth token is fresh before attaching Firestore snapshot queries (fixes PERMISSION_DENIED on re-entry)
            runCatching { user.getIdToken(false).await() }
            if (auth?.currentUser?.uid != user.uid) return@launch
            attachPrefsStore(AuthenticatedPrefsStore(db, user.uid), user.email)
            attachProfileObservers(user)
            attachChatObservers(user)
            onAudioPermissionResult(checkAudioPermission())
        }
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
        sessionInitJob?.cancel()
        sessionInitJob = null
        prefsJob?.cancel()
        prefsJob = null
        prefsStore = null
        restoredInitialQueue = false
    }

    private fun detachProfileObservers() {
        activeSessionUid = null
        sessionInitJob?.cancel()
        sessionInitJob = null
        profileJob?.cancel()
        badgesJob?.cancel()
        myReqJob?.cancel()
        myShortNickJob?.cancel()
        adminReqJob?.cancel()
        adminShortNickJob?.cancel()
        adminPendingMediaJob?.cancel()
        profileJob = null
        badgesJob = null
        myReqJob = null
        myShortNickJob = null
        adminReqJob = null
        adminShortNickJob = null
        adminPendingMediaJob = null
        profileStatus = "none"
        profileError = null
        myProfile = null
        myBadgeGrants = emptyList()
        myProfileMedia = null
        myPendingMedia = null
        myNicknameRequests = emptyList()
        myShortNickAccessRequests = emptyList()
        adminPendingRequests = emptyList()
        adminPendingShortNickRequests = emptyList()
        adminPendingMediaItems = emptyList()
    }

    private fun detachChatObservers() {
        chatIncomingJob?.cancel()
        chatOutgoingJob?.cancel()
        chatListJob?.cancel()
        chatMessagesJob?.cancel()
        approvedEmojisJob?.cancel()
        myEmojisJob?.cancel()
        adminEmojisJob?.cancel()
        adminReportsJob?.cancel()
        voiceTimerJob?.cancel()
        myCallsJob?.cancel()
        stopCallEngine()
        voiceRecorder.cancelRecording()
        chatAudioPlayer.stop()
        chatIncomingJob = null
        chatOutgoingJob = null
        chatListJob = null
        chatMessagesJob = null
        approvedEmojisJob = null
        myEmojisJob = null
        adminEmojisJob = null
        adminReportsJob = null
        voiceTimerJob = null
        myCallsJob = null
        chatKeysReady = false
        incomingChatRequests = emptyList()
        outgoingChatRequests = emptyList()
        myChats = emptyList()
        activeChatId = null
        activeChatPeerUid = null
        activeChatFingerprint = ""
        activeChatMessages = emptyList()
        approvedCustomEmojis = emptyList()
        myCustomEmojis = emptyList()
        adminPendingCustomEmojis = emptyList()
        adminMessageReports = emptyList()
        isRecordingVoice = false
        recordingElapsedMs = 0L
        playingVoiceMessageId = null
        isVoicePlaying = false
        activeCallRecord = null
        incomingCallRecord = null
        callMuted = false
        callSpeaker = false
        callFingerprint = ""
        callDurationSec = 0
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
        myShortNickJob?.cancel()
        adminReqJob?.cancel()
        adminShortNickJob?.cancel()
        adminPendingMediaJob?.cancel()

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
                peerProfileCache[user.uid] = initialProfile
                profileStatus = "ready"
                profileError = null
                emitState()
            }

            launch {
                val media = repo.loadProfileMedia(user.uid).getOrNull()
                myProfileMedia = media
                if (media != null) mediaMemoryCache.put(user.uid, media)
                myPendingMedia = repo.loadOwnPendingProfileMedia(user.uid).getOrNull()
                emitState()
            }

            repo.observePublicProfile(user.uid)
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    if (auth?.currentUser?.uid == user.uid) {
                        profileStatus = "error"
                        profileError = (fsErr ?: error).localizedMessage ?: "Поток профиля прерван."
                        emitState()
                    }
                }
                .collect { profile ->
                    if (profile != null) {
                        val oldAvatarTs = myProfile?.avatarUpdatedAt
                        val oldBannerTs = myProfile?.bannerUpdatedAt
                        val oldPendingFlag = myProfile?.hasPendingMedia
                        myProfile = profile
                        peerProfileCache[user.uid] = profile
                        profileStatus = "ready"
                        profileError = null
                        if (oldAvatarTs != profile.avatarUpdatedAt ||
                            oldBannerTs != profile.bannerUpdatedAt ||
                            oldPendingFlag != profile.hasPendingMedia
                        ) {
                            launch {
                                val refreshed = repo.loadProfileMedia(user.uid).getOrNull()
                                myProfileMedia = refreshed
                                if (refreshed != null) mediaMemoryCache.put(user.uid, refreshed)
                                myPendingMedia = if (profile.hasPendingMedia) {
                                    repo.loadOwnPendingProfileMedia(user.uid).getOrNull()
                                } else {
                                    null
                                }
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

        myShortNickJob = scope.launch {
            repo.observeMyShortNickAccessRequests(user.uid).collect { reqs ->
                myShortNickAccessRequests = reqs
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
            adminShortNickJob = scope.launch {
                repo.observePendingShortNickAccessForAdmin().collect { pending ->
                    adminPendingShortNickRequests = pending
                    emitState()
                }
            }
            adminPendingMediaJob = scope.launch {
                repo.observePendingProfileMediaForAdmin().collect { pending ->
                    adminPendingMediaItems = pending
                    emitState()
                }
            }
        }
    }

    private fun attachChatObservers(user: FirebaseUser) {
        val cRepo = chatRepo ?: return
        val pRepo = profileRepo
        chatIncomingJob?.cancel()
        chatOutgoingJob?.cancel()
        chatListJob?.cancel()
        approvedEmojisJob?.cancel()
        myEmojisJob?.cancel()
        adminEmojisJob?.cancel()
        adminReportsJob?.cancel()

        scope.launch {
            val res = cRepo.ensureChatKeysPublished(user.uid)
            chatKeysReady = res.isSuccess
            emitState()
        }

        chatIncomingJob = scope.launch {
            cRepo.observeIncomingChatRequests(user.uid).collect { list ->
                incomingChatRequests = list
                emitState()
            }
        }
        chatOutgoingJob = scope.launch {
            cRepo.observeOutgoingChatRequests(user.uid).collect { list ->
                outgoingChatRequests = list
                emitState()
            }
        }
        chatListJob = scope.launch {
            cRepo.observeMyChats(user.uid).collect { list ->
                myChats = list
                if (pRepo != null) {
                    launch {
                        for (chat in list) {
                            val peerUid = chat.participantUids.firstOrNull { it != user.uid } ?: continue
                            if (!peerProfileCache.containsKey(peerUid)) {
                                pRepo.getPublicProfileWithMedia(peerUid).getOrNull()?.let { triple ->
                                    triple.first?.let { peerProfileCache[peerUid] = it }
                                    triple.third?.let { mediaMemoryCache.put(peerUid, it) }
                                }
                            }
                        }
                        emitState()
                    }
                } else {
                    emitState()
                }
            }
        }
        approvedEmojisJob = scope.launch {
            cRepo.observeApprovedCustomEmojis().collect { list ->
                approvedCustomEmojis = list
                emitState()
            }
        }
        myEmojisJob = scope.launch {
            cRepo.observeMyCustomEmojis(user.uid).collect { list ->
                myCustomEmojis = list
                emitState()
            }
        }

        if (ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified)) {
            adminEmojisJob = scope.launch {
                cRepo.observePendingCustomEmojisForAdmin().collect { list ->
                    adminPendingCustomEmojis = list
                    emitState()
                }
            }
            adminReportsJob = scope.launch {
                cRepo.observeMessageReportsForAdmin().collect { list ->
                    adminMessageReports = list
                    emitState()
                }
            }
        }

        myCallsJob?.cancel()
        myCallsJob = scope.launch {
            cRepo.observeMyCalls(user.uid).collect { calls ->
                val nowMs = System.currentTimeMillis()
                val liveActive = calls.firstOrNull { it.status == "active" }
                val liveOutgoing = calls.firstOrNull {
                    it.status == "ringing" &&
                        it.callerUid == user.uid &&
                        (nowMs - (it.createdAt?.toDate()?.time ?: nowMs)) < 120_000L
                }
                val liveIncoming = calls.firstOrNull {
                    it.status == "ringing" &&
                        it.calleeUid == user.uid &&
                        (nowMs - (it.createdAt?.toDate()?.time ?: nowMs)) < 120_000L
                }

                val currentTarget = liveActive ?: liveOutgoing
                activeCallRecord = currentTarget
                incomingCallRecord = if (liveActive == null) liveIncoming else null

                val trackPeerUid = (currentTarget ?: liveIncoming)?.let { c ->
                    if (c.callerUid == user.uid) c.calleeUid else c.callerUid
                }
                if (!trackPeerUid.isNullOrBlank()) {
                    if (pRepo != null && !peerProfileCache.containsKey(trackPeerUid)) {
                        launch {
                            pRepo.getPublicProfileWithMedia(trackPeerUid).getOrNull()?.let { triple ->
                                triple.first?.let { peerProfileCache[trackPeerUid] = it }
                                triple.third?.let { mediaMemoryCache.put(trackPeerUid, it) }
                            }
                            emitState()
                        }
                    }
                    if (callFingerprint.isBlank()) {
                        launch {
                            callFingerprint = cRepo.computeSafetyFingerprint(user.uid, trackPeerUid)
                            emitState()
                        }
                    }
                } else {
                    callFingerprint = ""
                }

                if (liveActive != null) {
                    val cId = liveActive.callId.ifBlank { liveActive.id }
                    val myServerMuted = if (liveActive.callerUid == user.uid) liveActive.callerMuted else liveActive.calleeMuted
                    callMuted = myServerMuted
                    friendCallManager.setMuted(myServerMuted)
                    if (activeCallAudioRunningId != cId) {
                        startCallAudioPipeline(user.uid, liveActive)
                    }
                } else {
                    stopCallEngine()
                }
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

    fun onRecordAudioPermissionResult(granted: Boolean) {
        val cb = pendingRecordPermissionResult
        val action = pendingRecordAudioAction
        val args = pendingCallArgs
        pendingRecordPermissionResult = null
        pendingRecordAudioAction = "voice"
        pendingCallArgs = null
        if (!granted) {
            val msg = if (action == "voice") {
                "Нужен доступ к микрофону для записи голосовых сообщений."
            } else {
                "Нужен доступ к микрофону для звонков друзьям."
            }
            cb?.success(mapOf("status" to "denied", "message" to msg))
            return
        }
        when (action) {
            "start_call" -> {
                if (args != null) {
                    launchStartFriendCall(args.first, args.second, args.third, cb)
                } else {
                    cb?.success(mapOf("status" to "error", "message" to "Параметры звонка утеряны."))
                }
            }
            "accept_call" -> {
                val callId = args?.third.orEmpty()
                if (callId.isNotBlank()) {
                    launchAcceptIncomingCall(callId, cb)
                } else {
                    cb?.success(mapOf("status" to "error", "message" to "Звонок не найден."))
                }
            }
            else -> startVoiceRecorderNow(cb)
        }
    }

    private fun startVoiceRecorderNow(cb: MethodChannel.Result?) {
        val res = voiceRecorder.startRecording()
        if (res.isSuccess) {
            isRecordingVoice = true
            recordingElapsedMs = 0L
            voiceTimerJob?.cancel()
            voiceTimerJob = scope.launch {
                while (isActive && voiceRecorder.isRecording) {
                    recordingElapsedMs = voiceRecorder.currentElapsedMs()
                    emitState()
                    delay(120L)
                }
            }
            emitState()
            cb?.success(mapOf("status" to "recording"))
        } else {
            isRecordingVoice = false
            emitState()
            cb?.success(mapOf("status" to "error", "message" to (res.exceptionOrNull()?.localizedMessage ?: "Не удалось запустить запись.")))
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
        val emojiTitle = pendingEmojiTitle
        pendingEmojiTitle = null
        val chatVideoCtx = pendingChatVideoContext
        pendingChatVideoContext = null

        val user = auth?.currentUser
        val uid = currentUid
        val repo = profileRepo
        val cRepo = chatRepo
        if (uri == null) {
            resCallback?.success(mapOf("status" to "cancelled"))
            return
        }
        if (user == null || uid == null || repo == null) {
            resCallback?.success(mapOf("status" to "error", "message" to "Требуется вход через Google."))
            return
        }

        scope.launch {
            isProcessingMedia = true
            emitState()
            try {
                when (target) {
                    "custom_emoji" -> {
                        if (cRepo == null) error("Сервис чата недоступен.")
                        val processed = mediaProcessor.processCustomEmoji(uri).getOrThrow()
                        cRepo.submitCustomEmoji(
                            user = user,
                            creatorDisplayName = myProfile?.displayName ?: user.displayName ?: "Слушатель",
                            titleRaw = emojiTitle ?: "Эмодзи",
                            emoji = processed
                        ).getOrThrow()
                        resCallback?.success(mapOf("status" to "pending_review"))
                    }
                    "chat_video" -> {
                        if (cRepo == null || chatVideoCtx == null) error("Чат не выбран.")
                        val processed = mediaProcessor.processChatVideo(uri).getOrThrow()
                        cRepo.sendEncryptedMessage(
                            myUid = uid,
                            peerUid = chatVideoCtx.second,
                            chatId = chatVideoCtx.first,
                            kind = "video",
                            text = "",
                            mediaBytes = processed.bytes,
                            mediaMimeType = processed.mimeType,
                            mediaDurationMs = processed.durationMs
                        ).getOrThrow()
                        resCallback?.success(mapOf("status" to "success"))
                    }
                    "avatar" -> {
                        val processed = mediaProcessor.processAvatar(uri).getOrThrow()
                        val display = myProfile?.displayName ?: user.displayName ?: "Слушатель"
                        val immediate = repo.uploadAvatar(uid, display, processed).getOrThrow()
                        val refreshed = repo.loadProfileMedia(uid).getOrNull()
                        myProfileMedia = refreshed
                        if (refreshed != null) mediaMemoryCache.put(uid, refreshed)
                        myPendingMedia = if (!immediate) repo.loadOwnPendingProfileMedia(uid).getOrNull() else null
                        emitState()
                        resCallback?.success(mapOf("status" to if (immediate) "success" else "pending_review"))
                    }
                    else -> {
                        val processed = mediaProcessor.processBanner(uri).getOrThrow()
                        val display = myProfile?.displayName ?: user.displayName ?: "Слушатель"
                        val immediate = repo.uploadBanner(uid, display, processed).getOrThrow()
                        val refreshed = repo.loadProfileMedia(uid).getOrNull()
                        myProfileMedia = refreshed
                        if (refreshed != null) mediaMemoryCache.put(uid, refreshed)
                        myPendingMedia = if (!immediate) repo.loadOwnPendingProfileMedia(uid).getOrNull() else null
                        emitState()
                        resCallback?.success(mapOf("status" to if (immediate) "success" else "pending_review"))
                    }
                }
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
                val existingUser = auth?.currentUser
                if (existingUser != null) {
                    currentUid = existingUser.uid
                    currentEmail = existingUser.email
                    currentEmailVerified = existingUser.isEmailVerified
                    attachAuthenticatedSession(existingUser)
                    emitState()
                    result.success(true)
                    return
                }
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
                        detachChatObservers()
                        detachPrefs()
                        emitState()
                        result.success(true)
                    } else {
                        signOutUser(
                            context = appContext,
                            credentialManager = credentialManager,
                            scope = scope,
                            beforeSignOut = {
                                detachProfileObservers()
                                detachChatObservers()
                                detachPrefs()
                            },
                            onSignOutComplete = {
                                emitState()
                                result.success(true)
                            }
                        )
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
                    myPendingMedia = repo.loadOwnPendingProfileMedia(uid).getOrNull()
                    emitState()
                    result.success(true)
                }
            }
            "approvePendingProfileMedia" -> {
                val user = auth?.currentUser
                val repo = profileRepo
                val targetUid = call.argument<String>("targetUid") ?: ""
                if (user == null || repo == null || targetUid.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Некорректные параметры."))
                    return
                }
                scope.launch {
                    repo.approvePendingProfileMedia(user, targetUid)
                        .onSuccess {
                            mediaMemoryCache.remove(targetUid)
                            result.success(mapOf("status" to "success"))
                        }
                        .onFailure { err ->
                            result.success(mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка одобрения медиа")))
                        }
                }
            }
            "rejectPendingProfileMedia" -> {
                val user = auth?.currentUser
                val repo = profileRepo
                val targetUid = call.argument<String>("targetUid") ?: ""
                val reason = call.argument<String>("rejectionReason") ?: ""
                if (user == null || repo == null || targetUid.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Некорректные параметры."))
                    return
                }
                scope.launch {
                    repo.rejectPendingProfileMedia(user, targetUid, reason)
                        .onSuccess { result.success(mapOf("status" to "success")) }
                        .onFailure { err ->
                            result.success(mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка отклонения медиа")))
                        }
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
                        peerProfileCache[profile.uid] = profile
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
                        peerProfileCache[uid] = profile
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
            "createChatMediaTexture" -> {
                val cacheKey = call.argument<String>("cacheKey") ?: "chat_media"
                val mediaB64 = call.argument<String>("mediaB64") ?: ""
                val muted = call.argument<Boolean>("muted") ?: false
                val looping = call.argument<Boolean>("looping") ?: false
                if (mediaB64.isBlank()) {
                    result.success(-1L)
                    return
                }
                scope.launch {
                    val bytes = runCatching { Base64.decode(mediaB64, Base64.DEFAULT) }.getOrNull()
                    if (bytes == null || bytes.isEmpty()) {
                        result.success(-1L)
                    } else {
                        val textureId = videoBannerManager.createOrReplaceVideoBanner(
                            cacheKey = cacheKey,
                            videoBytes = bytes,
                            muted = muted,
                            looping = looping
                        )
                        result.success(textureId)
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
            "submitShortNicknameAccessRequest" -> {
                val user = auth?.currentUser
                val repo = profileRepo
                val reason = call.argument<String>("reason") ?: ""
                if (user == null || repo == null) {
                    result.success(mapOf("status" to "error", "message" to "Требуется аккаунт Google."))
                    return
                }
                scope.launch {
                    repo.submitShortNicknameAccessRequest(
                        user = user,
                        displayName = myProfile?.displayName ?: user.displayName ?: "Слушатель",
                        reasonRaw = reason
                    ).onSuccess {
                        result.success(mapOf("status" to "success"))
                    }.onFailure { err ->
                        result.success(mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка отправки запроса")))
                    }
                }
            }
            "cancelShortNickAccessRequest" -> {
                val uid = currentUid
                val repo = profileRepo
                val requestId = call.argument<String>("requestId") ?: ""
                if (uid == null || repo == null || requestId.isBlank()) {
                    result.success(false)
                    return
                }
                scope.launch {
                    repo.cancelShortNickAccessRequest(uid, requestId)
                    result.success(true)
                }
            }
            "approveShortNickAccessRequest" -> {
                val user = auth?.currentUser
                val repo = profileRepo
                val requestId = call.argument<String>("requestId") ?: ""
                if (user == null || repo == null || requestId.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Недоступно."))
                    return
                }
                scope.launch {
                    repo.approveShortNickAccessRequest(user, requestId)
                        .onSuccess { result.success(mapOf("status" to "success")) }
                        .onFailure { err ->
                            result.success(mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка одобрения")))
                        }
                }
            }
            "rejectShortNickAccessRequest" -> {
                val user = auth?.currentUser
                val repo = profileRepo
                val requestId = call.argument<String>("requestId") ?: ""
                val reason = call.argument<String>("rejectionReason") ?: ""
                if (user == null || repo == null || requestId.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Недоступно."))
                    return
                }
                scope.launch {
                    repo.rejectShortNickAccessRequest(user, requestId, reason)
                        .onSuccess { result.success(mapOf("status" to "success")) }
                        .onFailure { err ->
                            result.success(mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка отклонения")))
                        }
                }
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
            "setUserVerified" -> {
                val user = auth?.currentUser
                val repo = profileRepo
                val targetUid = call.argument<String>("targetUid") ?: ""
                val verified = call.argument<Boolean>("verified") ?: false
                if (user == null || repo == null || targetUid.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Некорректные параметры."))
                    return
                }
                scope.launch {
                    repo.setUserVerified(user, targetUid, verified)
                        .onSuccess { result.success(mapOf("status" to "success")) }
                        .onFailure { err ->
                            result.success(mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка обновления статуса")))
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
            // === SyncLRC Lyrics ===
            "fetchTrackLyrics" -> {
                val title = call.argument<String>("title") ?: ""
                val artist = call.argument<String>("artist") ?: ""
                val album = call.argument<String>("album") ?: ""
                val durationMs = call.argument<Number>("durationMs")?.toLong() ?: 0L
                val cacheKey = "${title.lowercase()}|${artist.lowercase()}|$durationMs"
                val cached = lyricsMemoryCache.get(cacheKey)
                if (cached != null) {
                    result.success(
                        mapOf(
                            "ok" to cached.ok,
                            "sourceTrack" to cached.sourceTrack,
                            "sourceArtist" to cached.sourceArtist,
                            "parsedJson" to cached.parsedJson,
                            "error" to cached.error
                        )
                    )
                    return
                }
                scope.launch {
                    val res = syncLrcClient.fetchWordSyncedLyrics(title, artist, album, durationMs)
                    if (res.ok) {
                        lyricsMemoryCache.put(cacheKey, res)
                    }
                    result.success(
                        mapOf(
                            "ok" to res.ok,
                            "sourceTrack" to res.sourceTrack,
                            "sourceArtist" to res.sourceArtist,
                            "parsedJson" to res.parsedJson,
                            "error" to res.error
                        )
                    )
                }
            }
            // === E2EE Chat & Messenger ===
            "sendChatRequest" -> {
                val cRepo = chatRepo
                val pRepo = profileRepo
                val me = myProfile
                val targetUid = call.argument<String>("targetUid") ?: ""
                if (cRepo == null || pRepo == null || me == null || targetUid.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Требуется авторизованный профиль."))
                    return
                }
                scope.launch {
                    val targetProfile = peerProfileCache[targetUid]
                        ?: pRepo.getPublicProfileWithMedia(targetUid).getOrNull()?.first
                    if (targetProfile == null) {
                        result.success(mapOf("status" to "error", "message" to "Профиль пользователя не найден."))
                        return@launch
                    }
                    cRepo.sendChatRequestByUid(me, targetProfile)
                        .onSuccess { chatId -> result.success(mapOf("status" to "success", "chatId" to chatId)) }
                        .onFailure { err ->
                            result.success(mapOf("status" to "error", "message" to formatChatError(err, "Ошибка отправки заявки")))
                        }
                }
            }
            "acceptChatRequest" -> {
                val uid = currentUid
                val cRepo = chatRepo
                val requestId = call.argument<String>("requestId") ?: ""
                if (uid == null || cRepo == null || requestId.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Недоступно."))
                    return
                }
                scope.launch {
                    cRepo.acceptChatRequest(uid, requestId)
                        .onSuccess { chatId -> result.success(mapOf("status" to "success", "chatId" to chatId)) }
                        .onFailure { err ->
                            result.success(mapOf("status" to "error", "message" to formatChatError(err, "Ошибка принятия заявки")))
                        }
                }
            }
            "rejectChatRequest" -> {
                val uid = currentUid
                val cRepo = chatRepo
                val requestId = call.argument<String>("requestId") ?: ""
                if (uid == null || cRepo == null || requestId.isBlank()) {
                    result.success(false)
                    return
                }
                scope.launch {
                    cRepo.rejectChatRequest(uid, requestId)
                    result.success(true)
                }
            }
            "openChatRoom" -> {
                val uid = currentUid
                val cRepo = chatRepo
                val chatId = call.argument<String>("chatId") ?: ""
                val peerUid = call.argument<String>("peerUid") ?: ""
                if (uid == null || cRepo == null || chatId.isBlank() || peerUid.isBlank()) {
                    result.success(false)
                    return
                }
                chatMessagesJob?.cancel()
                activeChatId = chatId
                activeChatPeerUid = peerUid
                activeChatMessages = emptyList()
                activeChatFingerprint = ""
                emitState()

                scope.launch {
                    activeChatFingerprint = cRepo.computeSafetyFingerprint(uid, peerUid)
                    emitState()
                }
                chatMessagesJob = scope.launch {
                    cRepo.observeDecryptedMessages(uid, peerUid, chatId).collect { messages ->
                        activeChatMessages = messages
                        emitState()
                    }
                }
                result.success(true)
            }
            "closeChatRoom" -> {
                chatMessagesJob?.cancel()
                chatMessagesJob = null
                voiceTimerJob?.cancel()
                voiceRecorder.cancelRecording()
                isRecordingVoice = false
                recordingElapsedMs = 0L
                chatAudioPlayer.stop { playingId, pos, dur, isPl ->
                    playingVoiceMessageId = playingId
                    voicePlaybackPosMs = pos
                    voicePlaybackDurMs = dur
                    isVoicePlaying = isPl
                }
                activeChatId = null
                activeChatPeerUid = null
                activeChatFingerprint = ""
                activeChatMessages = emptyList()
                emitState()
                result.success(true)
            }
            "sendChatTextMessage" -> {
                val uid = currentUid
                val cRepo = chatRepo
                val chatId = call.argument<String>("chatId") ?: ""
                val peerUid = call.argument<String>("peerUid") ?: ""
                val text = call.argument<String>("text") ?: ""
                if (uid == null || cRepo == null || chatId.isBlank() || peerUid.isBlank() || text.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Пустое сообщение или нет сессии."))
                    return
                }
                scope.launch {
                    cRepo.sendEncryptedMessage(
                        myUid = uid,
                        peerUid = peerUid,
                        chatId = chatId,
                        kind = "text",
                        text = text.trim(),
                        mediaBytes = null,
                        mediaMimeType = "",
                        mediaDurationMs = 0L
                    ).onSuccess {
                        result.success(mapOf("status" to "success"))
                    }.onFailure { err ->
                        result.success(mapOf("status" to "error", "message" to formatChatError(err, "Ошибка шифрования/отправки")))
                    }
                }
            }
            "startVoiceRecording" -> {
                if (ContextCompat.checkSelfPermission(appContext, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                    pendingRecordAudioAction = "voice"
                    pendingCallArgs = null
                    pendingRecordPermissionResult = result
                    ActivityCompat.requestPermissions(
                        activity,
                        arrayOf(Manifest.permission.RECORD_AUDIO),
                        REQ_RECORD_AUDIO_PERMISSION
                    )
                    return
                }
                startVoiceRecorderNow(result)
            }
            "stopAndSendVoiceMessage" -> {
                val uid = currentUid
                val cRepo = chatRepo
                val chatId = call.argument<String>("chatId") ?: ""
                val peerUid = call.argument<String>("peerUid") ?: ""
                voiceTimerJob?.cancel()
                isRecordingVoice = false
                recordingElapsedMs = 0L
                emitState()
                if (uid == null || cRepo == null || chatId.isBlank() || peerUid.isBlank()) {
                    voiceRecorder.cancelRecording()
                    result.success(mapOf("status" to "error", "message" to "Нет активного чата."))
                    return
                }
                scope.launch {
                    val recRes = voiceRecorder.stopAndCollect()
                    recRes.onSuccess { note ->
                        cRepo.sendEncryptedMessage(
                            myUid = uid,
                            peerUid = peerUid,
                            chatId = chatId,
                            kind = "voice",
                            text = "",
                            mediaBytes = note.bytes,
                            mediaMimeType = note.mimeType,
                            mediaDurationMs = note.durationMs
                        ).onSuccess {
                            result.success(mapOf("status" to "success"))
                        }.onFailure { err ->
                            result.success(mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка отправки голосового")))
                        }
                    }.onFailure { err ->
                        result.success(mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка записи голоса")))
                    }
                }
            }
            "cancelVoiceRecording" -> {
                voiceTimerJob?.cancel()
                voiceRecorder.cancelRecording()
                isRecordingVoice = false
                recordingElapsedMs = 0L
                emitState()
                result.success(true)
            }
            "pickAndSendChatVideo" -> {
                val chatId = call.argument<String>("chatId") ?: ""
                val peerUid = call.argument<String>("peerUid") ?: ""
                if (currentUid == null || chatId.isBlank() || peerUid.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Чат не активен."))
                    return
                }
                if (pendingPickerResult != null) {
                    result.success(mapOf("status" to "busy"))
                    return
                }
                pendingChatVideoContext = chatId to peerUid
                pendingPickerResult = result
                onLaunchMediaPicker("chat_video", true)
            }
            "playChatVoiceMessage" -> {
                val msgId = call.argument<String>("messageId") ?: ""
                val mediaB64 = call.argument<String>("mediaB64") ?: ""
                if (msgId.isBlank() || mediaB64.isBlank()) {
                    result.success(false)
                    return
                }
                val bytes = runCatching { Base64.decode(mediaB64, Base64.DEFAULT) }.getOrNull()
                if (bytes == null || bytes.isEmpty()) {
                    result.success(false)
                    return
                }
                runCatching {
                    chatAudioPlayer.playBytes(msgId, bytes) { playingId, pos, dur, isPl ->
                        playingVoiceMessageId = playingId
                        voicePlaybackPosMs = pos
                        voicePlaybackDurMs = dur
                        isVoicePlaying = isPl
                        emitState()
                    }
                }
                result.success(true)
            }
            "stopChatVoiceMessage" -> {
                chatAudioPlayer.stop { playingId, pos, dur, isPl ->
                    playingVoiceMessageId = playingId
                    voicePlaybackPosMs = pos
                    voicePlaybackDurMs = dur
                    isVoicePlaying = isPl
                    emitState()
                }
                result.success(true)
            }
            "toggleChatReaction" -> {
                val uid = currentUid
                val cRepo = chatRepo
                val chatId = call.argument<String>("chatId") ?: ""
                val messageId = call.argument<String>("messageId") ?: ""
                val reactionValue = call.argument<String>("reactionValue")
                if (uid == null || cRepo == null || chatId.isBlank() || messageId.isBlank()) {
                    result.success(false)
                    return
                }
                scope.launch {
                    cRepo.toggleReaction(uid, chatId, messageId, reactionValue)
                        .onSuccess { result.success(true) }
                        .onFailure { result.success(false) }
                }
            }
            "pickAndSubmitCustomEmoji" -> {
                val title = call.argument<String>("title")?.trim().orEmpty()
                if (currentUid == null) {
                    result.success(mapOf("status" to "error", "message" to "Требуется вход через Google."))
                    return
                }
                if (title.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Введите название для эмодзи."))
                    return
                }
                if (pendingPickerResult != null) {
                    result.success(mapOf("status" to "busy"))
                    return
                }
                pendingEmojiTitle = title
                pendingPickerResult = result
                onLaunchMediaPicker("custom_emoji", true)
            }
            "approveCustomEmoji" -> {
                val user = auth?.currentUser
                val cRepo = chatRepo
                val emojiId = call.argument<String>("emojiId") ?: ""
                if (user == null || cRepo == null || emojiId.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Недоступно."))
                    return
                }
                scope.launch {
                    cRepo.approveCustomEmoji(user, emojiId)
                        .onSuccess { result.success(mapOf("status" to "success")) }
                        .onFailure { err ->
                            result.success(mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка одобрения")))
                        }
                }
            }
            "rejectCustomEmoji" -> {
                val user = auth?.currentUser
                val cRepo = chatRepo
                val emojiId = call.argument<String>("emojiId") ?: ""
                val reason = call.argument<String>("rejectionReason") ?: ""
                if (user == null || cRepo == null || emojiId.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Недоступно."))
                    return
                }
                scope.launch {
                    cRepo.rejectCustomEmoji(user, emojiId, reason)
                        .onSuccess { result.success(mapOf("status" to "success")) }
                        .onFailure { err ->
                            result.success(mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка отклонения")))
                        }
                }
            }
            "reportChatMessage" -> {
                val uid = currentUid
                val cRepo = chatRepo
                val chatId = call.argument<String>("chatId") ?: ""
                val messageId = call.argument<String>("messageId") ?: ""
                val reportedUid = call.argument<String>("reportedUid") ?: ""
                val messageKind = call.argument<String>("messageKind") ?: "text"
                val preview = call.argument<String>("disclosedContentPreview") ?: ""
                val reason = call.argument<String>("reason") ?: ""
                if (uid == null || cRepo == null || chatId.isBlank() || messageId.isBlank() || reportedUid.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Некорректные данные жалобы."))
                    return
                }
                scope.launch {
                    cRepo.reportMessage(
                        myUid = uid,
                        chatId = chatId,
                        messageId = messageId,
                        reportedUid = reportedUid,
                        messageKind = messageKind,
                        disclosedContentPreview = preview,
                        reasonRaw = reason
                    ).onSuccess {
                        result.success(mapOf("status" to "success"))
                    }.onFailure { err ->
                        result.success(mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка отправки жалобы")))
                    }
                }
            }
            "resolveMessageReport" -> {
                val user = auth?.currentUser
                val cRepo = chatRepo
                val reportId = call.argument<String>("reportId") ?: ""
                val status = call.argument<String>("status") ?: "reviewed"
                val adminNote = call.argument<String>("adminNote") ?: ""
                if (user == null || cRepo == null || reportId.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Недоступно."))
                    return
                }
                scope.launch {
                    cRepo.resolveMessageReport(user, reportId, status, adminNote)
                        .onSuccess { result.success(mapOf("status" to "success")) }
                        .onFailure { err ->
                            result.success(mapOf("status" to "error", "message" to (err.localizedMessage ?: "Ошибка обработки жалобы")))
                        }
                }
            }
            // === Friend-to-Friend E2EE Voice Calls ===
            "startFriendCall" -> {
                val peerUid = call.argument<String>("peerUid") ?: ""
                val peerDisplayName = call.argument<String>("peerDisplayName") ?: "Друг"
                val chatId = call.argument<String>("chatId") ?: ""
                if (currentUid == null || myProfile == null || peerUid.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Нужен авторизованный профиль."))
                    return
                }
                if (activeCallRecord != null) {
                    result.success(mapOf("status" to "error", "message" to "Уже идёт активный звонок."))
                    return
                }
                if (ContextCompat.checkSelfPermission(appContext, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                    pendingRecordAudioAction = "start_call"
                    pendingCallArgs = Triple(peerUid, peerDisplayName, chatId)
                    pendingRecordPermissionResult = result
                    ActivityCompat.requestPermissions(
                        activity,
                        arrayOf(Manifest.permission.RECORD_AUDIO),
                        REQ_RECORD_AUDIO_PERMISSION
                    )
                    return
                }
                launchStartFriendCall(peerUid, peerDisplayName, chatId, result)
            }
            "acceptIncomingCall" -> {
                val callId = call.argument<String>("callId")
                    ?: incomingCallRecord?.let { it.callId.ifBlank { it.id } }
                    ?: ""
                if (currentUid == null || callId.isBlank()) {
                    result.success(mapOf("status" to "error", "message" to "Входящий звонок не найден."))
                    return
                }
                if (ContextCompat.checkSelfPermission(appContext, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                    pendingRecordAudioAction = "accept_call"
                    pendingCallArgs = Triple("", "", callId)
                    pendingRecordPermissionResult = result
                    ActivityCompat.requestPermissions(
                        activity,
                        arrayOf(Manifest.permission.RECORD_AUDIO),
                        REQ_RECORD_AUDIO_PERMISSION
                    )
                    return
                }
                launchAcceptIncomingCall(callId, result)
            }
            "declineIncomingCall" -> {
                val uid = currentUid
                val cRepo = chatRepo
                val callId = call.argument<String>("callId")
                    ?: incomingCallRecord?.let { it.callId.ifBlank { it.id } }
                    ?: ""
                if (uid == null || cRepo == null || callId.isBlank()) {
                    result.success(false)
                    return
                }
                scope.launch {
                    cRepo.declineVoiceCall(uid, callId)
                    if (incomingCallRecord?.let { it.callId.ifBlank { it.id } } == callId) {
                        incomingCallRecord = null
                        emitState()
                    }
                    result.success(true)
                }
            }
            "endActiveCall" -> {
                val uid = currentUid
                val cRepo = chatRepo
                val callId = call.argument<String>("callId")
                    ?: activeCallRecord?.let { it.callId.ifBlank { it.id } }
                    ?: incomingCallRecord?.let { it.callId.ifBlank { it.id } }
                    ?: ""
                stopCallEngine()
                if (uid == null || cRepo == null || callId.isBlank()) {
                    activeCallRecord = null
                    incomingCallRecord = null
                    emitState()
                    result.success(true)
                    return
                }
                scope.launch {
                    cRepo.endVoiceCall(uid, callId)
                    activeCallRecord = null
                    incomingCallRecord = null
                    emitState()
                    result.success(true)
                }
            }
            "toggleCallMute" -> {
                val uid = currentUid
                val cRepo = chatRepo
                val next = !callMuted
                callMuted = next
                friendCallManager.setMuted(next)
                emitState()
                val rec = activeCallRecord
                if (uid != null && cRepo != null && rec != null && rec.status == "active") {
                    scope.launch { cRepo.setCallMute(uid, rec, next) }
                }
                result.success(next)
            }
            "toggleCallSpeaker" -> {
                val next = !callSpeaker
                callSpeaker = next
                friendCallManager.setSpeakerOn(next)
                emitState()
                result.success(next)
            }
            // === Player & Library ===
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
            "setPlaybackSpeed" -> {
                val speed = (call.argument<Number>("speed"))?.toFloat()?.coerceIn(0.5f, 2.0f) ?: 1.0f
                playbackController.setPlaybackSpeed(speed)
                emitState()
                result.success(speed.toDouble())
            }
            "setPlaybackPitch" -> {
                val pitch = (call.argument<Number>("pitch"))?.toFloat()?.coerceIn(0.5f, 2.0f) ?: 1.0f
                playbackController.setPlaybackPitch(pitch)
                emitState()
                result.success(pitch.toDouble())
            }
            "setEqEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                audioEffects.setEqEnabled(enabled)
                emitState()
                result.success(audioEffects.eqEnabled)
            }
            "setEqPreset" -> {
                val presetId = call.argument<String>("presetId") ?: "flat"
                audioEffects.setPreset(presetId)
                emitState()
                result.success(audioEffects.eqPresetId)
            }
            "setEqBand" -> {
                val bandIndex = (call.argument<Number>("bandIndex"))?.toInt() ?: -1
                val gainDb = (call.argument<Number>("gainDb"))?.toDouble() ?: 0.0
                audioEffects.setBand(bandIndex, gainDb)
                emitState()
                result.success(true)
            }
            "setBassBoost" -> {
                val strength = (call.argument<Number>("strength"))?.toInt() ?: 0
                audioEffects.setBassBoost(strength)
                emitState()
                result.success(audioEffects.bassBoostStrength)
            }
            "setSleepTimer" -> {
                val minutes = (call.argument<Number>("minutes"))?.toInt() ?: 0
                val endOfTrack = call.argument<Boolean>("endOfTrack") ?: false
                if (endOfTrack) {
                    clearSleepTimerInternal(restoreVolume = true)
                    sleepTimerEndOfTrack = true
                    emitState()
                } else if (minutes > 0) {
                    startSleepTimer(minutes)
                } else {
                    clearSleepTimerInternal(restoreVolume = true)
                    emitState()
                }
                result.success(true)
            }
            "cancelSleepTimer" -> {
                clearSleepTimerInternal(restoreVolume = true)
                emitState()
                result.success(true)
            }
            "setShaderMode" -> {
                val mode = call.argument<String>("mode") ?: "auto"
                audioEffects.setShaderMode(mode)
                emitState()
                result.success(audioEffects.shaderMode)
            }
            // === Audio DSP & Features Lab ===
            "setLoudnessNormEnabled" -> {
                audioEffects.setLoudnessNormEnabled(call.argument<Boolean>("enabled") ?: false)
                emitState()
                result.success(audioEffects.loudnessNormEnabled)
            }
            "setSkipSilenceEnabled" -> {
                audioEffects.setSkipSilenceEnabled(call.argument<Boolean>("enabled") ?: false)
                emitState()
                result.success(audioEffects.skipSilenceEnabled)
            }
            "setCrossfadeSec" -> {
                val sec = (call.argument<Number>("sec"))?.toInt() ?: 0
                audioEffects.setCrossfadeSec(sec)
                playbackController.crossfadeSec = audioEffects.crossfadeSec
                emitState()
                result.success(audioEffects.crossfadeSec)
            }
            "setVirtualizerStrength" -> {
                val s = (call.argument<Number>("strength"))?.toInt() ?: 0
                audioEffects.setVirtualizerStrength(s)
                emitState()
                result.success(audioEffects.virtualizerStrength)
            }
            "setReverbPreset" -> {
                val p = (call.argument<Number>("preset"))?.toInt() ?: 0
                audioEffects.setReverbPreset(p)
                emitState()
                result.success(audioEffects.reverbPreset)
            }
            "setSleepFadeSec" -> {
                val s = (call.argument<Number>("sec"))?.toInt() ?: 10
                audioEffects.setSleepFadeSec(s)
                emitState()
                result.success(audioEffects.sleepFadeSec)
            }
            "setVisualizerEnabled" -> {
                audioEffects.setVisualizerEnabled(call.argument<Boolean>("enabled") ?: true)
                emitState()
                result.success(audioEffects.visualizerEnabled)
            }
            "setReactiveCoverEnabled" -> {
                audioEffects.setReactiveCoverEnabled(call.argument<Boolean>("enabled") ?: true)
                emitState()
                result.success(audioEffects.reactiveCoverEnabled)
            }
            "setLyricsOffsetMs" -> {
                val ms = (call.argument<Number>("offsetMs"))?.toInt() ?: 0
                audioEffects.setLyricsOffsetMs(ms)
                emitState()
                result.success(audioEffects.lyricsOffsetMs)
            }
            "setLyricsFontScale" -> {
                val scale = (call.argument<Number>("scale"))?.toFloat() ?: 1.0f
                audioEffects.setLyricsFontScale(scale)
                emitState()
                result.success(audioEffects.lyricsFontScale.toDouble())
            }
            "clearLyricsCache" -> {
                lyricsMemoryCache.evictAll()
                syncLrcClient.clearCache()
                emitState()
                result.success(true)
            }
            // === GitHub Releases Updater (0.3 alpha) ===
            "setGithubReleasesRepo" -> {
                val repo = call.argument<String>("repo").orEmpty()
                updateChecker.saveConfiguredRepo(repo)
                emitState()
                result.success(updateChecker.getConfiguredRepo())
            }
            "checkForUpdates" -> {
                scope.launch {
                    val info = updateChecker.checkForUpdates().getOrNull()
                    result.success(info?.toBridgeMap())
                }
            }
            "downloadUpdateApk" -> {
                val url = call.argument<String>("url").orEmpty()
                val version = call.argument<String>("version").orEmpty().ifBlank { "update" }
                val started = updateChecker.startDownloadOrOpen(url, "AziPlayer-$version.apk").isSuccess
                result.success(started)
            }
            // === Online Music (Audius + Jamendo) ===
            "setJamendoClientId" -> {
                onlineMusicClient.setJamendoClientId(call.argument<String>("clientId").orEmpty())
                emitState()
                result.success(onlineMusicClient.isJamendoConfigured())
            }
            "fetchOnlineTrending" -> {
                scope.launch {
                    val list = onlineMusicClient.getTrending(25)
                    onlineTracksCache = list
                    result.success(list.map { it.toBridgeMap() })
                }
            }
            "searchOnlineTracks" -> {
                val q = call.argument<String>("query").orEmpty()
                scope.launch {
                    val list = onlineMusicClient.search(q, 25)
                    onlineTracksCache = list
                    result.success(list.map { it.toBridgeMap() })
                }
            }
            "playOnlineTrack" -> {
                val onlineId = call.argument<String>("onlineId").orEmpty()
                val source = call.argument<String>("source").orEmpty()
                val rawStream = call.argument<String>("streamUrl").orEmpty()
                scope.launch {
                    val idx = onlineTracksCache.indexOfFirst { it.trackId == onlineId && (source.isEmpty() || it.source == source) }
                    if (idx >= 0) {
                        val target = onlineTracksCache[idx]
                        val resolvedUrl = if (target.source == "youtube" || target.streamUrl.startsWith("yt:")) {
                            onlineMusicClient.resolveYoutubeStreamUrl(target.trackId)
                                ?: run {
                                    result.success(false)
                                    return@launch
                                }
                        } else {
                            target.streamUrl
                        }
                        val queue = onlineTracksCache.mapIndexed { i, item ->
                            if (i == idx) {
                                item.toAudioTrack(resolvedUrl)
                            } else if (item.streamUrl.startsWith("https://")) {
                                item.toAudioTrack(item.streamUrl)
                            } else {
                                item.toAudioTrack(resolvedUrl)
                            }
                        }
                        val playableQueue = if (target.source == "youtube") listOf(target.toAudioTrack(resolvedUrl)) else queue
                        val startIdx = if (target.source == "youtube") 0 else idx
                        trackByKey = trackByKey + playableQueue.associateBy { it.trackKey }
                        playbackController.playQueue(playableQueue, startIdx, 0L, autoPlay = true)
                        emitState()
                        result.success(true)
                    } else if (rawStream.startsWith("yt:") || source == "youtube") {
                        val vid = rawStream.removePrefix("yt:").ifBlank { onlineId }
                        val resolvedUrl = onlineMusicClient.resolveYoutubeStreamUrl(vid)
                        if (resolvedUrl.isNullOrBlank()) {
                            result.success(false)
                            return@launch
                        }
                        val single = AudioTrack(
                            id = -kotlin.math.abs("youtube:$vid".hashCode().toLong()).coerceAtLeast(1L),
                            contentUri = resolvedUrl,
                            title = call.argument<String>("title").orEmpty().ifBlank { "YouTube-трек" },
                            artist = call.argument<String>("artist").orEmpty().ifBlank { "YouTube" },
                            album = call.argument<String>("album").orEmpty(),
                            durationMs = (call.argument<Number>("durationMs"))?.toLong() ?: 0L,
                            albumArtUri = call.argument<String>("albumArtUri"),
                            mimeType = "audio/mp4",
                            bitrateKbps = 160
                        )
                        trackByKey = trackByKey + (single.trackKey to single)
                        playbackController.playQueue(listOf(single), 0, 0L, autoPlay = true)
                        emitState()
                        result.success(true)
                    } else if (rawStream.startsWith("https://")) {
                        val single = AudioTrack(
                            id = -kotlin.math.abs(rawStream.hashCode().toLong()).coerceAtLeast(1L),
                            contentUri = rawStream,
                            title = call.argument<String>("title").orEmpty().ifBlank { "Онлайн-трек" },
                            artist = call.argument<String>("artist").orEmpty().ifBlank { "Azi Stream" },
                            album = call.argument<String>("album").orEmpty(),
                            durationMs = (call.argument<Number>("durationMs"))?.toLong() ?: 0L,
                            albumArtUri = call.argument<String>("albumArtUri"),
                            mimeType = "audio/mpeg",
                            bitrateKbps = 256
                        )
                        trackByKey = trackByKey + (single.trackKey to single)
                        playbackController.playQueue(listOf(single), 0, 0L, autoPlay = true)
                        emitState()
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
            }
            // === Spotify Web Import (Zero Key) & Optional OAuth2 PKCE ===
            "importSpotifyPlaylist" -> {
                val url = call.argument<String>("url").orEmpty()
                scope.launch {
                    spotifyAuth.importPlaylistFromUrl(url)
                        .onSuccess { (summary, tracks) ->
                            emitState()
                            result.success(
                                mapOf(
                                    "status" to "success",
                                    "playlist" to summary.toBridgeMap(),
                                    "tracks" to tracks.map { it.toBridgeMap() }
                                )
                            )
                        }
                        .onFailure { err ->
                            result.success(
                                mapOf(
                                    "status" to "error",
                                    "message" to (err.localizedMessage ?: "Не удалось импортировать плейлист Spotify.")
                                )
                            )
                        }
                }
            }
            "removeSpotifyPlaylist" -> {
                val pid = call.argument<String>("playlistId").orEmpty()
                spotifyAuth.removeImportedPlaylist(pid)
                emitState()
                result.success(true)
            }
            "playSpotifyTrack" -> {
                val title = call.argument<String>("title").orEmpty()
                val artist = call.argument<String>("artist").orEmpty()
                val durationMs = (call.argument<Number>("durationMs"))?.toLong() ?: 0L
                val artworkUrl = call.argument<String>("artworkUrl")
                scope.launch {
                    val resolved = onlineMusicClient.resolveBestPlayableTrack(artist, title, durationMs)
                    if (resolved == null) {
                        result.success(mapOf("status" to "error", "message" to "Не удалось найти аудиопоток для «$title»."))
                        return@launch
                    }
                    val (meta, url) = resolved
                    val track = meta.copy(
                        title = title.ifBlank { meta.title },
                        artist = artist.ifBlank { meta.artist },
                        artworkUrl = artworkUrl?.takeIf { it.startsWith("https://") } ?: meta.artworkUrl
                    ).toAudioTrack(url)
                    trackByKey = trackByKey + (track.trackKey to track)
                    playbackController.playQueue(listOf(track), 0, 0L, autoPlay = true)
                    emitState()
                    result.success(
                        mapOf(
                            "status" to "success",
                            "source" to meta.source,
                            "title" to track.title
                        )
                    )
                }
            }
            "setSpotifyClientId" -> {
                spotifyAuth.setClientId(call.argument<String>("clientId").orEmpty())
                emitState()
                result.success(spotifyAuth.isConfigured())
            }
            "spotifyLogin" -> {
                val intent = spotifyAuth.buildAuthIntent()
                if (intent != null) {
                    runCatching { activity.startActivity(intent) }
                    result.success(true)
                } else {
                    result.success(false)
                }
            }
            "spotifyDisconnect" -> {
                spotifyAuth.disconnect()
                emitState()
                result.success(true)
            }
            "getSpotifyPlaylists" -> {
                scope.launch {
                    val list = spotifyAuth.getPlaylists()
                    result.success(list.map { it.toBridgeMap() })
                }
            }
            "getSpotifyPlaylistTracks" -> {
                val pid = call.argument<String>("playlistId").orEmpty()
                scope.launch {
                    val list = spotifyAuth.getPlaylistTracks(pid)
                    result.success(list.map { it.toBridgeMap() })
                }
            }
            // === Real MediaProjection Screen Sharing ===
            "startScreenShare" -> {
                val mgr = ensureScreenShareManager()
                val captureIntent = mgr?.createCaptureIntent()
                if (captureIntent != null && activeCallRecord != null) {
                    onLaunchScreenCapture(captureIntent)
                    result.success(true)
                } else {
                    result.success(false)
                }
            }
            "stopScreenShare" -> {
                screenShareManager?.stopSharing()
                localScreenSharing = false
                emitState()
                result.success(true)
            }
            "getRemoteScreenFrame" -> {
                result.success(remoteScreenFrameBytes)
            }
            "getWgslStatus" -> {
                result.success(AziNativeCore.getWgslStatusJson())
            }
            "renderWgslGlowFrame" -> {
                val width = (call.argument<Number>("width"))?.toInt()?.coerceIn(8, 128) ?: 48
                val height = (call.argument<Number>("height"))?.toInt()?.coerceIn(8, 160) ?: 80
                val timeSec = (call.argument<Number>("timeSec"))?.toFloat() ?: 0f
                val energy = (call.argument<Number>("energy"))?.toFloat() ?: 0.5f
                val intensity = (call.argument<Number>("intensity"))?.toFloat() ?: 0.8f
                val isDark = call.argument<Boolean>("isDark") ?: true
                val colorA = (call.argument<Number>("colorA"))?.toLong() ?: 0xFF5A3D9AL
                val colorB = (call.argument<Number>("colorB"))?.toLong() ?: 0xFF1F4E78L
                val colorC = (call.argument<Number>("colorC"))?.toLong() ?: 0xFF9C3C66L
                scope.launch {
                    val bytes = withContext(Dispatchers.Default) {
                        AziNativeCore.renderWgslGlowFrame(
                            width = width,
                            height = height,
                            timeSec = timeSec,
                            energy = energy,
                            intensity = intensity,
                            isDark = isDark,
                            colorA = colorA,
                            colorB = colorB,
                            colorC = colorC
                        )
                    }
                    result.success(bytes)
                }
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
            "getLastCrashReport" -> {
                result.success(CrashShield.getLastCrashMap())
            }
            "clearLastCrashReport" -> {
                CrashShield.clearLastCrash()
                emitState()
                result.success(true)
            }
            "recordCrashEvent" -> {
                val source = call.argument<String>("source") ?: "flutter"
                val message = call.argument<String>("message") ?: "Неизвестный сбой"
                val stackTrace = call.argument<String>("stackTrace") ?: ""
                val fatal = call.argument<Boolean>("fatal") ?: false
                val saved = CrashShield.recordCrashRaw(source, message, stackTrace, fatal)
                emitState()
                result.success(saved)
            }
            "getRustCrashLogs" -> {
                result.success(AziNativeCore.getCrashLogsJson())
            }
            "setSafeModeEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                CrashShield.setSafeModeEnabled(enabled)
                if (enabled) {
                    val disabled = AziNativeCore.disableAllPluginsJson()
                    if (disabled.isNotBlank() && disabled != "[]") {
                        CrashShield.persistPluginsSnapshot(disabled)
                    }
                }
                emitState()
                result.success(mapOf("ok" to true, "safeModeEnabled" to enabled))
            }
            "listPlugins" -> {
                val fromRust = AziNativeCore.listPluginsJson()
                val json = if (fromRust.isNotBlank() && fromRust != "[]") {
                    fromRust
                } else {
                    CrashShield.loadPersistedPluginsJson()
                }
                result.success(json)
            }
            "savePluginJson" -> {
                val rawJson = call.argument<String>("rawJson") ?: ""
                val resp = if (AziNativeCore.isLoaded) {
                    AziNativeCore.upsertPluginJson(rawJson)
                } else {
                    fallbackUpsertPluginJson(rawJson)
                }
                if (resp.optBoolean("ok", false)) {
                    val listJson = resp.optJSONArray("plugins")?.toString()
                        ?: AziNativeCore.listPluginsJson()
                    if (listJson.isNotBlank()) CrashShield.persistPluginsSnapshot(listJson)
                    emitState()
                }
                result.success(resp.toString())
            }
            "togglePlugin" -> {
                val id = call.argument<String>("id") ?: ""
                val enabled = call.argument<Boolean>("enabled") ?: false
                val resp = if (AziNativeCore.isLoaded) {
                    AziNativeCore.togglePlugin(id, enabled)
                } else {
                    fallbackTogglePlugin(id, enabled)
                }
                if (resp.optBoolean("ok", false)) {
                    if (enabled) CrashShield.setSafeModeEnabled(false)
                    val listJson = resp.optJSONArray("plugins")?.toString()
                        ?: AziNativeCore.listPluginsJson()
                    if (listJson.isNotBlank()) CrashShield.persistPluginsSnapshot(listJson)
                    emitState()
                }
                result.success(resp.toString())
            }
            "deletePlugin" -> {
                val id = call.argument<String>("id") ?: ""
                val resp = if (AziNativeCore.isLoaded) {
                    AziNativeCore.removePlugin(id)
                } else {
                    fallbackRemovePlugin(id)
                }
                if (resp.optBoolean("ok", false)) {
                    val listJson = resp.optJSONArray("plugins")?.toString()
                        ?: AziNativeCore.listPluginsJson()
                    if (listJson.isNotBlank()) CrashShield.persistPluginsSnapshot(listJson)
                    emitState()
                }
                result.success(resp.toString())
            }
            "disableAllPlugins" -> {
                CrashShield.setSafeModeEnabled(true)
                val listJson = if (AziNativeCore.isLoaded) {
                    AziNativeCore.disableAllPluginsJson()
                } else {
                    fallbackDisableAllPlugins()
                }
                if (listJson.isNotBlank()) CrashShield.persistPluginsSnapshot(listJson)
                emitState()
                result.success(listJson)
            }
            "importPluginsJson" -> {
                val rawJson = call.argument<String>("rawJson") ?: ""
                val resp = if (AziNativeCore.isLoaded) {
                    AziNativeCore.importPluginsJson(rawJson)
                } else {
                    JSONObject().apply {
                        put("ok", false)
                        put("error", "Импорт требует загруженного ядра Rust.")
                    }
                }
                if (resp.optBoolean("ok", false)) {
                    val listJson = resp.optJSONArray("plugins")?.toString() ?: ""
                    if (listJson.isNotBlank()) CrashShield.persistPluginsSnapshot(listJson)
                    emitState()
                }
                result.success(resp.toString())
            }
            "exportPluginsJson" -> {
                val json = AziNativeCore.exportPluginsJson().takeIf { it.isNotBlank() }
                    ?: CrashShield.loadPersistedPluginsJson()
                result.success(json)
            }
            else -> result.notImplemented()
        }
    }

    private fun fallbackUpsertPluginJson(rawJson: String): JSONObject {
        return runCatching {
            val incoming = JSONObject(rawJson)
            val id = incoming.optString("id").trim().lowercase()
            if (id.isEmpty()) return@runCatching JSONObject().put("ok", false).put("error", "Поле id обязательно.")
            val arr = JSONArray(CrashShield.loadPersistedPluginsJson())
            val out = JSONArray()
            var replaced = false
            for (i in 0 until arr.length()) {
                val item = arr.getJSONObject(i)
                if (item.optString("id").equals(id, ignoreCase = true)) {
                    out.put(incoming)
                    replaced = true
                } else {
                    out.put(item)
                }
            }
            if (!replaced) out.put(incoming)
            CrashShield.persistPluginsSnapshot(out.toString())
            JSONObject().put("ok", true).put("plugin", incoming).put("plugins", out)
        }.getOrElse {
            JSONObject().put("ok", false).put("error", "Некорректный JSON плагина.")
        }
    }

    private fun fallbackTogglePlugin(id: String, enabled: Boolean): JSONObject {
        return runCatching {
            val arr = JSONArray(CrashShield.loadPersistedPluginsJson())
            var found = false
            for (i in 0 until arr.length()) {
                val item = arr.getJSONObject(i)
                if (item.optString("id").equals(id, ignoreCase = true)) {
                    item.put("enabled", enabled)
                    found = true
                }
            }
            if (!found) return@runCatching JSONObject().put("ok", false).put("error", "Плагин не найден.")
            CrashShield.persistPluginsSnapshot(arr.toString())
            JSONObject().put("ok", true).put("plugins", arr)
        }.getOrElse {
            JSONObject().put("ok", false).put("error", "Ошибка переключения плагина.")
        }
    }

    private fun fallbackRemovePlugin(id: String): JSONObject {
        return runCatching {
            val arr = JSONArray(CrashShield.loadPersistedPluginsJson())
            val out = JSONArray()
            for (i in 0 until arr.length()) {
                val item = arr.getJSONObject(i)
                if (item.optString("id").equals(id, ignoreCase = true) && !item.optBoolean("builtIn", false)) {
                    continue
                }
                out.put(item)
            }
            CrashShield.persistPluginsSnapshot(out.toString())
            JSONObject().put("ok", true).put("plugins", out)
        }.getOrElse {
            JSONObject().put("ok", false).put("error", "Ошибка удаления плагина.")
        }
    }

    private fun fallbackDisableAllPlugins(): String {
        return runCatching {
            val arr = JSONArray(CrashShield.loadPersistedPluginsJson())
            for (i in 0 until arr.length()) {
                arr.getJSONObject(i).put("enabled", false)
            }
            val text = arr.toString()
            CrashShield.persistPluginsSnapshot(text)
            text
        }.getOrDefault("[]")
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

    private fun buildChatThreadMap(chat: ChatConversationRecord): Map<String, Any?> {
        val peerUid = chat.participantUids.firstOrNull { it != currentUid } ?: ""
        val peerProf = peerProfileCache[peerUid]
        val peerMedia = mediaMemoryCache.get(peerUid)
        return mapOf(
            "chatId" to chat.chatId,
            "peerUid" to peerUid,
            "peerDisplayName" to (peerProf?.displayName ?: "Собеседник"),
            "peerNickname" to peerProf?.primaryNickname,
            "peerVerified" to (peerProf?.let { it.verified || it.isAdmin } == true),
            "peerIsAdmin" to (peerProf?.isAdmin == true),
            "peerAvatarBytes" to peerMedia?.avatarBytes,
            "lastMessageAtMs" to chat.lastMessageAtMs,
            "lastMessageSenderUid" to chat.lastMessageSenderUid,
            "lastMessageKind" to chat.lastMessageKind
        )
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
                bannerBytes = myProfileMedia?.bannerBytes,
                pendingAvatarBytes = myPendingMedia?.avatarBytes,
                pendingBannerBytes = myPendingMedia?.bannerBytes,
                pendingBannerKind = myPendingMedia?.bannerKind
            ),
            "myNicknameRequests" to myNicknameRequests.map { it.toBridgeMap() },
            "myShortNickAccessRequests" to myShortNickAccessRequests.map { it.toBridgeMap() },
            "adminPendingRequests" to if (isChiefAdmin) adminPendingRequests.map { it.toBridgeMap() } else emptyList(),
            "adminPendingShortNickRequests" to if (isChiefAdmin) adminPendingShortNickRequests.map { it.toBridgeMap() } else emptyList(),
            "adminPendingMedia" to if (isChiefAdmin) adminPendingMediaItems.map { it.toBridgeMap() } else emptyList(),
            "chatKeysReady" to chatKeysReady,
            "incomingChatRequests" to incomingChatRequests.map { it.toBridgeMap() },
            "outgoingChatRequests" to outgoingChatRequests.map { it.toBridgeMap() },
            "chats" to myChats.map(::buildChatThreadMap),
            "activeChatId" to activeChatId,
            "activeChatPeerUid" to activeChatPeerUid,
            "activeChatFingerprint" to activeChatFingerprint,
            "activeChatMessages" to activeChatMessages,
            "approvedCustomEmojis" to approvedCustomEmojis.map { it.toBridgeMap() },
            "myCustomEmojis" to myCustomEmojis.map { it.toBridgeMap() },
            "adminPendingCustomEmojis" to if (isChiefAdmin) adminPendingCustomEmojis.map { it.toBridgeMap() } else emptyList(),
            "adminMessageReports" to if (isChiefAdmin) adminMessageReports.map { it.toBridgeMap() } else emptyList(),
            "isRecordingVoice" to isRecordingVoice,
            "recordingElapsedMs" to recordingElapsedMs,
            "playingVoiceMessageId" to playingVoiceMessageId,
            "voicePlaybackPosMs" to voicePlaybackPosMs,
            "voicePlaybackDurMs" to voicePlaybackDurMs,
            "isVoicePlaying" to isVoicePlaying,
            "activeCall" to activeCallRecord?.let { buildCallBridgeMap(it) },
            "incomingCall" to incomingCallRecord?.let { buildCallBridgeMap(it) },
            "callMuted" to callMuted,
            "callSpeaker" to callSpeaker,
            "callFingerprint" to callFingerprint,
            "callDurationSec" to callDurationSec,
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
            "safeModeEnabled" to CrashShield.isSafeModeEnabled(),
            "lastCrash" to CrashShield.getLastCrashMap(),
            "pluginsJson" to (AziNativeCore.listPluginsJson().takeIf { it.isNotBlank() }
                ?: CrashShield.loadPersistedPluginsJson()),
            "shaderOverridesJson" to AziNativeCore.getShaderOverridesJson(),
            "shaderMode" to audioEffects.shaderMode,
            "eqEnabled" to audioEffects.eqEnabled,
            "eqPresetId" to audioEffects.eqPresetId,
            "eqBandsDb" to audioEffects.eqBandsDb,
            "bassBoostStrength" to audioEffects.bassBoostStrength,
            "audioFxSupported" to audioEffects.audioFxSupported,
            "loudnessNormEnabled" to audioEffects.loudnessNormEnabled,
            "skipSilenceEnabled" to audioEffects.skipSilenceEnabled,
            "crossfadeSec" to audioEffects.crossfadeSec,
            "virtualizerStrength" to audioEffects.virtualizerStrength,
            "reverbPreset" to audioEffects.reverbPreset,
            "sleepFadeSec" to audioEffects.sleepFadeSec,
            "visualizerEnabled" to audioEffects.visualizerEnabled,
            "reactiveCoverEnabled" to audioEffects.reactiveCoverEnabled,
            "lyricsOffsetMs" to audioEffects.lyricsOffsetMs,
            "lyricsFontScale" to audioEffects.lyricsFontScale.toDouble(),
            "lyricsCacheBytes" to syncLrcClient.getCacheSizeBytes(),
            "appVersion" to BuildConfig.VERSION_NAME,
            "appVersionCode" to BuildConfig.VERSION_CODE,
            "githubRepo" to updateChecker.getConfiguredRepo(),
            "spotifyConnected" to spotifyAuth.isConnected(),
            "spotifyDisplayName" to spotifyAuth.getDisplayName(),
            "spotifyConfigured" to spotifyAuth.isConfigured(),
            "jamendoConfigured" to onlineMusicClient.isJamendoConfigured(),
            "callScreenSharing" to localScreenSharing,
            "remoteScreenActive" to remoteScreenActive,
            "sleepTimerRemainingSec" to sleepTimerRemainingSec,
            "sleepTimerEndOfTrack" to sleepTimerEndOfTrack,
            "trackStats" to audioEffects.trackStatsToBridgeMap(),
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
                "disqualifiedBySkip" to currentPlayback.disqualifiedBySkip,
                "playbackSpeed" to currentPlayback.playbackSpeed.toDouble(),
                "playbackPitch" to currentPlayback.playbackPitch.toDouble()
            )
        )
    }

    private fun buildCallBridgeMap(call: VoiceCallRecord): Map<String, Any?> {
        val uid = currentUid.orEmpty()
        val peerUid = if (call.callerUid == uid) call.calleeUid else call.callerUid
        val peerProf = peerProfileCache[peerUid]
        val peerMedia = mediaMemoryCache.get(peerUid)
        return call.toBridgeMap(
            myUid = uid,
            peerProfile = peerProf,
            peerAvatarBytes = peerMedia?.avatarBytes,
            fingerprint = callFingerprint
        )
    }

    private fun launchStartFriendCall(
        peerUid: String,
        peerDisplayName: String,
        chatId: String,
        result: MethodChannel.Result?
    ) {
        val cRepo = chatRepo
        val me = myProfile
        if (cRepo == null || me == null) {
            result?.success(mapOf("status" to "error", "message" to "Профиль ещё не загружен."))
            return
        }
        scope.launch {
            val peerProf = peerProfileCache[peerUid]
                ?: profileRepo?.getPublicProfileWithMedia(peerUid)?.getOrNull()?.also { triple ->
                    triple.first?.let { peerProfileCache[peerUid] = it }
                    triple.third?.let { mediaMemoryCache.put(peerUid, it) }
                }?.first
            val resolvedName = peerProf?.displayName ?: peerDisplayName
            val resolvedNick = peerProf?.primaryNickname
            cRepo.startVoiceCall(
                myProfile = me,
                peerUid = peerUid,
                peerDisplayName = resolvedName,
                peerNickname = resolvedNick,
                explicitChatId = chatId.takeIf { it.isNotBlank() }
            ).onSuccess { created ->
                activeCallRecord = created
                callMuted = false
                callDurationSec = 0
                callFingerprint = cRepo.computeSafetyFingerprint(me.uid, peerUid)
                emitState()
                result?.success(mapOf("status" to "success", "callId" to created.callId))
            }.onFailure { err ->
                result?.success(
                    mapOf(
                        "status" to "error",
                        "message" to (err.localizedMessage ?: "Не удалось начать звонок.")
                    )
                )
            }
        }
    }

    private fun launchAcceptIncomingCall(callId: String, result: MethodChannel.Result?) {
        val uid = currentUid
        val cRepo = chatRepo
        if (uid == null || cRepo == null) {
            result?.success(mapOf("status" to "error", "message" to "Требуется вход через Google."))
            return
        }
        scope.launch {
            cRepo.answerVoiceCall(uid, callId)
                .onSuccess {
                    emitState()
                    result?.success(mapOf("status" to "success", "callId" to callId))
                }
                .onFailure { err ->
                    result?.success(
                        mapOf(
                            "status" to "error",
                            "message" to (err.localizedMessage ?: "Не удалось принять звонок.")
                        )
                    )
                }
        }
    }

    private fun startCallAudioPipeline(myUid: String, call: VoiceCallRecord) {
        val cRepo = chatRepo ?: return
        val callId = call.callId.ifBlank { call.id }
        val peerUid = if (call.callerUid == myUid) call.calleeUid else call.callerUid
        stopCallEngine()
        activeCallAudioRunningId = callId

        // Auto-pause music playback while voice call is active
        if (currentPlayback.isPlaying) {
            playbackController.togglePlayPause()
        }
        chatAudioPlayer.stop()

        val startedAt = if (call.startedAtMs > 0L) call.startedAtMs else System.currentTimeMillis()
        callDurationSec = ((System.currentTimeMillis() - startedAt) / 1000L).toInt().coerceAtLeast(0)
        callTimerJob = scope.launch {
            while (isActive && activeCallAudioRunningId == callId) {
                callDurationSec = ((System.currentTimeMillis() - startedAt) / 1000L).toInt().coerceAtLeast(0)
                emitState()
                delay(1000L)
            }
        }

        val ok = friendCallManager.start(
            callId = callId,
            initialMuted = callMuted,
            initialSpeaker = callSpeaker
        ) { seq, muLawBytes ->
            val current = activeCallRecord ?: return@start
            cRepo.sendEncryptedCallFrame(
                myUid = myUid,
                peerUid = peerUid,
                call = current,
                seq = seq,
                muLawBytes = muLawBytes
            )
        }
        if (!ok) {
            Log.w("AziBridge", "FriendCallManager failed to initialize audio streams")
        }

        callFramesJob = scope.launch {
            cRepo.observeIncomingCallFrames(myUid, peerUid, call).collect { frames ->
                for (frame in frames) {
                    friendCallManager.enqueueRemoteMuLawFrame(frame.seq, frame.muLawBytes)
                }
            }
        }
        ensureScreenShareManager()?.observeRemoteFrames(myUid, peerUid, call)
    }

    private fun ensureScreenShareManager(): ScreenShareManager? {
        val cRepo = chatRepo ?: return null
        val existing = screenShareManager
        if (existing != null) return existing
        return ScreenShareManager(appContext, cRepo) { sharing, remoteBytes, rActive ->
            localScreenSharing = sharing
            remoteScreenFrameBytes = remoteBytes
            remoteScreenActive = rActive
            Handler(Looper.getMainLooper()).post { emitState() }
        }.also { screenShareManager = it }
    }

    fun onScreenCaptureResult(resultCode: Int, data: Intent?) {
        val myUid = currentUid ?: return
        val call = activeCallRecord ?: return
        val peerUid = if (call.callerUid == myUid) call.calleeUid else call.callerUid
        if (data == null) {
            localScreenSharing = false
            emitState()
            return
        }
        val started = ensureScreenShareManager()?.startSharing(resultCode, data, myUid, peerUid, call) ?: false
        localScreenSharing = started
        emitState()
    }

    fun onSpotifyRedirectUri(uri: Uri) {
        scope.launch {
            val ok = spotifyAuth.handleRedirectUri(uri)
            if (ok) emitState()
        }
    }

    private fun stopCallEngine() {
        activeCallAudioRunningId = null
        callFramesJob?.cancel()
        callFramesJob = null
        callTimerJob?.cancel()
        callTimerJob = null
        screenShareManager?.stopSharing()
        screenShareManager?.stopRemoteObserver()
        localScreenSharing = false
        remoteScreenActive = false
        remoteScreenFrameBytes = null
        friendCallManager.stop()
        callDurationSec = 0
    }

    private fun startSleepTimer(minutes: Int) {
        clearSleepTimerInternal(restoreVolume = true)
        val totalSec = (minutes.coerceIn(1, 240)) * 60
        sleepTimerEndMs = System.currentTimeMillis() + totalSec * 1000L
        sleepTimerRemainingSec = totalSec
        emitState()
        sleepTimerJob = scope.launch {
            while (isActive) {
                val remMs = sleepTimerEndMs - System.currentTimeMillis()
                val remSec = ((remMs + 999L) / 1000L).toInt().coerceAtLeast(0)
                sleepTimerRemainingSec = remSec
                val fadeSec = audioEffects.sleepFadeSec.coerceIn(5, 30)
                if (remSec in 1..fadeSec) {
                    playbackController.setFadeVolume(remSec.toFloat() / fadeSec.toFloat())
                }
                emitState()
                if (remSec <= 0) {
                    playbackController.pausePlayback()
                    clearSleepTimerInternal(restoreVolume = true)
                    emitState()
                    break
                }
                delay(1000L)
            }
        }
    }

    private fun clearSleepTimerInternal(restoreVolume: Boolean) {
        sleepTimerJob?.cancel()
        sleepTimerJob = null
        sleepTimerEndMs = 0L
        sleepTimerEndOfTrack = false
        sleepTimerRemainingSec = 0
        if (restoreVolume) {
            playbackController.setFadeVolume(1.0f)
        }
    }

    fun release() {
        runCatching { appContext.contentResolver.unregisterContentObserver(volumeObserver) }
        clearSleepTimerInternal(restoreVolume = false)
        AziPlaybackService.onActiveSessionChanged = null
        audioEffects.releaseEffects()
        videoBannerManager.releaseAll()
        screenShareManager?.release()
        stopCallEngine()
        chatAudioPlayer.stop()
        voiceRecorder.cancelRecording()
        voiceTimerJob?.cancel()
        myCallsJob?.cancel()
        autoSignInJob?.cancel()
        sessionInitJob?.cancel()
        authJob?.cancel()
        prefsJob?.cancel()
        profileJob?.cancel()
        badgesJob?.cancel()
        myReqJob?.cancel()
        myShortNickJob?.cancel()
        adminReqJob?.cancel()
        adminShortNickJob?.cancel()
        adminPendingMediaJob?.cancel()
        chatIncomingJob?.cancel()
        chatOutgoingJob?.cancel()
        chatListJob?.cancel()
        chatMessagesJob?.cancel()
        approvedEmojisJob?.cancel()
        myEmojisJob?.cancel()
        adminEmojisJob?.cancel()
        adminReportsJob?.cancel()
        playbackJob?.cancel()
        listenDoneJob?.cancel()
        playbackController.release()
        scope.cancel()
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
    }

    private fun formatChatError(err: Throwable, fallback: String): String {
        val raw = generateSequence(err) { it.cause }
            .mapNotNull { it.localizedMessage ?: it.message }
            .firstOrNull { it.isNotBlank() }
            ?: return fallback
        return if (
            raw.contains("PERMISSION_DENIED", ignoreCase = true) ||
            raw.contains("Missing or insufficient permissions", ignoreCase = true)
        ) {
            "Недостаточно прав доступа в базе. Попробуйте повторить действие через несколько секунд."
        } else {
            raw
        }
    }

    companion object {
        private const val METHOD_CHANNEL = "com.azi.player/commands"
        private const val EVENT_CHANNEL = "com.azi.player/events"
        const val REQ_AUDIO_PERMISSION = 4091
        const val REQ_RECORD_AUDIO_PERMISSION = 4093
    }
}
