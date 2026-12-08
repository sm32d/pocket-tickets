package uk.sume.pockettickets

import android.content.Context
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.core.graphics.ColorUtils

/**
 * The system's Material You colours, as ARGB values named like
 * `primary_dark`. They follow both the wallpaper and the chosen theme style.
 */
@RequiresApi(Build.VERSION_CODES.S)
fun systemColors(context: Context): Map<String, Int> =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
        roleColors(context)
    } else {
        paletteColors(context)
    }

private fun colorId(context: Context, name: String) =
    context.resources.getIdentifier(name, "color", "android")

private val accentRoles = listOf("primary", "secondary", "tertiary", "error")

private val roles = accentRoles.flatMap {
    listOf(it, "on_$it", "${it}_container", "on_${it}_container")
} + listOf(
    "surface", "on_surface", "on_surface_variant",
    "surface_dim", "surface_bright", "surface_container_lowest",
    "surface_container_low", "surface_container", "surface_container_high",
    "surface_container_highest", "outline", "outline_variant",
)

/** Android 14 and later name every role. The error ones arrived in 15. */
private fun roleColors(context: Context): Map<String, Int> = buildMap {
    for (role in roles) {
        for (mode in listOf("light", "dark")) {
            val id = colorId(context, "system_${role}_$mode")
            if (id != 0) put("${role}_$mode", context.getColor(id))
        }
    }
}

private val shades = listOf(0, 10, 50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 1000)

/** Android 12 and 13 only have tonal palettes, so roles are picked from them. */
private fun paletteColors(context: Context): Map<String, Int> = buildMap {
    // Tone 0 is black and 100 white. Tones between two shades are blended.
    fun tone(palette: String, tone: Int): Int {
        val shade = (100 - tone) * 10
        val below = shades.last { it <= shade }
        val above = shades.first { it >= shade }
        fun color(s: Int) = context.getColor(colorId(context, "system_${palette}_$s"))
        if (below == above) return color(below)
        val ratio = (shade - below).toFloat() / (above - below)
        return ColorUtils.blendARGB(color(below), color(above), ratio)
    }

    fun role(name: String, palette: String, light: Int, dark: Int) {
        put("${name}_light", tone(palette, light))
        put("${name}_dark", tone(palette, dark))
    }

    listOf("primary", "secondary", "tertiary").forEachIndexed { i, name ->
        val palette = "accent${i + 1}"
        role(name, palette, 40, 80)
        role("on_$name", palette, 100, 20)
        role("${name}_container", palette, 90, 30)
        role("on_${name}_container", palette, 10, 90)
    }
    role("surface", "neutral1", 98, 6)
    role("on_surface", "neutral1", 10, 90)
    role("surface_dim", "neutral1", 87, 6)
    role("surface_bright", "neutral1", 98, 24)
    role("surface_container_lowest", "neutral1", 100, 4)
    role("surface_container_low", "neutral1", 96, 10)
    role("surface_container", "neutral1", 94, 12)
    role("surface_container_high", "neutral1", 92, 17)
    role("surface_container_highest", "neutral1", 90, 22)
    role("on_surface_variant", "neutral2", 30, 80)
    role("outline", "neutral2", 50, 60)
    role("outline_variant", "neutral2", 80, 30)
}
