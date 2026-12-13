package com.project.avi.applock

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Records a "protection active" entry after the device restarts so the
 * activity timeline explains the gap.
 */
class BootReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context?, intent: Intent?) {
        if (context == null) return
        when (intent?.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_LOCKED_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            -> Unit
            else -> return
        }

        val prefs = AppPrefs.get(context)
        // A restart always re-arms protection, even if an app was unlocked
        // shortly before the device was powered off.
        prefs.clearUnlocked()
        val config = prefs.lockConfig()
        if (config.enabled && config.lockedPackages.isNotEmpty()) {
            EventStore.add(
                context,
                "monitoring_started",
                details = "Protection resumed after restart",
            )
        }
    }
}
