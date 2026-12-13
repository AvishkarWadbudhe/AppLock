package com.project.avi.applock

import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import java.io.ByteArrayOutputStream

/** Renders launcher icons to PNG bytes for the Flutter app picker and lock UI. */
object IconLoader {

    private const val ICON_SIZE_PX = 96

    fun load(
        packageManager: PackageManager,
        packageName: String,
        sizePx: Int = ICON_SIZE_PX,
    ): ByteArray? {
        return try {
            fromDrawable(packageManager.getApplicationIcon(packageName), sizePx)
        } catch (_: Exception) {
            null
        }
    }

    fun fromDrawable(drawable: Drawable?, sizePx: Int = ICON_SIZE_PX): ByteArray? {
        drawable ?: return null
        return try {
            val bitmap = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            drawable.setBounds(0, 0, sizePx, sizePx)
            drawable.draw(canvas)
            val output = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
            bitmap.recycle()
            output.toByteArray()
        } catch (_: Exception) {
            null
        } catch (_: OutOfMemoryError) {
            null
        }
    }
}
