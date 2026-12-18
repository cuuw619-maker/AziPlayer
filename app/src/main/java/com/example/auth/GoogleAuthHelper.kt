package com.example.auth

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.credentials.ClearCredentialStateRequest
import androidx.credentials.Credential
import androidx.credentials.CredentialManager
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import com.example.R
import com.google.android.libraries.identity.googleid.GetGoogleIdOption
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential.Companion.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL
import com.google.firebase.Firebase
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseNetworkException
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseAuthException
import com.google.firebase.auth.FirebaseUser
import com.google.firebase.auth.GoogleAuthProvider
import com.google.firebase.auth.auth
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import java.security.MessageDigest

tailrec fun Context?.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}

@SuppressLint("DiscouragedApi")
fun resolveWebClientId(context: Context): String? {
    val direct = runCatching { context.getString(R.string.default_web_client_id) }
        .getOrNull()
        ?.trim()
        ?.takeIf { it.isNotEmpty() }
    if (direct != null) return direct

    val res = context.resources
    val resId = res.getIdentifier("default_web_client_id", "string", context.packageName)
        .takeIf { it != 0 }
        ?: res.getIdentifier("default_web_client_id", "string", "com.example")
    if (resId == 0) return null
    return runCatching { res.getString(resId) }
        .getOrNull()
        ?.trim()
        ?.takeIf { it.isNotEmpty() }
}

fun getAppSigningSha1(context: Context): String? {
    return runCatching {
        val pm = context.packageManager
        val pkg = context.packageName
        val certs = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val info = pm.getPackageInfo(pkg, PackageManager.GET_SIGNING_CERTIFICATES)
            val signingInfo = info.signingInfo
            if (signingInfo != null) {
                if (signingInfo.hasMultipleSigners()) signingInfo.apkContentsSigners
                else signingInfo.signingCertificateHistory
            } else null
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(pkg, PackageManager.GET_SIGNATURES).signatures
        }
        val bytes = certs?.firstOrNull()?.toByteArray() ?: return@runCatching null
        val digest = MessageDigest.getInstance("SHA-1").digest(bytes)
        digest.joinToString(":") { "%02X".format(it) }
    }.getOrNull()
}

fun getFirebaseAuthOrNull(context: Context): FirebaseAuth? {
    val app = if (FirebaseApp.getApps(context).isNotEmpty()) {
        FirebaseApp.getInstance()
    } else {
        runCatching { FirebaseApp.initializeApp(context) }.getOrNull()
    }
    return if (app != null) {
        runCatching { Firebase.auth }.getOrNull()
    } else {
        null
    }
}

fun isGoogleSignInConfigured(context: Context): Boolean {
    return getFirebaseAuthOrNull(context) != null && resolveWebClientId(context) != null
}

fun FirebaseAuth.authStateFlow(): Flow<FirebaseUser?> = callbackFlow {
    val listener = FirebaseAuth.AuthStateListener { auth ->
        trySend(auth.currentUser)
    }
    addAuthStateListener(listener)
    awaitClose { removeAuthStateListener(listener) }
}

private const val AUTH_PREFS = "azi_auth_session_flags"
private const val KEY_AUTO_SIGN_IN_BLOCKED = "auto_signin_blocked_until_manual"

fun isAutoSignInBlocked(context: Context): Boolean {
    return context.getSharedPreferences(AUTH_PREFS, Context.MODE_PRIVATE)
        .getBoolean(KEY_AUTO_SIGN_IN_BLOCKED, false)
}

fun setAutoSignInBlocked(context: Context, blocked: Boolean) {
    context.getSharedPreferences(AUTH_PREFS, Context.MODE_PRIVATE)
        .edit()
        .putBoolean(KEY_AUTO_SIGN_IN_BLOCKED, blocked)
        .apply()
}

fun attemptAutoSignIn(
    context: Context,
    credentialManager: CredentialManager,
    onAuthSuccess: () -> Unit,
    onUnauthenticated: () -> Unit,
    scope: CoroutineScope
): Job? {
    val auth = getFirebaseAuthOrNull(context) ?: run {
        onUnauthenticated()
        return null
    }
    // Never invoke Credential Manager again if Firebase already holds a persisted authenticated user
    if (auth.currentUser != null) {
        setAutoSignInBlocked(context, false)
        onAuthSuccess()
        return null
    }
    if (isAutoSignInBlocked(context)) {
        onUnauthenticated()
        return null
    }
    val activity = context.findActivity() ?: run {
        onUnauthenticated()
        return null
    }
    val clientId = resolveWebClientId(context) ?: run {
        onUnauthenticated()
        return null
    }
    val googleIdOption = GetGoogleIdOption.Builder()
        .setFilterByAuthorizedAccounts(true)
        .setServerClientId(clientId)
        .setAutoSelectEnabled(true)
        .build()
    val request = GetCredentialRequest.Builder()
        .addCredentialOption(googleIdOption)
        .build()

    return scope.launch {
        try {
            val cred = credentialManager.getCredential(activity, request).credential
            if (cred is CustomCredential && cred.type == TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
                val token = GoogleIdTokenCredential.createFrom(cred.data).idToken
                auth.signInWithCredential(GoogleAuthProvider.getCredential(token, null)).await()
                setAutoSignInBlocked(context, false)
                onAuthSuccess()
            } else {
                setAutoSignInBlocked(context, true)
                onUnauthenticated()
            }
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            setAutoSignInBlocked(context, true)
            onUnauthenticated()
        }
    }
}

