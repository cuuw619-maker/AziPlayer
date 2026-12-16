package com.example.ui.theme

import android.app.Activity
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat

private val AziDarkColorScheme = darkColorScheme(
    primary = ChampagneGold,
    onPrimary = ChampagneOnGold,
    primaryContainer = ChampagneGoldMuted,
    onPrimaryContainer = ChampagneGold,
    secondary = WarmIvory,
    onSecondary = ObsidianBackground,
    secondaryContainer = ObsidianSurfaceContainerHigh,
    onSecondaryContainer = WarmIvory,
    background = ObsidianBackground,
    onBackground = WarmIvory,
    surface = ObsidianSurface,
    onSurface = WarmIvory,
    surfaceVariant = ObsidianSurfaceContainer,
    onSurfaceVariant = MutedSlate,
    surfaceContainerLow = ObsidianSurface,
    surfaceContainer = ObsidianSurfaceContainer,
    surfaceContainerHigh = ObsidianSurfaceContainerHigh,
    outline = DarkOutline,
    outlineVariant = DarkOutline,
    error = DarkError,
    onError = DarkOnError
)

private val AziLightColorScheme = lightColorScheme(
    primary = DeepBronzeGold,
    onPrimary = LightOnGold,
    primaryContainer = DeepBronzeContainer,
    onPrimaryContainer = ObsidianInk,
    secondary = ObsidianInk,
    onSecondary = AlabasterSurface,
    secondaryContainer = AlabasterSurfaceContainerHigh,
    onSecondaryContainer = ObsidianInk,
    background = AlabasterBackground,
    onBackground = ObsidianInk,
    surface = AlabasterSurface,
    onSurface = ObsidianInk,
    surfaceVariant = AlabasterSurfaceContainer,
    onSurfaceVariant = WarmGraphite,
    surfaceContainerLow = AlabasterSurface,
    surfaceContainer = AlabasterSurfaceContainer,
    surfaceContainerHigh = AlabasterSurfaceContainerHigh,
    outline = LightOutline,
    outlineVariant = LightOutline,
    error = LightError,
    onError = LightOnError
)

private val AziShapes = Shapes(
    extraSmall = RoundedCornerShape(10.dp),
    small = RoundedCornerShape(14.dp),
    medium = RoundedCornerShape(20.dp),
    large = RoundedCornerShape(28.dp),
    extraLarge = RoundedCornerShape(36.dp)
)

@Composable
fun AziPlayerTheme(
    darkTheme: Boolean = true,
    content: @Composable () -> Unit
) {
    val colorScheme = if (darkTheme) AziDarkColorScheme else AziLightColorScheme
    val view = LocalView.current
    if (!view.isInEditMode) {
        SideEffect {
            val window = (view.context as? Activity)?.window ?: return@SideEffect
            val insetsController = WindowCompat.getInsetsController(window, view)
            insetsController.isAppearanceLightStatusBars = !darkTheme
            insetsController.isAppearanceLightNavigationBars = !darkTheme
        }
    }

    MaterialTheme(
        colorScheme = colorScheme,
        typography = AziTypography,
        shapes = AziShapes,
        content = content
    )
}
