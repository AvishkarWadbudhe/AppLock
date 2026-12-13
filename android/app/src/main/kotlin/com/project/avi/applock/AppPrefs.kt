package com.project.avi.applock

import android.content.Context
import android.content.SharedPreferences
import java.util.Calendar

/**
 * Configuration snapshot read by the accessibility service.
 *
 * The values are mirrored from Flutter via the `native` method channel and
 * kept in plain SharedPreferences so the service can read them synchronously
 * without waking a Flutter engine.
 */
data class LockConfig(
    val enabled: Boolean = true,
    val delayMs: Long = 15_000L,
    val lockedPackages: Set<String> = emptySet(),
    val lockedLabels: Set<String> = emptySet(),
    val appLabel: String = "App Lock",
    val preventUninstall: Boolean = true,
    val scheduleEnabled: Boolean = false,
    val scheduleStart: Int = 22 * 60,
    val scheduleEnd: Int = 7 * 60,
    val scheduleDays: Set<Int> = setOf(1, 2, 3, 4, 5, 6, 7),
    val trustedDeviceEnabled: Boolean = false,
    val trustedDeviceAddress: String? = null,
    val biometricEnabled: Boolean = false,
    val fakePinEnabled: Boolean = false,
    val unlockMethod: String = "pin",
    val pinLength: Int = 4,
) {
    /** Mirrors `AppSettings.locksAt` on the Dart side. */
    fun enforceAt(calendar: Calendar): Boolean {
        if (!scheduleEnabled) return true
        if (scheduleDays.isEmpty()) return false

        val today = weekday(calendar)
        val previousDay = if (today == 1) 7 else today - 1
        val minutes = calendar.get(Calendar.HOUR_OF_DAY) * 60 +
            calendar.get(Calendar.MINUTE)

        if (scheduleStart == scheduleEnd) return scheduleDays.contains(today)
        if (scheduleStart < scheduleEnd) {
            return scheduleDays.contains(today) &&
                minutes >= scheduleStart && minutes < scheduleEnd
        }
        return (scheduleDays.contains(today) && minutes >= scheduleStart) ||
            (scheduleDays.contains(previousDay) && minutes < scheduleEnd)
    }

    private fun weekday(calendar: Calendar): Int {
        val day = calendar.get(Calendar.DAY_OF_WEEK)
        return if (day == Calendar.SUNDAY) 7 else day - 1
    }
}

data class AttemptInfo(
    val failedAttempts: Int,
    val lockoutRemainingMs: Long,
) {
    fun toMap(): Map<String, Any> = mapOf(
        "failedAttempts" to failedAttempts,
        "lockoutRemainingMs" to lockoutRemainingMs,
    )
}

/**
 * Process-wide access to `applock_prefs`.
 *
 * Both Flutter activities and the accessibility service live in the same
 * process, so a single instance keeps reads consistent.
 */
class AppPrefs private constructor(context: Context) {

    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    companion object {
        const val PREFS_NAME = "applock_prefs"

        const val MAX_ATTEMPTS = 5
        const val BASE_LOCKOUT_MS = 30_000L

        private const val KEY_ENABLED = "lock_enabled"
        private const val KEY_DELAY = "lock_delay_ms"
        private const val KEY_LOCKED = "locked_packages"
        private const val KEY_LOCKED_LABELS = "locked_labels"
        private const val KEY_APP_LABEL = "app_label"
        private const val KEY_PREVENT_UNINSTALL = "prevent_uninstall"
        private const val KEY_SCHEDULE_ENABLED = "schedule_enabled"
        private const val KEY_SCHEDULE_START = "schedule_start"
        private const val KEY_SCHEDULE_END = "schedule_end"
        private const val KEY_SCHEDULE_DAYS = "schedule_days"
        private const val KEY_TRUSTED_ENABLED = "trusted_device_enabled"
        private const val KEY_TRUSTED_ADDRESS = "trusted_device_address"
        private const val KEY_BIOMETRIC = "biometric_enabled"
        private const val KEY_FAKE_PIN = "fake_pin_enabled"
        private const val KEY_UNLOCK_METHOD = "unlock_method"
        private const val KEY_PIN_LENGTH = "pin_length"

        private const val KEY_UNLOCKED_PACKAGE = "unlocked_package"
        private const val KEY_UNLOCKED_AT = "unlocked_at"
        private const val KEY_UNLOCKED_LEFT_AT = "unlocked_left_at"

        private const val KEY_FAILED_ATTEMPTS = "failed_attempts"
        private const val KEY_LOCKOUT_UNTIL = "lockout_until"

        @Volatile
        private var instance: AppPrefs? = null

        fun get(context: Context): AppPrefs {
            return instance ?: synchronized(this) {
                instance ?: AppPrefs(context).also { instance = it }
            }
        }
    }

