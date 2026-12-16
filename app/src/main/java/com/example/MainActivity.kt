package com.example

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import androidx.credentials.CredentialManager
import androidx.lifecycle.ViewModelProvider.AndroidViewModelFactory.Companion.APPLICATION_KEY
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import com.example.auth.authStateFlow
import com.example.auth.signOutUser
import com.example.data.AuthenticatedPrefsStore
import com.example.data.LocalAudioRepository
import com.example.data.LocalGuestPrefsStore
import com.example.data.PrefsStore
import com.example.player.PlaybackController
import com.example.ui.PlayerViewModel
import com.example.ui.screens.AuthScreen
import com.example.ui.screens.LibraryScreen
import com.example.ui.theme.AziPlayerTheme
import com.google.firebase.Firebase
import com.google.firebase.auth.auth
import com.google.firebase.firestore.FirebaseFirestore

class MainActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        configureHighRefreshRate()

        setContent {
            AppRoot()
        }
    }

    private fun configureHighRefreshRate() {
        val display = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display
        } else {
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay
        } ?: return

        val currentMode = display.mode
        val bestMode = display.supportedModes
            .filter {
                it.physicalWidth == currentMode.physicalWidth &&
                    it.physicalHeight == currentMode.physicalHeight
            }
            .maxByOrNull { it.refreshRate }

        val params = window.attributes
        if (bestMode != null) {
            params.preferredDisplayModeId = bestMode.modeId
            params.preferredRefreshRate = bestMode.refreshRate
        }
        window.attributes = params
    }
}

@Composable
private fun AppRoot() {
    val context = LocalContext.current
    val auth = Firebase.auth
    val currentUser by auth.authStateFlow().collectAsStateWithLifecycle(initialValue = auth.currentUser)
    var guestMode by remember { mutableStateOf(LocalGuestPrefsStore.isGuestSessionActive(context)) }
    val user = currentUser

    if (user != null) {
        if (guestMode) {
            LaunchedEffect(user.uid) {
                LocalGuestPrefsStore.setGuestSessionActive(context, false)
                guestMode = false
            }
        }
        key(user.uid) {
            PlayerSessionRoot(
                sessionKey = user.uid,
                isGuest = false,
                userEmail = user.email,
                prefsStoreFactory = { app ->
                    val databaseId = app.getString(R.string.firestore_database_id)
                    val db = FirebaseFirestore.getInstance(databaseId)
                    AuthenticatedPrefsStore(db, user.uid)
                },
                onExitSession = { credentialManager, scope ->
                    signOutUser(credentialManager = credentialManager, scope = scope)
                }
            )
        }
    } else if (guestMode) {
        key("guest") {
            PlayerSessionRoot(
                sessionKey = "guest",
                isGuest = true,
                userEmail = null,
                prefsStoreFactory = { app -> LocalGuestPrefsStore(app) },
                onExitSession = { _, _ ->
                    LocalGuestPrefsStore.setGuestSessionActive(context, false)
                    guestMode = false
                }
            )
        }
    } else {
        AziPlayerTheme(darkTheme = true) {
            AuthScreen(
                onAuthSuccess = {},
                onContinueAsGuest = {
                    LocalGuestPrefsStore.setGuestSessionActive(context, true)
                    guestMode = true
                }
            )
        }
    }
}

@Composable
private fun PlayerSessionRoot(
    sessionKey: String,
    isGuest: Boolean,
    userEmail: String?,
    prefsStoreFactory: (android.app.Application) -> PrefsStore,
    onExitSession: (CredentialManager, kotlinx.coroutines.CoroutineScope) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val credentialManager = remember(context) { CredentialManager.create(context) }

    val viewModel: PlayerViewModel = viewModel(
        key = sessionKey,
        factory = viewModelFactory {
            initializer {
                val app = checkNotNull(this[APPLICATION_KEY])
                PlayerViewModel(
                    prefsStore = prefsStoreFactory(app),
                    audioRepository = LocalAudioRepository(app),
                    playbackController = PlaybackController(app),
                    )
            }
        }
    )

    val audioPermission = remember {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
    }

    val permissionsToRequest = remember(audioPermission) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            arrayOf(audioPermission, Manifest.permission.POST_NOTIFICATIONS)
        } else {
            arrayOf(audioPermission)
        }
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestMultiplePermissions()
    ) { results ->
        val audioGranted = results[audioPermission] == true || hasAudioPermission(context, audioPermission)
        viewModel.onPermissionChanged(audioGranted)
    }

    LaunchedEffect(sessionKey) {
        val granted = hasAudioPermission(context, audioPermission)
        viewModel.onPermissionChanged(granted)
        if (!granted) {
            permissionLauncher.launch(permissionsToRequest)
        }
    }

    val darkTheme by viewModel.darkTheme.collectAsStateWithLifecycle()
    val tracks by viewModel.visibleTracks.collectAsStateWithLifecycle()
    val currentTrack by viewModel.currentTrack.collectAsStateWithLifecycle()
    val playback by viewModel.playback.collectAsStateWithLifecycle()
    val favoriteKeys by viewModel.favoriteKeys.collectAsStateWithLifecycle()
    val hasPermission by viewModel.hasAudioPermission.collectAsStateWithLifecycle()
    val isLoadingTracks by viewModel.isLoadingTracks.collectAsStateWithLifecycle()
    val searchQuery by viewModel.searchQuery.collectAsStateWithLifecycle()
    val favoritesOnly by viewModel.favoritesOnly.collectAsStateWithLifecycle()
    val actionError by viewModel.actionError.collectAsStateWithLifecycle()

    AziPlayerTheme(darkTheme = darkTheme) {
        LibraryScreen(
            tracks = tracks,
            currentTrack = currentTrack,
            playback = playback,
            favoriteKeys = favoriteKeys,
            hasAudioPermission = hasPermission,
            isLoadingTracks = isLoadingTracks,
            darkTheme = darkTheme,
            searchQuery = searchQuery,
            favoritesOnly = favoritesOnly,
            isGuest = isGuest,
            userEmail = userEmail,
            actionError = actionError,
            onRequestPermission = { permissionLauncher.launch(permissionsToRequest) },
            onRefreshTracks = viewModel::refreshTracks,
            onSearchQueryChange = viewModel::updateSearchQuery,
            onToggleFavoritesFilter = viewModel::toggleFavoritesFilter,
            onToggleTheme = viewModel::toggleTheme,
            onSignOut = {
                viewModel.prepareSignOut {
                    onExitSession(credentialManager, scope)
                }
            },
            onPlayTrack = viewModel::playTrack,
            onTogglePlayPause = viewModel::togglePlayPause,
            onSeekTo = viewModel::seekTo,
            onSkipNext = viewModel::skipNext,
            onSkipPrevious = viewModel::skipPrevious,
            onToggleShuffle = viewModel::toggleShuffle,
            onCycleRepeat = viewModel::cycleRepeatMode,
            onToggleFavorite = viewModel::toggleFavorite,
            onClearError = viewModel::clearError
        )
    }
}

private fun hasAudioPermission(context: Context, permission: String): Boolean {
    return ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED
}
