package com.project.avi.applock

import android.app.AppOpsManager
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.LauncherActivityInfo
import android.content.pm.LauncherApps
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.os.Process
import android.os.UserManager
import android.provider.Settings
import android.bluetooth.BluetoothManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {

    companion object {
        private const val CHANNEL = "com.project.avi.applock/native"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInstalledApps" -> loadInstalledApps(result)
                    "getPermissionStatus" -> result.success(permissionStatus())
                    "openUsageAccessSettings" -> {
                        startSettings(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                        result.success(null)
                    }
                    "openAccessibilitySettings" -> {
                        startSettings(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                        result.success(null)
                    }
                    "openBatteryOptimizationSettings" -> {
                        startSettings(
                            Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
                        )
                        result.success(null)
                    }
                    "requestBatteryOptimizationExemption" -> {
                        val request = Intent(
                            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                            Uri.parse("package:$packageName"),
                        )
                        startSettings(request)
                        result.success(null)
                    }
                    "openAppSettings" -> {
                        val target = call.argument<String>("packageName")
                            ?.takeIf { it.isNotBlank() }
                            ?: packageName
                        startSettings(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$target"),
                            ),
                        )
                        result.success(null)
                    }
                    "updateLockConfig" -> {
                        saveLockConfig(call)
                        result.success(null)
                    }
                    "getSecurityEvents" -> result.success(EventStore.getAll(this))
                    "addSecurityEvent" -> {
                        EventStore.add(
                            this,
                            call.argument<String>("type") ?: "config_changed",
                            call.argument<String>("packageName"),
                            call.argument<String>("appLabel"),
                            call.argument<String>("details"),
                        )
                        result.success(null)
                    }
                    "clearSecurityEvents" -> {
                        EventStore.clear(this)
                        result.success(null)
                    }
                    "getPairedDevices" -> result.success(pairedDevices())
                    "isDeviceAdminActive" -> result.success(isDeviceAdminActive())
                    "requestDeviceAdmin" -> {
                        requestDeviceAdmin()
                        result.success(null)
                    }
                    "removeDeviceAdmin" -> {
                        removeDeviceAdmin()
                        result.success(null)
                    }
                    "getAttemptState" -> result.success(
                        AppPrefs.get(this).attemptState().toMap(),
                    )
                    "recordFailedAttempt" -> result.success(
                        recordAppLockFailedAttempt(),
                    )
                    "resetFailedAttempts" -> {
                        AppPrefs.get(this).resetAttempts()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // ---------------------------------------------------------------------
    // Installed apps
    // ---------------------------------------------------------------------

    private fun loadInstalledApps(result: MethodChannel.Result) {
        Thread {
            val apps = try {
                queryLauncherApps()
            } catch (error: Exception) {
                runOnUiThread { result.error("app_query_failed", error.message, null) }
                return@Thread
            }
            runOnUiThread { result.success(apps) }
        }.start()
    }

    private fun queryLauncherApps(): List<Map<String, Any?>> {
        val manager = packageManager
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val resolved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            manager.queryIntentActivities(
                intent,
                PackageManager.ResolveInfoFlags.of(0L),
            )
        } else {
            @Suppress("DEPRECATION")
            manager.queryIntentActivities(intent, 0)
        }

        val seen = HashSet<String>(resolved.size)
        val apps = ArrayList<Map<String, Any?>>(resolved.size)
        for (info in resolved) {
            val activityInfo = info.activityInfo ?: continue
            val packageName = activityInfo.packageName ?: continue
            if (packageName == this.packageName || !seen.add(packageName)) continue

            val applicationInfo = activityInfo.applicationInfo
            val label = try {
                activityInfo.loadLabel(manager).toString()
            } catch (_: Exception) {
                packageName
            }
            val isSystem = applicationInfo != null &&
                (applicationInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
            val icon = IconLoader.load(manager, packageName)

            apps.add(
                mapOf(
                    "packageName" to packageName,
                    "label" to label,
                    "isSystem" to isSystem,
                    "isWork" to false,
                    "icon" to icon,
                ),
            )
        }
        appendWorkProfileApps(seen, apps)
        apps.sortBy { (it["label"] as? String)?.lowercase() ?: "" }
        return apps
    }

    /**
     * Adds apps from a work profile when Android lets this app see that
     * profile. Profiles that are hidden by the device policy are skipped.
     */
    private fun appendWorkProfileApps(
        seen: MutableSet<String>,
        apps: MutableList<Map<String, Any?>>,
    ) {
        val launcherApps = try {
            getSystemService(Context.LAUNCHER_APPS_SERVICE) as? LauncherApps
        } catch (_: Exception) {
            null
        } ?: return
        val userManager = try {
            getSystemService(Context.USER_SERVICE) as? UserManager
        } catch (_: Exception) {
            null
        } ?: return

        val currentUser = Process.myUserHandle()
        val profiles = try {
            userManager.userProfiles
        } catch (_: Exception) {
            return
        }

        for (profile in profiles) {
            if (profile == currentUser) continue
            val activities: List<LauncherActivityInfo> = try {
                launcherApps.getActivityList(null, profile)
            } catch (_: SecurityException) {
                continue
            } catch (_: Exception) {
                continue
            }
            for (activity in activities) {
                val packageName = activity.componentName?.packageName ?: continue
                if (packageName == this.packageName || !seen.add(packageName)) {
                    continue
                }
                val label = try {
                    activity.label?.toString() ?: packageName
                } catch (_: Exception) {
                    packageName
                }
                val applicationInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    try {
                        activity.applicationInfo
                    } catch (_: Exception) {
                        null
                    }
                } else {
                    null
                }
                val isSystem = applicationInfo != null &&
                    (applicationInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
                val icon = try {
                    IconLoader.fromDrawable(activity.getBadgedIcon(0))
                } catch (_: Exception) {
                    null
                }
                apps.add(
                    mapOf(
                        "packageName" to packageName,
                        "label" to label,
                        "isSystem" to isSystem,
                        "isWork" to true,
                        "icon" to icon,
                    ),
                )
            }
        }
    }

    // ---------------------------------------------------------------------
    // Permissions
    // ---------------------------------------------------------------------

    private fun permissionStatus(): Map<String, Any> {
        return mapOf(
            "usageAccess" to hasUsageAccess(),
            "accessibility" to hasAccessibility(),
            "batteryOptimization" to isBatteryOptimizationExempt(),
            "deviceAdmin" to isDeviceAdminActive(),
        )
    }

    private fun hasUsageAccess(): Boolean {
        return try {
            val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                appOps.unsafeCheckOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    packageName,
                )
            } else {
                @Suppress("DEPRECATION")
                appOps.checkOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    packageName,
                )
            }
            mode == AppOpsManager.MODE_ALLOWED
        } catch (_: Exception) {
            false
        }
    }

    private fun hasAccessibility(): Boolean {
        val expected = ComponentName(this, LockAccessibilityService::class.java)
        return try {
            val enabled = Settings.Secure.getString(
                contentResolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
            ) ?: return false
            enabled.split(':').any { entry ->
                ComponentName.unflattenFromString(entry) == expected
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun isBatteryOptimizationExempt(): Boolean {
        return try {
            val power = getSystemService(Context.POWER_SERVICE) as PowerManager
            power.isIgnoringBatteryOptimizations(packageName)
        } catch (_: Exception) {
            false
        }
    }

    // ---------------------------------------------------------------------
    // Uninstall protection (device admin)
    // ---------------------------------------------------------------------

    private fun adminComponent(): ComponentName =
        ComponentName(this, AppDeviceAdminReceiver::class.java)

    private fun isDeviceAdminActive(): Boolean {
        return try {
            val policy = getSystemService(Context.DEVICE_POLICY_SERVICE)
                as? DevicePolicyManager
                ?: return false
            policy.isAdminActive(adminComponent())
        } catch (_: Exception) {
            false
        }
    }

    private fun requestDeviceAdmin() {
        val intent = Intent(DevicePolicyManager.ACTION_ADD_DEVICE_ADMIN).apply {
            putExtra(DevicePolicyManager.EXTRA_DEVICE_ADMIN, adminComponent())
            putExtra(
                DevicePolicyManager.EXTRA_ADD_EXPLANATION,
                "App Lock uses device admin so it cannot be uninstalled while " +
                    "your protection is on.",
            )
        }
        try {
            startActivity(intent)
        } catch (_: Exception) {
            // Some OEMs hide the device admin screen.
        }
    }

    private fun removeDeviceAdmin() {
        try {
            val policy = getSystemService(Context.DEVICE_POLICY_SERVICE)
                as? DevicePolicyManager
                ?: return
            policy.removeActiveAdmin(adminComponent())
        } catch (_: Exception) {
            // Not active or removed by the system.
        }
    }

    private fun recordAppLockFailedAttempt(): Map<String, Any> {
        val prefs = AppPrefs.get(this)
        val before = prefs.attemptState()
        val state = prefs.recordFailedAttempt()
        if (state.failedAttempts > before.failedAttempts) {
            val label = getString(R.string.app_name)
            EventStore.add(
                this,
                "unlock_failed",
                packageName,
                label,
                "Incorrect PIN attempt on App Lock",
            )
            if (state.lockoutRemainingMs > 0L) {
                val seconds = state.lockoutRemainingMs / 1000
                EventStore.add(
                    this,
                    "lockout",
                    packageName,
                    label,
                    "Too many attempts. Locked for ${seconds}s",
                )
            }
        }
        return state.toMap()
    }

    private fun startSettings(intent: Intent) {
        try {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        } catch (_: Exception) {
            // Some OEM builds remove individual settings screens.
            try {
                startActivity(
                    Intent(Settings.ACTION_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
            } catch (_: Exception) {
                // Give up silently; the UI keeps a manual hint.
            }
        }
    }

    // ---------------------------------------------------------------------
    // Configuration + Bluetooth
    // ---------------------------------------------------------------------

    private fun saveLockConfig(call: io.flutter.plugin.common.MethodCall) {
        val days = call.argument<List<Int>>("scheduleDays")
            ?: call.argument<List<Number>>("scheduleDays")
                ?.mapNotNull { it.toInt() }
        val packages = call.argument<List<String>>("lockedPackages")

        AppPrefs.get(this).saveLockConfig(
            enabled = call.argument<Boolean>("enabled"),
            delayMs = call.argument<Number>("delayMs")?.toLong(),
            lockedPackages = packages,
            lockedLabels = call.argument<List<String>>("lockedLabels"),
            appLabel = call.argument<String>("appLabel"),
            preventUninstall = call.argument<Boolean>("preventUninstall"),
            scheduleEnabled = call.argument<Boolean>("scheduleEnabled"),
            scheduleStart = call.argument<Number>("scheduleStart")?.toInt(),
            scheduleEnd = call.argument<Number>("scheduleEnd")?.toInt(),
            scheduleDays = days,
            trustedDeviceEnabled = call.argument<Boolean>("trustedDeviceEnabled"),
            trustedDeviceAddress = call.argument<String>("trustedDeviceAddress"),
            biometricEnabled = call.argument<Boolean>("biometricEnabled"),
            fakePinEnabled = call.argument<Boolean>("fakePinEnabled"),
            unlockMethod = call.argument<String>("unlockMethod"),
            pinLength = call.argument<Number>("pinLength")?.toInt(),
        )
    }

    private fun pairedDevices(): List<Map<String, String>> {
        return try {
            val manager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
            val adapter = manager?.adapter ?: return emptyList()
            adapter.bondedDevices
                ?.map { device ->
                    mapOf(
                        "name" to (device.name ?: "Unknown device"),
                        "address" to (device.address ?: ""),
                    )
                }
                ?.filter { (it["address"] as String).isNotEmpty() }
                ?: emptyList()
        } catch (_: SecurityException) {
            // BLUETOOTH_CONNECT has not been granted yet.
            emptyList()
        } catch (_: Exception) {
            emptyList()
        }
    }
}
