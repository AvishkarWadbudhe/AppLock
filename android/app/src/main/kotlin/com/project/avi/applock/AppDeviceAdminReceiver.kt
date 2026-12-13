package com.project.avi.applock

import android.app.admin.DeviceAdminReceiver
import android.content.Context
import android.content.Intent

/**
 * Minimal device administrator used only to make App Lock harder to uninstall.
 *
 * Android does not let a normal app block its own removal, but an active device
 * administrator must be deactivated in system settings first.
 */
class AppDeviceAdminReceiver : DeviceAdminReceiver() {

    override fun onDisabled(context: Context, intent: Intent) {
        EventStore.add(
            context,
            "config_changed",
            details = "Device admin disabled; uninstall protection is off",
        )
    }
}