private suspend fun signInWithCredentialResult(
    auth: FirebaseAuth,
    cred: Credential
): Boolean {
    if (cred is CustomCredential && cred.type == TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
        val token = GoogleIdTokenCredential.createFrom(cred.data).idToken
        auth.signInWithCredential(GoogleAuthProvider.getCredential(token, null)).await()
        return true
    }
    return false
}

private fun formatCredentialError(context: Context, e: Exception): String {
    val raw = listOfNotNull(
        e.message,
        e.localizedMessage,
        (e as? GetCredentialException)?.errorMessage?.toString(),
        (e as? FirebaseAuthException)?.errorCode
    ).joinToString(" | ")
    val lower = raw.lowercase()
    val sha1 = getAppSigningSha1(context)
    val shaHint = if (!sha1.isNullOrBlank()) " SHA-1 этой сборки: $sha1." else ""

    return when {
        e is FirebaseNetworkException ->
            "Нет подключения к сети или недоступны сервисы Google. Проверьте интернет и повторите вход."
        e is FirebaseAuthException && e.errorCode == "ERROR_OPERATION_NOT_ALLOWED" ->
            "Провайдер Google Sign-In не включён в Firebase Console -> Authentication -> Sign-in method."
        "28444" in lower || "developer console" in lower || "10:" in lower || "sha" in lower || "developer_error" in lower ->
            "Ошибка настройки Google Sign-In для ${context.packageName} (проверьте SHA-1 и Web Client ID в Firebase Console / app/json/json.json).$shaHint Детали: $raw"
        e is NoCredentialException ->
            "Не найден доступный Google-аккаунт на устройстве, либо SHA-1 этой сборки не зарегистрирован в Firebase Console.$shaHint"
        raw.isNotBlank() ->
            "Ошибка входа Google: $raw.$shaHint"
        else ->
            "Не удалось выполнить вход через Google.$shaHint"
    }
}

fun onGoogleSignInClicked(
    context: Context,
    credentialManager: CredentialManager,
    onAuthSuccess: () -> Unit,
    onAuthError: (String) -> Unit,
    scope: CoroutineScope,
    onAuthCancelled: () -> Unit = {}
) {
    val auth = getFirebaseAuthOrNull(context) ?: run {
        onAuthError("Вход через Google недоступен: отсутствует конфигурация Firebase (app/json/json.json).")
        return
    }
    if (auth.currentUser != null) {
        setAutoSignInBlocked(context, false)
        onAuthSuccess()
        return
    }
    val activity = context.findActivity() ?: run {
        onAuthError("Не удалось открыть Google Sign-In без активного экрана.")
        return
    }
    val clientId = resolveWebClientId(context) ?: run {
        onAuthError("Вход через Google недоступен: отсутствует default_web_client_id в app/json/json.json.")
        return
    }

    val primaryRequest = GetCredentialRequest.Builder()
        .addCredentialOption(GetSignInWithGoogleOption.Builder(serverClientId = clientId).build())
        .build()

    val fallbackGoogleIdRequest = GetCredentialRequest.Builder()
        .addCredentialOption(
            GetGoogleIdOption.Builder()
                .setFilterByAuthorizedAccounts(false)
                .setServerClientId(clientId)
                .setAutoSelectEnabled(false)
                .build()
        )
        .build()

    scope.launch {
        try {
            val primaryCred = try {
                credentialManager.getCredential(activity, primaryRequest).credential
            } catch (cancel: GetCredentialCancellationException) {
                throw cancel
            } catch (primaryErr: GetCredentialException) {
                Log.w("Auth", "Primary GetSignInWithGoogleOption failed (${primaryErr.type}), trying GetGoogleIdOption fallback", primaryErr)
                credentialManager.getCredential(activity, fallbackGoogleIdRequest).credential
            }

            if (signInWithCredentialResult(auth, primaryCred)) {
                setAutoSignInBlocked(context, false)
                onAuthSuccess()
            } else {
                onAuthError("Получен неподдерживаемый тип учётных данных Google.")
            }
        } catch (e: GetCredentialCancellationException) {
            Log.w("Auth", "Google Sign-In flow cancelled or dismissed: ${e.message}", e)
            onAuthCancelled()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.e("Auth", "Google Sign-In failed", e)
            onAuthError(formatCredentialError(context, e))
        }
    }
}

fun signOutUser(
    context: Context,
    credentialManager: CredentialManager,
    scope: CoroutineScope,
    beforeSignOut: () -> Unit = {},
    onSignOutComplete: () -> Unit = {}
) {
    setAutoSignInBlocked(context, true)
    // Detach ALL Firestore snapshot listeners BEFORE revoking auth credentials to prevent PERMISSION_DENIED!
    beforeSignOut()
    scope.launch {
        withContext(NonCancellable) {
            try {
                credentialManager.clearCredentialState(ClearCredentialStateRequest())
            } catch (e: Exception) {
                Log.w("Auth", "Failed to clear credential state: ${e.message}")
            } finally {
                runCatching { Firebase.auth.signOut() }
                onSignOutComplete()
            }
        }
    }
}
