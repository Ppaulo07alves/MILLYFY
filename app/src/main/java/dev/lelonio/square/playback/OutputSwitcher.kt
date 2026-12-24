package dev.lelonio.square.playback

import android.content.Context
import android.content.Intent
import android.media.MediaRouter2
import android.os.Build
import android.provider.Settings

/**
 * Android's own ways to send the sound elsewhere.
 *
 * The app has no speaker list of its own: Bluetooth belongs to the system,
 * which already knows every speaker, headphone and Echo paired with the phone,
 * and moves whatever is playing to the one picked.
 */
object OutputSwitcher {

    private const val DIALOG = "com.android.systemui.action.LAUNCH_MEDIA_OUTPUT_DIALOG"
    private const val PANEL = "com.android.settings.panel.action.MEDIA_OUTPUT"

    /** The list of speakers this music can go to; false where the phone has none to show. */
    fun choose(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val shown = runCatching { MediaRouter2.getInstance(context).showSystemOutputSwitcher() }
            if (shown.getOrDefault(false)) return true
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val ask = Intent(DIALOG)
                .setPackage("com.android.systemui")
                .putExtra("package_name", context.packageName)
            val heard = runCatching { context.packageManager.queryBroadcastReceivers(ask, 0).isNotEmpty() }
            if (heard.getOrDefault(false)) {
                context.sendBroadcast(ask)
                return true
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val panel = Intent(PANEL)
                .putExtra("com.android.settings.panel.extra.PACKAGE_NAME", context.packageName)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (runCatching { context.startActivity(panel) }.isSuccess) return true
        }
        return false
    }

    /** The phone's Bluetooth page, where a new speaker is paired. */
    fun pair(context: Context) {
        listOf(Settings.ACTION_BLUETOOTH_SETTINGS, Settings.ACTION_SETTINGS).firstOrNull { action ->
            runCatching {
                context.startActivity(Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }.isSuccess
        }
    }
}
