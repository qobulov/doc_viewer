package com.azizbek.doc_viewer

import android.app.Activity
import android.content.ComponentName
import android.content.pm.PackageManager
import android.os.Build

/**
 * The icon in the launcher and the first picture of the next start. Each logo is an
 * activity-alias in the manifest, and one of them is on.
 */
class AppIcon(private val activity: Activity) {
    private val packages = activity.packageManager

    fun show(logo: String) {
        require(logo in LOGOS) { "Unknown logo: $logo" }
        setSplash(logo)
        if (isOn(logo)) return
        // On first: the app must never be without an icon.
        turn(logo, isOn = true)
        LOGOS.keys.filter { it != logo && isOn(it) }.forEach { turn(it, isOn = false) }
    }

    private fun setSplash(logo: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        activity.splashScreen.setSplashScreenTheme(LOGOS.getValue(logo))
    }

    private fun alias(logo: String) =
        ComponentName(activity.packageName, "com.azizbek.doc_viewer.icon_$logo")

    private fun isOn(logo: String) = when (packages.getComponentEnabledSetting(alias(logo))) {
        PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
        PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> logo == DEFAULT
        else -> false
    }

    private fun turn(logo: String, isOn: Boolean) = packages.setComponentEnabledSetting(
        alias(logo),
        if (isOn) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
        PackageManager.DONT_KILL_APP,
    )

    private companion object {
        /** On in the manifest. */
        const val DEFAULT = "winter"

        /** The names of the logos with the theme for the next start. */
        val LOGOS = mapOf(
            "winter" to R.style.Splash_winter,
            "spring" to R.style.Splash_spring,
            "summer" to R.style.Splash_summer,
            "autumn" to R.style.Splash_autumn,
            "new_year" to R.style.Splash_new_year,
            "women" to R.style.Splash_women,
            "navruz" to R.style.Splash_navruz,
            "hayit" to R.style.Splash_hayit,
            "independence" to R.style.Splash_independence,
        )
    }
}
