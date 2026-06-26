package com.autopa.autopa

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import androidx.core.app.NotificationCompat
import com.autopa.autopa.ai.AutoReplyBrain
import com.autopa.autopa.data.AppDatabase
import com.autopa.autopa.data.MessageEntity
import com.autopa.autopa.data.ThreadEntity
import kotlinx.coroutines.*
import kotlin.coroutines.resume
import kotlin.coroutines.suspendCoroutine
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import io.flutter.FlutterInjector
import android.os.Handler
import android.os.Looper

class MessageListenerService : NotificationListenerService() {

    private val TAG = "AutoPA-Listener"
    private val TARGET_PACKAGES = setOf("com.whatsapp", "com.whatsapp.w4b")
    private val DEBOUNCE_MS = 5_000L      // 5-second debounce to prevent duplicates

    private val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())
    private lateinit var brain: AutoReplyBrain
    private lateinit var db: AppDatabase
    private val debounceMap = mutableMapOf<String, Long>()
    // Track content hashes to prevent replying to same message twice
    private val recentContentHashes = mutableMapOf<String, Long>()
    private val CONTENT_HASH_TTL = 30_000L  // 30 seconds

    private lateinit var flutterEngine: FlutterEngine
    private lateinit var methodChannel: MethodChannel

    // ── Lifecycle ────────────────────────────────────────────────────────────

    override fun onCreate() {
        super.onCreate()
        db = AppDatabase.getInstance(this)
        brain = AutoReplyBrain(this)
        
        // Initialize Headless Flutter Engine
        val loader = FlutterInjector.instance().flutterLoader()
        if (!loader.initialized()) {
            loader.startInitialization(applicationContext)
            loader.ensureInitializationComplete(applicationContext, null)
        }
        flutterEngine = FlutterEngine(this)
        flutterEngine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(
                loader.findAppBundlePath(),
                "backgroundMain"
            )
        )
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.autopa/ai_channel")

        scope.launch { brain.initialize() }
        Log.i(TAG, "Service started.")
    }

    override fun onDestroy() {
        super.onDestroy()
        brain.close()
        scope.cancel()
        flutterEngine.destroy()
        Log.i(TAG, "Service stopped.")
    }

    // ── Core Interception ────────────────────────────────────────────────────

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        sbn ?: return
        if (sbn.packageName !in TARGET_PACKAGES) return

        val notif = sbn.notification
        val extras = notif.extras

        val title = extras.getString(Notification.EXTRA_TITLE) ?: return
        val text = (extras.getCharSequence(Notification.EXTRA_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: return).toString()

        // Skip group summaries
        if (notif.flags and Notification.FLAG_GROUP_SUMMARY != 0) return

        // Skip group chats (title with "messages" or contains emoji groups)
        // Only process direct 1-on-1 chats

        val threadKey = "${sbn.packageName}:${title.hashCode()}"
        val now = System.currentTimeMillis()

        // ── Dedup 1: Thread-level debounce (5 seconds) ────────────────────────
        if (now - (debounceMap[threadKey] ?: 0L) < DEBOUNCE_MS) {
            Log.d(TAG, "Debounced: [$title]")
            return
        }
        debounceMap[threadKey] = now

        // ── Dedup 2: Content hash check (same exact text within 30s) ──────────
        val contentHash = "${threadKey}:${text.hashCode()}"
        if (now - (recentContentHashes[contentHash] ?: 0L) < CONTENT_HASH_TTL) {
            Log.d(TAG, "Duplicate content skipped: [$title] '$text'")
            return
        }
        recentContentHashes[contentHash] = now

        // Cleanup old content hashes
        recentContentHashes.entries.removeIf { now - it.value > CONTENT_HASH_TTL * 2 }

        Log.d(TAG, "[$title] -> $text")

        scope.launch {
            pipeline(sbn, notif, threadKey, title, text)
        }
    }

    // ── AI Pipeline ──────────────────────────────────────────────────────────

    private suspend fun pipeline(
        sbn: StatusBarNotification,
        notif: Notification,
        threadKey: String,
        sender: String,
        text: String
    ) {
        // ── Skip our own replies ──────────────────────────────────────────────
        // If the message text matches something we recently sent, skip it
        val recentOurs = db.messageDao().getRecent(threadKey, 3)
        val isOwnReply = recentOurs.any { it.wasAutoReplied && it.text == text }
        if (isOwnReply) {
            Log.d(TAG, "Skipping own reply echo: $text")
            return
        }

        // ── Global ON/OFF gate ────────────────────────────────────────────────
        val isEnabled = db.preferenceDao().get("system_enabled") != "false"

        // ── Contact whitelist gate (unknown numbers ALWAYS active) ────────────
        val allowedContacts = db.allowedContactDao().getAll()
        val isInWhitelist = allowedContacts.any { ac ->
            ac.name.equals(sender, ignoreCase = true) ||
            sender.contains(ac.name, ignoreCase = true) ||
            ac.name.contains(sender, ignoreCase = true)
        }
        // If whitelist is empty -> reply to everyone
        // If whitelist is non-empty -> reply to listed contacts AND unknown numbers
        // "Unknown" = sender contains only digits, or starts with +, or is not in whitelist names
        val isUnknownNumber = sender.matches(Regex("^[+]?[0-9 \\-]+$")) ||
                sender.startsWith("+") ||
                sender.matches(Regex("^\\d{5,}.*"))
        val passesWhitelist = allowedContacts.isEmpty() || isInWhitelist || isUnknownNumber

        val importance = brain.classify(text)
        val rule = db.contactRuleDao().getRule(threadKey)

        // Persist incoming message
        db.messageDao().insert(MessageEntity(
            threadKey = threadKey,
            packageName = sbn.packageName,
            sender = sender,
            text = text,
            timestamp = System.currentTimeMillis(),
            importance = importance
        ))

        // Upsert thread
        val existing = db.threadDao().getByKey(threadKey)
        db.threadDao().upsert(ThreadEntity(
            threadKey = threadKey,
            packageName = sbn.packageName,
            contactName = sender,
            lastMessage = text,
            lastTimestamp = System.currentTimeMillis(),
            lastImportance = importance,
            autoRepliedCount = existing?.autoRepliedCount ?: 0
        ))

        // Emit event to Flutter UI
        AutoPAEvents.emit(mapOf(
            "type" to "newMessage",
            "threadKey" to threadKey,
            "sender" to sender,
            "text" to text,
            "importance" to importance,
            "timestamp" to System.currentTimeMillis()
        ))

        // Skip muted contacts
        if (rule?.isMuted == true) {
            Log.d(TAG, "Muted: $sender. Skipping reply.")
            return
        }

        // ── Gate: global OFF → no reply ───────────────────────────────────────
        if (!isEnabled) {
            Log.d(TAG, "System is OFF. Message stored but no reply sent.")
            return
        }
        // ── Gate: not in whitelist and not unknown → no reply ─────────────────
        if (!passesWhitelist) {
            Log.d(TAG, "$sender not in whitelist and not unknown. No reply.")
            return
        }

        // Adjust brain mode from preference (including custom)
        val savedMode = db.preferenceDao().get("current_mode") ?: "normal"
        val mode = AutoReplyBrain.Mode.values().firstOrNull { it.label == savedMode }
            ?: AutoReplyBrain.Mode.NORMAL
        brain.applyMode(mode)
        // Load custom mode text if applicable
        if (mode == AutoReplyBrain.Mode.CUSTOM) {
            brain.customModeText = db.preferenceDao().get("custom_mode_text") ?: ""
        }

        // ── First message? Send two intro messages ────────────────────────────
        val isFirstMsg = brain.isFirstMessageInThread(threadKey)
        if (isFirstMsg && mode != AutoReplyBrain.Mode.NORMAL) {
            val intro1 = brain.buildIntroMessage1()
            val intro2 = brain.buildIntroMessage2()

            val sent1 = autoReply(notif, intro1)
            if (sent1) {
                db.messageDao().insert(MessageEntity(
                    threadKey = threadKey,
                    packageName = sbn.packageName,
                    sender = brain.userName,
                    text = intro1,
                    timestamp = System.currentTimeMillis(),
                    autoReplySent = intro1,
                    wasAutoReplied = true
                ))
                val introHash1 = "${threadKey}:${intro1.hashCode()}"
                recentContentHashes[introHash1] = System.currentTimeMillis()
                Log.i(TAG, "\u2705 Intro message 1 sent to $sender")
            }

            // Small delay so WhatsApp processes the first message
            delay(1500)

            val sent2 = autoReply(notif, intro2)
            if (sent2) {
                db.messageDao().insert(MessageEntity(
                    threadKey = threadKey,
                    packageName = sbn.packageName,
                    sender = brain.userName,
                    text = intro2,
                    timestamp = System.currentTimeMillis() + 1,
                    autoReplySent = intro2,
                    wasAutoReplied = true
                ))
                val introHash2 = "${threadKey}:${intro2.hashCode()}"
                recentContentHashes[introHash2] = System.currentTimeMillis()
                db.threadDao().incrementReplyCount(threadKey)
                db.threadDao().incrementReplyCount(threadKey)
                Log.i(TAG, "\u2705 Intro message 2 sent to $sender")
            }

            // Notify Flutter
            AutoPAEvents.emit(mapOf(
                "type" to "replySent",
                "threadKey" to threadKey,
                "sender" to sender,
                "reply" to "$intro1 | $intro2",
                "importance" to importance,
                "timestamp" to System.currentTimeMillis()
            ))

            // Still process importance alert
            if (importance == "IMPORTANT") {
                postImportantAlert(sender, text, intro1)
                scope.launch(Dispatchers.Default) { brain.playImportantBeep() }
            }
            return // Done for first message, don't send another reply
        }

        // ── Generate contextual reply via Flutter MethodChannel (Gemma fallback) ───────
        val style = rule?.replyStyle ?: "friendly"
        val prompt = brain.buildPrompt(sender, threadKey, text, style)

        val reply = suspendCancellableCoroutine<String> { cont ->
            Handler(Looper.getMainLooper()).post {
                methodChannel.invokeMethod("generateReply", mapOf("prompt" to prompt), object : MethodChannel.Result {
                    override fun success(result: Any?) {
                        val raw = result as? String
                        val cleaned = raw
                            ?.substringBefore("<end_of_turn>")
                            ?.substringBefore("<start_of_turn>")
                            ?.substringBefore("<eos>")
                            ?.replace(Regex("^(Reply:|Response:|Assistant:)\\s*", RegexOption.IGNORE_CASE), "")
                            ?.trim()
                        
                        if (!cleaned.isNullOrBlank() && cleaned.length > 3) {
                            Log.i(TAG, "✅ Flutter AI reply: $cleaned")
                            cont.resume(cleaned)
                        } else {
                            Log.w(TAG, "⚠️ Flutter AI produced empty/short output, falling back to heuristic")
                            scope.launch { cont.resume(brain.smartReply(text, sender, threadKey)) }
                        }
                    }

                    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                        Log.e(TAG, "Flutter MethodChannel Error: $errorCode - $errorMessage")
                        scope.launch { cont.resume(brain.smartReply(text, sender, threadKey)) }
                    }

                    override fun notImplemented() {
                        Log.e(TAG, "Flutter MethodChannel Not Implemented")
                        scope.launch { cont.resume(brain.smartReply(text, sender, threadKey)) }
                    }
                })
            }
        }
        
        Log.i(TAG, "Generated reply for $sender: $reply")

        // Auto-send
        val sent = autoReply(notif, reply)

        if (sent) {
            // Record our reply
            db.messageDao().insert(MessageEntity(
                threadKey = threadKey,
                packageName = sbn.packageName,
                sender = brain.userName,
                text = reply,
                timestamp = System.currentTimeMillis(),
                autoReplySent = reply,
                wasAutoReplied = true
            ))
            db.threadDao().incrementReplyCount(threadKey)

            // Also add the reply text to content hash map to prevent echo processing
            val replyHash = "${threadKey}:${reply.hashCode()}"
            recentContentHashes[replyHash] = System.currentTimeMillis()

            // Notify Flutter
            AutoPAEvents.emit(mapOf(
                "type" to "replySent",
                "threadKey" to threadKey,
                "sender" to sender,
                "reply" to reply,
                "importance" to importance,
                "timestamp" to System.currentTimeMillis()
            ))

            Log.i(TAG, "✅ Auto-reply sent to $sender")
        }

        // Important message: play long beep and show alert
        if (importance == "IMPORTANT") {
            postImportantAlert(sender, text, reply)
            // Play beep on a separate thread to not block
            scope.launch(Dispatchers.Default) {
                brain.playImportantBeep()
            }
        }
    }

    // ── Auto-Reply via RemoteInput ────────────────────────────────────────────

    private fun autoReply(notif: Notification, replyText: String): Boolean {
        val actions = notif.actions ?: return false
        for (action in actions) {
            val remoteInputs: Array<android.app.RemoteInput> = action.remoteInputs ?: continue
            if (remoteInputs.isEmpty()) continue
            val intent = Intent()
            val bundle = Bundle()
            remoteInputs.forEach { bundle.putCharSequence(it.resultKey, replyText) }
            android.app.RemoteInput.addResultsToIntent(remoteInputs, intent, bundle)
            return try {
                action.actionIntent.send(this, 0, intent)
                true
            } catch (e: PendingIntent.CanceledException) {
                Log.e(TAG, "Reply PendingIntent cancelled: ${e.message}")
                false
            }
        }
        Log.w(TAG, "No RemoteInput found on notification.")
        return false
    }

    // ── Important Alert Notification ─────────────────────────────────────────

    private fun postImportantAlert(sender: String, text: String, reply: String) {
        val channelId = "autopa_alerts"
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        nm.createNotificationChannel(
            NotificationChannel(channelId, "AutoPA Alerts", NotificationManager.IMPORTANCE_HIGH)
                .apply { enableVibration(true) }
        )
        nm.notify(
            (System.currentTimeMillis() % 100_000).toInt(),
            NotificationCompat.Builder(this, channelId)
                .setContentTitle("\u26A0\uFE0F IMPORTANT from $sender")
                .setContentText(text)
                .setStyle(
                    NotificationCompat.BigTextStyle()
                        .bigText("\uD83D\uDCE9 $text\n\n\u2705 Auto-replied: \"$reply\"")
                )
                .setSmallIcon(android.R.drawable.ic_dialog_alert)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .build()
        )
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) = Unit
}
