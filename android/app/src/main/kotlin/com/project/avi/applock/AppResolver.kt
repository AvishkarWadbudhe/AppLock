package com.project.avi.applock

import android.content.Context
import android.content.pm.LauncherActivityInfo
import android.content.pm.LauncherApps
import android.os.Build
import android.os.UserHandle
import android.os.UserManager

/**
 * Resolves labels and icons for packages that may live in a work profile.
 *
 * Cross-profile access is best-effort: Android may hide another profile from
 * the app, in which case we fall back to the package name and a placeholder.
 */
object AppResolver {

    fun label(context: Context, packageName: String): String {
        if (packageName.isBlank()) return "Protected app"

        try {
            val info = context.packageManager.getApplicationInfo(packageName, 0)
            return context.packageManager.getApplicationLabel(info).toString()
        } catch (_: Exception) {
            // The package is probably only installed in another profile.
        }

        for (activity in launcherActivities(context, packageName)) {
            val label = activity.label?.toString()
            if (!label.isNullOrBlank()) return label
        }
        return packageName
    }

    fun icon(context: Context, packageName: String, sizePx: Int): ByteArray? {
        try {
            val drawable = context.packageManager.getApplicationIcon(packageName)
            return IconLoader.fromDrawable(drawable, sizePx)
        } catch (_: Exception) {
            // Try the launcher APIs below for work-profile apps.
        }

        for (activity in launcherActivities(context, packageName)) {
            val drawable = try {
                activity.getBadgedIcon(0)
            } catch (_: Exception) {
                null
            }
            val bytes = IconLoader.fromDrawable(drawable, sizePx)
            if (bytes != null) return bytes
        }
        return null
    }

    private fun launcherActivities(
        context: Context,
        packageName: String,
    ): List<LauncherActivityInfo> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) {
            return emptyList()
        }
        val launcherApps = try {
            context.getSystemService(Context.LAUNCHER_APPS_SERVICE) as? LauncherApps
        } catch (_: Exception) {
            null
        } ?: return emptyList()

        val activities = ArrayList<LauncherActivityInfo>()
        for (profile in profiles(context)) {
            try {
                activities.addAll(launcherApps.getActivityList(packageName, profile))
            } catch (_: SecurityException) {
                // This profile is not visible to App Lock.
            } catch (_: Exception) {
                // Some OEMs throw for disabled or managed profiles.
            }
        }
        return activities
    }

    private fun profiles(context: Context): List<UserHandle> {
        return try {
            val manager = context.getSystemService(Context.USER_SERVICE) as? UserManager
                ?: return emptyList()
            manager.userProfiles
        } catch (_: Exception) {
            emptyList()
        }
    }
}
