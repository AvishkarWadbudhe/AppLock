package com.project.avi.applock

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Native host for the dedicated lock-screen Flutter engine.
 *
 * It loads the `lockMain` entrypoint, which renders the PIN/biometric UI and
 * performs all credential checks. This activity never decides on its own
 * whether a PIN is correct.
 */
class LockActivity : FlutterFragmentActivity() {

    companion object {
        private const val CHANNEL = "com.project.avi.applock/lock"
        const val EXTRA_PACKAGE = "locked_package"

        /** True while the lock UI is in front of the user. */
        @Volatile
        var isVisible: Boolean = false
            private set
    }

    private var currentPackage: String? = null

    override fun getDartEntrypointFunctionName(): String = "lockMain"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        currentPackage = intent?.getStringExtra(EXTRA_PACKAGE)
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getLockRequest" -> result.success(buildLockRequest())
                    "unlock" -> {
                        completeUnlock()
                        result.success(null)
                    }
                    "recordFailedAttempt" -> {
                        val prefs = AppPrefs.get(this)
                        val before = prefs.attemptState()
                        val state = prefs.recordFailedAttempt()
                        if (state.failedAttempts > before.failedAttempts) {
                            val label = resolveLabel(currentPackage)
                            EventStore.add(
                                this,
                                "unlock_failed",
                                currentPackage,
                                label,
                                "Incorrect PIN attempt",
                            )
                            if (state.lockoutRemainingMs > 0L) {
                                val seconds = state.lockoutRemainingMs / 1000
                                EventStore.add(
                                    this,
                                    "lockout",
                                    currentPackage,
                                    label,
                                    "Too many attempts. Locked for ${seconds}s",
                                )
                            }
                        }
                        result.success(state.toMap())
                    }
                    "resetFailedAttempts" -> {
                        AppPrefs.get(this).resetAttempts()
                        result.success(null)
                    }
                    "getAttemptState" -> result.success(
                        AppPrefs.get(this).attemptState().toMap(),
                    )
                    "logDecoyAttempt" -> {
                        EventStore.add(
                            this,
                            "decoy_unlock",
                            currentPackage,
                            call.argument<String>("appLabel") ?: resolveLabel(currentPackage),
                            "Decoy PIN entered",
                        )
                        result.success(null)
                    }
                    "logEvent" -> {
                        EventStore.add(
                            this,
                            call.argument<String>("type") ?: "config_changed",
                            call.argument<String>("packageName") ?: currentPackage,
                            call.argument<String>("appLabel"),
                            call.argument<String>("details"),
                        )
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun buildLockRequest(): Map<String, Any?>? {
        val packageName = currentPackage
            ?: intent?.getStringExtra(EXTRA_PACKAGE)
            ?: return null
        currentPackage = packageName

        val config = AppPrefs.get(this).lockConfig()
        return mapOf(
            "packageName" to packageName,
            "appLabel" to resolveLabel(packageName),
            "icon" to AppResolver.icon(this, packageName, 192),
            "biometricEnabled" to config.biometricEnabled,
            "fakePinEnabled" to config.fakePinEnabled,
            "unlockMethod" to config.unlockMethod,
            "pinLength" to config.pinLength,
        )
    }

    private fun resolveLabel(packageName: String?): String {
        if (packageName.isNullOrBlank()) return "Protected app"
        return AppResolver.label(this, packageName)
    }

    private fun completeUnlock() {
        val packageName = currentPackage
        val prefs = AppPrefs.get(this)
        prefs.resetAttempts()
        if (!packageName.isNullOrBlank()) {
            prefs.markUnlocked(packageName)
            EventStore.add(
                this,
                "unlock_success",
                packageName,
                resolveLabel(packageName),
                "Unlocked with App Lock",
            )
        }
        finish()
    }

    override fun onResume() {
        super.onResume()
        isVisible = true
    }

    override fun onPause() {
        isVisible = false
        super.onPause()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val nextPackage = intent.getStringExtra(EXTRA_PACKAGE)
        if (nextPackage != null && nextPackage != currentPackage) {
            // A different protected app is now in the foreground. Restart the
            // activity so the Flutter engine loads the correct app details.
            currentPackage = nextPackage
            recreate()
        }
    }

    override fun onDestroy() {
        isVisible = false
        super.onDestroy()
    }
}
