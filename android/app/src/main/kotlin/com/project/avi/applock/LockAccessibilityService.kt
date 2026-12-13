package com.project.avi.applock

import android.accessibilityservice.AccessibilityService
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.inputmethod.InputMethodManager
import android.widget.Toast
import java.util.ArrayDeque
import java.util.Calendar
import java.util.Locale

/**
 * Watches window changes to know which app is in the foreground.
 *
 * When a protected package appears it launches [LockActivity] on top of it.
 * The service only reads the foreground package name; it never inspects screen
 * content, text, or input.
 */
class LockAccessibilityService : AccessibilityService() {

    companion object {
        private const val TAG = "AppLockService"
        private const val LAUNCH_DEBOUNCE_MS = 1_200L

        /**
         * Windows that can briefly take accessibility focus without the user
         * actually leaving the protected app. Treating these as a real app
         * switch is what caused the lock screen to reappear while scrolling
         * inside apps such as Instagram.
         */
        private val OVERLAY_PACKAGES = setOf(
            "android",
            "com.android.systemui",
            "com.android.permissioncontroller",
            "com.google.android.permissioncontroller",
            "com.samsung.android.app.cocktailbarservice",
            "com.samsung.android.service.peoplestripe",
        )

        /**
         * Windows that host an uninstall confirmation. When uninstall
         * protection is on, an uninstall prompt for App Lock or a protected app
         * is cancelled before the user can confirm it.
         */
        private val INSTALLER_PACKAGES = setOf(
            "com.android.packageinstaller",
            "com.google.android.packageinstaller",
            "com.samsung.android.packageinstaller",
            "com.miui.packageinstaller",
            "com.miui.securitycenter",
            "com.coloros.safecenter",
            "com.oppo.safe",
            "com.vivo.permissionmanager",
        )

        private val SETTINGS_PACKAGES = setOf(
            "com.android.settings",
            "com.samsung.android.settings",
        )

        private const val UNINSTALL_DEBOUNCE_MS = 1_000L
        private const val MAX_NODES_PER_WINDOW = 250
    }

    private var screenReceiverRegistered = false
    private var lastLaunchPackage: String? = null
    private var lastLaunchAt = 0L
    private var lastUninstallBlockAt = 0L