    // ---------------------------------------------------------------------
    // Lock configuration
    // ---------------------------------------------------------------------

    fun lockConfig(): LockConfig {
        val days = prefs.getStringSet(KEY_SCHEDULE_DAYS, null)
            ?.mapNotNull { it.toIntOrNull() }
            ?.toSet()
            ?: setOf(1, 2, 3, 4, 5, 6, 7)

        val packages = prefs.getStringSet(KEY_LOCKED, null)
            ?.filter { it.isNotBlank() }
            ?.toSet()
            ?: emptySet()

        val labels = prefs.getStringSet(KEY_LOCKED_LABELS, null)
            ?.filter { it.isNotBlank() }
            ?.toSet()
            ?: emptySet()

        val pinLength = prefs.getInt(KEY_PIN_LENGTH, 4)
            .takeIf { it == 4 || it == 6 }
            ?: 4

        return LockConfig(
            enabled = prefs.getBoolean(KEY_ENABLED, true),
            delayMs = prefs.getLong(KEY_DELAY, 15_000L),
            lockedPackages = packages,
            lockedLabels = labels,
            appLabel = prefs.getString(KEY_APP_LABEL, "App Lock") ?: "App Lock",
            preventUninstall = prefs.getBoolean(KEY_PREVENT_UNINSTALL, true),
            scheduleEnabled = prefs.getBoolean(KEY_SCHEDULE_ENABLED, false),
            scheduleStart = prefs.getInt(KEY_SCHEDULE_START, 22 * 60),
            scheduleEnd = prefs.getInt(KEY_SCHEDULE_END, 7 * 60),
            scheduleDays = days,
            trustedDeviceEnabled = prefs.getBoolean(KEY_TRUSTED_ENABLED, false),
            trustedDeviceAddress = prefs.getString(KEY_TRUSTED_ADDRESS, null),
            biometricEnabled = prefs.getBoolean(KEY_BIOMETRIC, false),
            fakePinEnabled = prefs.getBoolean(KEY_FAKE_PIN, false),
            unlockMethod = prefs.getString(KEY_UNLOCK_METHOD, "pin") ?: "pin",
            pinLength = pinLength,
        )
    }

    fun saveLockConfig(
        enabled: Boolean?,
        delayMs: Long?,
        lockedPackages: List<String>?,
        lockedLabels: List<String>?,
        appLabel: String?,
        preventUninstall: Boolean?,
        scheduleEnabled: Boolean?,
        scheduleStart: Int?,
        scheduleEnd: Int?,
        scheduleDays: List<Int>?,
        trustedDeviceEnabled: Boolean?,
        trustedDeviceAddress: String?,
        biometricEnabled: Boolean?,
        fakePinEnabled: Boolean?,
        unlockMethod: String?,
        pinLength: Int?,
    ) {
        val editor = prefs.edit()
        enabled?.let { editor.putBoolean(KEY_ENABLED, it) }
        delayMs?.let { editor.putLong(KEY_DELAY, it.coerceAtLeast(0L)) }
        lockedPackages?.let {
            editor.putStringSet(
                KEY_LOCKED,
                it.filter { pkg -> pkg.isNotBlank() }.toSet(),
            )
        }
        lockedLabels?.let {
            editor.putStringSet(
                KEY_LOCKED_LABELS,
                it.filter { label -> label.isNotBlank() }.toSet(),
            )
        }
        appLabel?.takeIf { it.isNotBlank() }?.let {
            editor.putString(KEY_APP_LABEL, it)
        }
        preventUninstall?.let { editor.putBoolean(KEY_PREVENT_UNINSTALL, it) }
        scheduleEnabled?.let { editor.putBoolean(KEY_SCHEDULE_ENABLED, it) }
        scheduleStart?.let { editor.putInt(KEY_SCHEDULE_START, it) }
        scheduleEnd?.let { editor.putInt(KEY_SCHEDULE_END, it) }
        scheduleDays?.let {
            editor.putStringSet(
                KEY_SCHEDULE_DAYS,
                it.map { day -> day.toString() }.toSet(),
            )
        }
        trustedDeviceEnabled?.let { editor.putBoolean(KEY_TRUSTED_ENABLED, it) }
        if (trustedDeviceEnabled == false || trustedDeviceAddress != null) {
            editor.putString(KEY_TRUSTED_ADDRESS, trustedDeviceAddress)
        }
        biometricEnabled?.let { editor.putBoolean(KEY_BIOMETRIC, it) }
        fakePinEnabled?.let { editor.putBoolean(KEY_FAKE_PIN, it) }
        unlockMethod?.let { editor.putString(KEY_UNLOCK_METHOD, it) }
        pinLength?.let { editor.putInt(KEY_PIN_LENGTH, if (it == 6) 6 else 4) }
        editor.apply()

        // Drop a stale session unlock if the package is no longer protected or
        // protection itself was turned off.
        if (enabled == false) {
            clearUnlocked()
        } else if (lockedPackages != null) {
            val unlocked = unlockedPackage
            if (unlocked != null && !lockedPackages.contains(unlocked)) {
                clearUnlocked()
            }
        }
    }

