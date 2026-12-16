package com.example.ui

import android.util.Log
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.example.data.LocalAudioRepository
import com.example.data.PrefsStore
import com.example.model.AudioTrack
import com.example.model.UserPrefs
import com.example.player.PlaybackController
import com.example.player.PlaybackSnapshot
import com.google.firebase.firestore.FirebaseFirestoreException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

sealed interface PrefsUiState {
    data object Loading : PrefsUiState
    data class Success(val prefs: UserPrefs) : PrefsUiState
    data class Error(val message: String) : PrefsUiState
}

class PlayerViewModel(
    private val prefsStore: PrefsStore,
    private val audioRepository: LocalAudioRepository,
    private val playbackController: PlaybackController
) : ViewModel() {

    private val _allTracks = MutableStateFlow<List<AudioTrack>>(emptyList())
    private val _isLoadingTracks = MutableStateFlow(false)
    val isLoadingTracks: StateFlow<Boolean> = _isLoadingTracks.asStateFlow()

    private val _hasAudioPermission = MutableStateFlow(false)
    val hasAudioPermission: StateFlow<Boolean> = _hasAudioPermission.asStateFlow()

    private val _searchQuery = MutableStateFlow("")
    val searchQuery: StateFlow<String> = _searchQuery.asStateFlow()

    private val _favoritesOnly = MutableStateFlow(false)
    val favoritesOnly: StateFlow<Boolean> = _favoritesOnly.asStateFlow()

    private val _actionError = MutableStateFlow<String?>(null)
    val actionError: StateFlow<String?> = _actionError.asStateFlow()

    private var restoredInitialQueue = false
    private var lastSavedTrackKey: String? = null
    private var lastWasPlaying = false

    val playback: StateFlow<PlaybackSnapshot> = playbackController.snapshot

    val prefsState: StateFlow<PrefsUiState> = prefsStore.observePrefs()
        .map<UserPrefs, PrefsUiState> { PrefsUiState.Success(it) }
        .catch { error ->
            val firestoreError = generateSequence(error) { it.cause }
                .filterIsInstance<FirebaseFirestoreException>()
                .firstOrNull()
            if (firestoreError == null && error is CancellationException) throw error
            val rootError = firestoreError ?: error
            Log.w(TAG, "Error observing user prefs", rootError)
            emit(PrefsUiState.Error(rootError.message ?: "Sync unavailable"))
        }
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(5000L),
            initialValue = PrefsUiState.Loading
        )

    val darkTheme: StateFlow<Boolean> = prefsState
        .map { state ->
            when (state) {
                is PrefsUiState.Success -> state.prefs.darkTheme
                else -> true
            }
        }
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(5000L),
            initialValue = true
        )

    val favoriteKeys: StateFlow<Set<String>> = prefsState
        .map { state ->
            when (state) {
                is PrefsUiState.Success -> state.prefs.favoriteTrackKeys.toSet()
                else -> emptySet()
            }
        }
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(5000L),
            initialValue = emptySet()
        )

    val visibleTracks: StateFlow<List<AudioTrack>> = combine(
        _allTracks,
        _searchQuery,
        _favoritesOnly,
        favoriteKeys
    ) { tracks, query, favOnly, favorites ->
        val q = query.trim()
        if (q.isEmpty() && !favOnly) {
            tracks
        } else {
            tracks.filter { track ->
                val matchesFav = !favOnly || track.trackKey in favorites
                val matchesQuery = q.isEmpty() ||
                    track.title.contains(q, ignoreCase = true) ||
                    track.artist.contains(q, ignoreCase = true)
                matchesFav && matchesQuery
            }
        }
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(5000L),
        initialValue = emptyList()
    )

    val currentTrack: StateFlow<AudioTrack?> = combine(
        _allTracks,
        playback
    ) { tracks, snap ->
        val key = snap.currentTrackKey ?: return@combine null
        tracks.firstOrNull { it.trackKey == key }
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(5000L),
        initialValue = null
    )

    init {
        viewModelScope.launch {
            prefsStore.ensureInitialized()
        }
        viewModelScope.launch {
            combine(_allTracks, prefsState) { tracks, state ->
                tracks to state
            }.collect { (tracks, state) ->
                if (!restoredInitialQueue &&
                    tracks.isNotEmpty() &&
                    state is PrefsUiState.Success &&
                    !playback.value.hasActiveQueue
                ) {
                    val lastKey = state.prefs.lastTrackKey
                    if (!lastKey.isNullOrBlank()) {
                        val idx = tracks.indexOfFirst { it.trackKey == lastKey }
                        if (idx >= 0) {
                            restoredInitialQueue = true
                            playbackController.playQueue(
                                tracks = tracks,
                                startIndex = idx,
                                startPositionMs = state.prefs.lastPositionMs,
                                autoPlay = false
                            )
                        }
                    }
                }
            }
        }
        viewModelScope.launch {
            playback.collect { snap ->
                val trackKey = snap.currentTrackKey
                val pausedAfterPlay = lastWasPlaying && !snap.isPlaying
                val trackChanged = trackKey != null && trackKey != lastSavedTrackKey
                if (trackKey != null && (trackChanged || pausedAfterPlay)) {
                    lastSavedTrackKey = trackKey
                    prefsStore.savePlaybackPosition(trackKey, snap.positionMs)
                }
                lastWasPlaying = snap.isPlaying
            }
        }
    }

    fun onPermissionChanged(granted: Boolean) {
        if (_hasAudioPermission.value == granted && _allTracks.value.isNotEmpty()) return
        _hasAudioPermission.value = granted
        if (granted) {
            refreshTracks()
        }
    }

    fun refreshTracks() {
        if (!_hasAudioPermission.value) return
        viewModelScope.launch {
            _isLoadingTracks.value = true
            runCatching { audioRepository.loadLocalTracks() }
                .onSuccess { _allTracks.value = it }
                .onFailure { _actionError.value = it.localizedMessage }
            _isLoadingTracks.value = false
        }
    }

    fun updateSearchQuery(query: String) {
        _searchQuery.value = query
    }

    fun toggleFavoritesFilter() {
        _favoritesOnly.value = !_favoritesOnly.value
    }

    fun toggleTheme() {
        val nextDark = !darkTheme.value
        viewModelScope.launch {
            prefsStore.setDarkTheme(nextDark)
                .onFailure { _actionError.value = it.localizedMessage }
        }
    }

    fun toggleFavorite(trackKey: String) {
        val current = favoriteKeys.value.toMutableList()
        if (trackKey in current) {
            current.remove(trackKey)
        } else {
            current.add(trackKey)
        }
        viewModelScope.launch {
            prefsStore.setFavorites(current)
                .onFailure { _actionError.value = it.localizedMessage }
        }
    }

    fun playTrack(track: AudioTrack) {
        val queue = visibleTracks.value.ifEmpty { _allTracks.value }
        val index = queue.indexOfFirst { it.trackKey == track.trackKey }
        if (index >= 0) {
            playbackController.playQueue(queue, index, 0L, autoPlay = true)
        }
    }

    fun togglePlayPause() = playbackController.togglePlayPause()

    fun seekTo(positionMs: Long) {
        playbackController.seekTo(positionMs)
    }

    fun skipNext() = playbackController.skipNext()

    fun skipPrevious() = playbackController.skipPrevious()

    fun toggleShuffle() = playbackController.toggleShuffle()

    fun cycleRepeatMode() = playbackController.cycleRepeatMode()

    fun clearError() {
        _actionError.value = null
    }

    fun prepareSignOut(onReady: () -> Unit) {
        val snap = playback.value
        val key = snap.currentTrackKey
        viewModelScope.launch {
            if (key != null) {
                prefsStore.savePlaybackPosition(key, snap.positionMs)
            }
            playbackController.release()
            onReady()
        }
    }

    override fun onCleared() {
        playbackController.release()
        super.onCleared()
    }

    private companion object {
        const val TAG = "PlayerVM"
    }
}
