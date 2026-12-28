package com.azizbek.doc_viewer

import android.app.Activity
import android.app.ActivityOptions
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.window.SplashScreen

/**
 * What the icons start. Android closes every screen that was started from an icon when
 * that icon is turned off, so the app itself runs in a task of its own, which no icon owns:
 * an open document stays open when the icon changes.
 */
class LauncherActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val app = Intent(this, MainActivity::class.java)
            .setAction(Intent.ACTION_MAIN)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(app, splashWithLogo())
        finish()
    }

    /** Without this Android leaves the logo out when an app starts its own screen. */
    private fun splashWithLogo(): Bundle? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return null
        return ActivityOptions.makeBasic()
            .setSplashScreenStyle(SplashScreen.SPLASH_SCREEN_STYLE_ICON)
            .toBundle()
    }
}