    private val screenOffReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == Intent.ACTION_SCREEN_OFF) {
                AppPrefs.get(this@LockAccessibilityService).clearUnlocked()
            }
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        registerScreenReceiver()
        EventStore.add(
            this,
            "monitoring_started",
            details = "Protection service is active",
        )
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val isWindowChange = when (event.eventType) {
            AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED,
            AccessibilityEvent.TYPE_WINDOWS_CHANGED,
            -> true
            // Uninstall dialogs often fill in their text after the window
            // appears, so content changes are also inspected. They are never
            // used for app locking.
            AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED -> false
            else -> return
        }

        val packageName = event.packageName?.toString() ?: return
        if (packageName.isBlank() || packageName == this.packageName) return

        val prefs = AppPrefs.get(this)
        val config = prefs.lockConfig()

        // Uninstall protection stays active even while app locking is paused.
        if (handleUninstallAttempt(packageName, event, config)) return
        if (!isWindowChange) return
        if (!config.enabled) return

        val now = System.currentTimeMillis()
        val unlocked = prefs.unlockedPackage

        if (unlocked != null &&
            unlocked != packageName &&
            !isTransientOverlay(packageName)
        ) {
            // Another real app took the foreground. Start (or finish) the
            // relock countdown from this moment. Keyboard, notification shade,
            // and other overlay windows are ignored so they cannot make a
            // protected app look abandoned while the user is still inside it.
            val leftAt = prefs.unlockedLeftAt
            if (leftAt <= 0L) {
                prefs.markLeftUnlockedApp(now)
            } else if (now - leftAt >= config.delayMs) {
                prefs.clearUnlocked()
            }
        }

        if (packageName in config.lockedPackages) {
            if (shouldBypass(config)) return

            if (prefs.unlockedPackage == packageName) {
                val leftAt = prefs.unlockedLeftAt
                val awayMs = if (leftAt > 0L) now - leftAt else 0L
                if (leftAt > 0L && awayMs >= config.delayMs) {
                    // The user was away longer than the relock delay.
                    prefs.clearUnlocked()
                } else {
                    // Still inside the session-unlocked app. Refresh the
                    // timestamp and cancel any pending relock.
                    prefs.touchUnlocked()
                    prefs.clearLeftTimestamp()
                    return
                }
            }

            if (LockActivity.isVisible) return
            launchLock(packageName)
        }
    }

    /** True for system windows that float above the current app. */
    private fun isTransientOverlay(packageName: String): Boolean {
        if (packageName in OVERLAY_PACKAGES) return true
        if (packageName.startsWith("com.android.systemui")) return true

        return try {
            val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
            imm?.enabledInputMethodList?.any { it.packageName == packageName } == true
        } catch (_: Exception) {
            false
        }
    }

    // ---------------------------------------------------------------------
    // Uninstall protection
    // ---------------------------------------------------------------------

    /**
     * Best-effort interception of uninstall prompts.
     *
     * Android does not let a normal app block uninstalls. Device admin covers
     * App Lock itself; this method additionally watches the system installer
     * and the uninstall dialogs in Settings and dismisses any confirmation
     * whose text names App Lock or a protected package.
     *
     * Window text is only read for installer/settings confirmation windows,
     * never for regular apps.
     *
     * Returns true when a prompt was dismissed.
     */
    private fun handleUninstallAttempt(
        windowPackage: String,
        event: AccessibilityEvent,
        config: LockConfig,
    ): Boolean {
        if (!config.preventUninstall) return false
        if (!isUninstallCandidate(windowPackage, event)) return false

        val now = System.currentTimeMillis()
        if (now - lastUninstallBlockAt < UNINSTALL_DEBOUNCE_MS) return true

        val text = collectWindowText(event)
        if (!looksLikeUninstallPrompt(event, text)) return false

        val (targetPackage, targetLabel) = findProtectedTarget(text, config)
            ?: return false
        lastUninstallBlockAt = now
        performGlobalAction(GLOBAL_ACTION_BACK)

        EventStore.add(
            this,
            "uninstall_blocked",
            packageName = targetPackage,
            appLabel = targetLabel,
            details = "Blocked an uninstall prompt for a protected app",
        )
        Toast.makeText(
            this,
            "Uninstall protection: $targetLabel stays installed",
            Toast.LENGTH_SHORT,
        ).show()
        return true
    }

    private fun isUninstallCandidate(
        windowPackage: String,
        event: AccessibilityEvent,
    ): Boolean {
        if (windowPackage in INSTALLER_PACKAGES) return true
        if (windowPackage !in SETTINGS_PACKAGES) return false
        // In Settings only a dialog/alert can carry an uninstall confirmation.
        // App details and other settings screens are ignored so routine
        // browsing never triggers a content read.
        val className = event.className?.toString()?.lowercase(Locale.US).orEmpty()
        return className.contains("dialog") ||
            className.contains("alert") ||
            className.contains("uninstall")
    }

    private fun looksLikeUninstallPrompt(
        event: AccessibilityEvent,
        text: String,
    ): Boolean {
        val className = event.className?.toString()?.lowercase(Locale.US).orEmpty()
        if (className.contains("uninstall")) return true
        return text.contains("uninstall") ||
            text.contains("remove app") ||
            text.contains("delete app")
    }

    /** Joins the text of the active window so app labels can be matched. */
    private fun collectWindowText(event: AccessibilityEvent): String {
        val builder = StringBuilder()
        event.text.forEach { builder.append(it).append(' ') }
        event.contentDescription?.let { builder.append(it).append(' ') }

        val root = try {
            rootInActiveWindow
        } catch (_: Exception) {
            null
        }
        if (root != null) {
            val queue = ArrayDeque<AccessibilityNodeInfo>()
            queue.add(root)
            var visited = 0
            while (queue.isNotEmpty() && visited < MAX_NODES_PER_WINDOW) {
                val node = queue.removeFirst()
                node.text?.let { builder.append(it).append(' ') }
                node.contentDescription?.let { builder.append(it).append(' ') }
                for (index in 0 until node.childCount) {
                    try {
                        node.getChild(index)?.let { queue.add(it) }
                    } catch (_: Exception) {
                        // The window changed while it was being traversed.
                    }
                }
                visited++
            }
        }
        return builder.toString().lowercase(Locale.US)
    }

    /**
     * Finds the protected app mentioned in [text]. The package may be unknown
     * when only a label is shown, in which case the label is still reported.
     */
    private fun findProtectedTarget(
        text: String,
        config: LockConfig,
    ): Pair<String?, String>? {
        if (text.contains(this.packageName.lowercase(Locale.US))) {
            return this.packageName to config.appLabel
        }
        config.lockedPackages.firstOrNull {
            text.contains(it.lowercase(Locale.US))
        }?.let { packageName ->
            val label = config.lockedLabels.firstOrNull {
                text.contains(it.lowercase(Locale.US))
            } ?: packageName
            return packageName to label
        }
        if (text.contains(config.appLabel.lowercase(Locale.US))) {
            return this.packageName to config.appLabel
        }
        config.lockedLabels.firstOrNull {
            text.contains(it.lowercase(Locale.US))
        }?.let { label -> return null to label }
        return null
    }

    override fun onInterrupt() {
        // Nothing to do; the service only reacts to foreground changes.
    }

    override fun onDestroy() {
        unregisterScreenReceiver()
        super.onDestroy()
    }

    private fun shouldBypass(config: LockConfig): Boolean {
        if (!config.enforceAt(Calendar.getInstance())) return true
        if (config.trustedDeviceEnabled) {
            val address = config.trustedDeviceAddress
            if (!address.isNullOrBlank() && isTrustedDeviceConnected(address)) {
                return true
            }
        }
        return false
    }

    private fun launchLock(packageName: String) {
        val now = System.currentTimeMillis()
        if (lastLaunchPackage == packageName &&
            now - lastLaunchAt < LAUNCH_DEBOUNCE_MS
        ) {
            return
        }
        lastLaunchPackage = packageName
        lastLaunchAt = now

        val intent = Intent(this, LockActivity::class.java).apply {
            putExtra(LockActivity.EXTRA_PACKAGE, packageName)
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS,
            )
        }
        try {
            startActivity(intent)
        } catch (error: Exception) {
            Log.w(TAG, "Unable to open lock screen for $packageName", error)
        }
    }

    // ---------------------------------------------------------------------
    // Trusted Bluetooth devices
    // ---------------------------------------------------------------------

    private fun isTrustedDeviceConnected(address: String): Boolean {
        return try {
            val manager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
                ?: return false
            val adapter = manager.adapter ?: return false
            if (!adapter.isEnabled) return false

            val profiles = intArrayOf(
                BluetoothProfile.HEADSET,
                BluetoothProfile.A2DP,
                BluetoothProfile.GATT,
                BluetoothProfile.GATT_SERVER,
            )
            profiles.any { profile ->
                try {
                    manager.getConnectedDevices(profile).any { device ->
                        address.equals(device.address, ignoreCase = true)
                    }
                } catch (_: SecurityException) {
                    false
                } catch (_: Exception) {
                    false
                }
            }
        } catch (_: SecurityException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    // ---------------------------------------------------------------------
    // Screen off handling
    // ---------------------------------------------------------------------

    private fun registerScreenReceiver() {
        if (screenReceiverRegistered) return
        val filter = IntentFilter(Intent.ACTION_SCREEN_OFF)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(screenOffReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("DEPRECATION")
            registerReceiver(screenOffReceiver, filter)
        }
        screenReceiverRegistered = true
    }

    private fun unregisterScreenReceiver() {
        if (!screenReceiverRegistered) return
        try {
            unregisterReceiver(screenOffReceiver)
        } catch (_: IllegalArgumentException) {
            // Already unregistered.
        }
        screenReceiverRegistered = false
    }
}
