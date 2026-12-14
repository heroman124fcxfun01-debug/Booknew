package com.booknew.booknew

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.Process

/** Thanh điều khiển nghe trên bảng thông báo và màn khóa, như app nghe nhạc. */
class MediaService : Service() {
    companion object {
        private const val CHANNEL = "booknew_media"
        private const val ID = 4711

        var onAction: ((String) -> Unit)? = null
        private var instance: MediaService? = null
        private var wanted = false
        private var starting = false
        private var title = "Booknew"
        private var subtitle = ""
        private var playing = false

        fun show(context: Context, newTitle: String, newSubtitle: String, isPlaying: Boolean) {
            title = newTitle
            subtitle = newSubtitle
            playing = isPlaying
            wanted = true
            val running = instance
            if (running != null) {
                running.refresh()
            } else if (isPlaying && !starting) {
                val intent = Intent(context, MediaService::class.java)
                try {
                    starting = true
                    if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
                    else context.startService(intent)
                } catch (e: Exception) {
                    starting = false
                }
            }
        }

        fun hide() {
            wanted = false
            instance?.shutDown()
        }
    }

    private var session: MediaSession? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var foreground = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        starting = false
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(CHANNEL, "Đang nghe", NotificationManager.IMPORTANCE_LOW)
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
        session = MediaSession(this, "Booknew").apply {
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() { onAction?.invoke("toggle") }
                override fun onPause() { onAction?.invoke("toggle") }
                override fun onSkipToNext() { onAction?.invoke("next") }
                override fun onSkipToPrevious() { onAction?.invoke("prev") }
                override fun onStop() { onAction?.invoke("stop") }
            })
            isActive = true
        }
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "booknew:media")
        refresh()
        // Bị yêu cầu tắt ngay khi dịch vụ còn đang khởi động.
        if (!wanted) shutDown()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        intent?.action?.let { onAction?.invoke(it) }
        return START_NOT_STICKY
    }

    private fun serviceIntent(action: String, code: Int): PendingIntent =
        PendingIntent.getService(
            this,
            code,
            Intent(this, MediaService::class.java).setAction(action),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun button(icon: Int, label: String, action: String, code: Int): Notification.Action =
        Notification.Action.Builder(
            Icon.createWithResource(this, icon), label, serviceIntent(action, code),
        ).build()

    private fun refresh() {
        val current = session ?: return
        current.setMetadata(
            MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, title)
                .putString(MediaMetadata.METADATA_KEY_ARTIST, subtitle)
                .build(),
        )
        current.setPlaybackState(
            PlaybackState.Builder()
                .setActions(
                    PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or
                        PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_SKIP_TO_NEXT or
                        PlaybackState.ACTION_SKIP_TO_PREVIOUS or PlaybackState.ACTION_STOP,
                )
                .setState(
                    if (playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
                    PlaybackState.PLAYBACK_POSITION_UNKNOWN,
                    1f,
                )
                .build(),
        )
        val builder =
            if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
            else @Suppress("DEPRECATION") Notification.Builder(this)
        packageManager.getLaunchIntentForPackage(packageName)?.let {
            builder.setContentIntent(
                PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_IMMUTABLE),
            )
        }
        builder
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle(title)
            .setContentText(subtitle)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(playing)
            .setOnlyAlertOnce(true)
            .addAction(button(android.R.drawable.ic_media_previous, "Lùi", "prev", 1))
            .addAction(
                button(
                    if (playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
                    if (playing) "Tạm dừng" else "Nghe tiếp",
                    "toggle",
                    2,
                ),
            )
            .addAction(button(android.R.drawable.ic_media_next, "Tới", "next", 3))
            .addAction(button(android.R.drawable.ic_menu_close_clear_cancel, "Tắt", "stop", 4))
            .setStyle(
                Notification.MediaStyle()
                    .setMediaSession(current.sessionToken)
                    .setShowActionsInCompactView(0, 1, 2),
            )
        val notification = builder.build()
        if (foreground) {
            getSystemService(NotificationManager::class.java).notify(ID, notification)
        } else {
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
            } else {
                startForeground(ID, notification)
            }
            foreground = true
        }
        wakeLock?.let {
            if (playing && !it.isHeld) it.acquire()
            if (!playing && it.isHeld) it.release()
        }
    }

    private fun shutDown() {
        @Suppress("DEPRECATION")
        stopForeground(true)
        foreground = false
        instance = null
        stopSelf()
    }

    /** Quét app khỏi danh sách tác vụ thì tắt hẳn, không đọc ngầm nữa. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        shutDown()
        Process.killProcess(Process.myPid())
    }

    override fun onDestroy() {
        wakeLock?.let { if (it.isHeld) it.release() }
        session?.release()
        session = null
        if (instance === this) instance = null
        super.onDestroy()
    }
}