    // ---------------------------------------------------------------------
    // Session unlock tracking (drives the relock delay)
    // ---------------------------------------------------------------------

    val unlockedPackage: String?
        get() = prefs.getString(KEY_UNLOCKED_PACKAGE, null)

    val unlockedAt: Long
        get() = prefs.getLong(KEY_UNLOCKED_AT, 0L)

    /**
     * When another real app first came to the foreground while [unlockedPackage]
     * was unlocked. The relock delay is measured from this moment, not from the
     * last accessibility event inside the protected app.
     */
    val unlockedLeftAt: Long
        get() = prefs.getLong(KEY_UNLOCKED_LEFT_AT, 0L)

    fun markUnlocked(packageName: String) {
        if (packageName.isBlank()) return
        prefs.edit()
            .putString(KEY_UNLOCKED_PACKAGE, packageName)
            .putLong(KEY_UNLOCKED_AT, System.currentTimeMillis())
            .remove(KEY_UNLOCKED_LEFT_AT)
            .apply()
    }

    /** Refresh the timestamp while the unlocked app stays in the foreground. */
    fun touchUnlocked() {
        prefs.edit().putLong(KEY_UNLOCKED_AT, System.currentTimeMillis()).apply()
    }

    /** Remember when a different app took the foreground. */
    fun markLeftUnlockedApp(now: Long = System.currentTimeMillis()) {
        if (unlockedPackage == null) return
        if (unlockedLeftAt > 0L) return
        prefs.edit().putLong(KEY_UNLOCKED_LEFT_AT, now).apply()
    }

    /** Called when the protected app is in the foreground again. */
    fun clearLeftTimestamp() {
        prefs.edit().remove(KEY_UNLOCKED_LEFT_AT).apply()
    }

    fun clearUnlocked() {
        prefs.edit()
            .remove(KEY_UNLOCKED_PACKAGE)
            .remove(KEY_UNLOCKED_AT)
            .remove(KEY_UNLOCKED_LEFT_AT)
            .apply()
    }

    // ---------------------------------------------------------------------
    // Failed attempt throttling
    // ---------------------------------------------------------------------

    fun attemptState(now: Long = System.currentTimeMillis()): AttemptInfo {
        var attempts = prefs.getInt(KEY_FAILED_ATTEMPTS, 0)
        var lockoutUntil = prefs.getLong(KEY_LOCKOUT_UNTIL, 0L)

        if (lockoutUntil > 0L && lockoutUntil <= now) {
            // Lockout finished; start the next round with a clean slate.
            attempts = 0
            lockoutUntil = 0L
            prefs.edit()
                .putInt(KEY_FAILED_ATTEMPTS, 0)
                .remove(KEY_LOCKOUT_UNTIL)
                .apply()
        }

        val remaining = if (lockoutUntil > now) lockoutUntil - now else 0L
        return AttemptInfo(failedAttempts = attempts, lockoutRemainingMs = remaining)
    }

    fun recordFailedAttempt(now: Long = System.currentTimeMillis()): AttemptInfo {
        val current = attemptState(now)
        if (current.lockoutRemainingMs > 0L) return current

        val attempts = current.failedAttempts + 1
        var lockoutUntil = 0L
        if (attempts >= MAX_ATTEMPTS) {
            val rounds = (attempts / MAX_ATTEMPTS).coerceAtLeast(1)
            lockoutUntil = now + BASE_LOCKOUT_MS * rounds
        }

        val editor = prefs.edit().putInt(KEY_FAILED_ATTEMPTS, attempts)
        if (lockoutUntil > 0L) {
            editor.putLong(KEY_LOCKOUT_UNTIL, lockoutUntil)
        } else {
            editor.remove(KEY_LOCKOUT_UNTIL)
        }
        editor.apply()

        val remaining = if (lockoutUntil > now) lockoutUntil - now else 0L
        return AttemptInfo(failedAttempts = attempts, lockoutRemainingMs = remaining)
    }

    fun resetAttempts() {
        prefs.edit()
            .remove(KEY_FAILED_ATTEMPTS)
            .remove(KEY_LOCKOUT_UNTIL)
            .apply()
    }

    fun clearAll() {
        prefs.edit().clear().apply()
    }
}
