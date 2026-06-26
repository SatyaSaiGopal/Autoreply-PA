package com.autopa.autopa

import android.app.*
import android.content.Intent
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import com.autopa.autopa.ai.AutoReplyBrain
import kotlinx.coroutines.*

/**
 * AssistantForegroundService: Keeps the AutoPA AI pipeline warm.
 * Runs as a foreground service with a persistent notification.
 * This prevents Android from killing the process during heavy usage periods.
 */
class AssistantForegroundService : Service() {
    private val TAG = "AutoPA-FGService"
    private val CHANNEL_ID = "autopa_fg"
    private val NOTIF_ID = 1000
    private val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())

    override fun onCreate() {
        super.onCreate()
        startForeground(NOTIF_ID, buildNotification())
        Log.i(TAG, "Foreground service started.")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        return START_STICKY // Restart automatically if killed
    }

    override fun onDestroy() {
        super.onDestroy()
        scope.cancel()
        Log.i(TAG, "Foreground service stopped.")
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun buildNotification(): Notification {
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "AutoPA Service", NotificationManager.IMPORTANCE_MIN)
                .apply { description = "AutoPA is running in the background" }
        )
        val openIntent = PendingIntent.getActivity(
            this, 0,
            packageManager.getLaunchIntentForPackage(packageName),
            PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("AutoPA")
            .setContentText("Monitoring messages — tap to open")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setOngoing(true)
            .setContentIntent(openIntent)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .build()
    }
}
