package com.autopa.autopa

import android.content.Intent
import android.provider.Settings
import android.service.notification.NotificationListenerService
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.*
import com.autopa.autopa.ai.AutoReplyBrain
import com.autopa.autopa.data.AppDatabase
import android.app.Activity
import android.net.Uri
import android.util.Log
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val METHOD_CHANNEL = "com.autopa/bridge"
    private val EVENT_CHANNEL = "com.autopa/events"
    private val scope = MainScope()
    private val MODEL_PICK_CODE = 9001
    private var pendingModelResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // ── EventChannel: push real-time events to Flutter ───────────────────
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    AutoPAEvents.register(events)
                }
                override fun onCancel(arguments: Any?) {
                    AutoPAEvents.register(null)
                }
            })

        // ── MethodChannel: Flutter → Android commands ────────────────────────
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                val db = AppDatabase.getInstance(applicationContext)
                when (call.method) {

                    "openNotificationSettings" -> {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        result.success(true)
                    }

                    "isNotificationAccessGranted" -> {
                        val enabled = Settings.Secure.getString(
                            contentResolver, "enabled_notification_listeners"
                        )?.contains(packageName) ?: false
                        result.success(enabled)
                    }

                    "setMode" -> {
                        val mode = call.argument<String>("mode") ?: "normal"
                        scope.launch(Dispatchers.IO) {
                            db.preferenceDao().set("current_mode", mode)
                        }
                        result.success(true)
                    }

                    "setCustomModeText" -> {
                        val text = call.argument<String>("text") ?: ""
                        scope.launch(Dispatchers.IO) {
                            db.preferenceDao().set("custom_mode_text", text)
                        }
                        result.success(true)
                    }

                    "getCustomModeText" -> {
                        scope.launch(Dispatchers.IO) {
                            val text = db.preferenceDao().get("custom_mode_text") ?: ""
                            withContext(Dispatchers.Main) { result.success(text) }
                        }
                    }

                    "getGemmaStatus" -> {
                        // Dummy response, now handled by Flutter
                        result.success(mapOf(
                            "isReady" to true,
                            "modelName" to "Flutter Model",
                            "status" to "Managed by Flutter"
                        ))
                    }

                    "pickModelFile" -> {
                        pendingModelResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        startActivityForResult(intent, MODEL_PICK_CODE)
                    }

                    "getMode" -> {
                        scope.launch(Dispatchers.IO) {
                            val mode = db.preferenceDao().get("current_mode") ?: "normal"
                            withContext(Dispatchers.Main) { result.success(mode) }
                        }
                    }

                    "getConversations" -> {
                        scope.launch(Dispatchers.IO) {
                            val threads = db.threadDao().getAll()
                            val list = threads.map { t ->
                                val rule = db.contactRuleDao().getRule(t.threadKey)
                                mapOf(
                                    "threadKey" to t.threadKey,
                                    "sender" to t.contactName,
                                    "packageName" to t.packageName,
                                    "lastMessage" to t.lastMessage,
                                    "lastTimestamp" to t.lastTimestamp,
                                    "importance" to t.lastImportance,
                                    "autoReplied" to t.autoRepliedCount,
                                    "isVip" to (rule?.isVip ?: false),
                                    "isMuted" to (rule?.isMuted ?: false),
                                    "style" to (rule?.replyStyle ?: "friendly")
                                )
                            }
                            withContext(Dispatchers.Main) { result.success(list) }
                        }
                    }

                    "setContactRule" -> {
                        val threadKey = call.argument<String>("threadKey") ?: ""
                        val isVip = call.argument<Boolean>("isVip") ?: false
                        val isMuted = call.argument<Boolean>("isMuted") ?: false
                        val style = call.argument<String>("style") ?: "friendly"
                        scope.launch(Dispatchers.IO) {
                            db.contactRuleDao().upsert(
                                com.autopa.autopa.data.ContactRuleEntity(
                                    threadKey = threadKey,
                                    isVip = isVip,
                                    isMuted = isMuted,
                                    replyStyle = style
                                )
                            )
                        }
                        result.success(true)
                    }

                    "getStats" -> {
                        scope.launch(Dispatchers.IO) {
                            val todayStart = System.currentTimeMillis() - (24 * 60 * 60 * 1000)
                            val total = db.messageDao().countAutoRepliesSince(todayStart)
                            val important = db.messageDao().countImportantSince(todayStart)
                            withContext(Dispatchers.Main) {
                                result.success(mapOf(
                                    "repliedToday" to total,
                                    "importantToday" to important
                                ))
                            }
                        }
                    }

                    "startForegroundService" -> {
                        val intent = Intent(this@MainActivity, AssistantForegroundService::class.java)
                        startForegroundService(intent)
                        result.success(true)
                    }

                    "setUserName" -> {
                        val name = call.argument<String>("name") ?: "Gopal"
                        scope.launch(Dispatchers.IO) {
                            db.preferenceDao().set("user_name", name)
                        }
                        result.success(true)
                    }

                    "getUserName" -> {
                        scope.launch(Dispatchers.IO) {
                            val name = db.preferenceDao().get("user_name") ?: "Gopal"
                            withContext(Dispatchers.Main) { result.success(name) }
                        }
                    }


                    // ── Global ON/OFF ────────────────────────────────────────
                    "setEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        scope.launch(Dispatchers.IO) {
                            db.preferenceDao().set("system_enabled", if (enabled) "true" else "false")
                        }
                        result.success(true)
                    }

                    "isEnabled" -> {
                        scope.launch(Dispatchers.IO) {
                            val v = db.preferenceDao().get("system_enabled")
                            withContext(Dispatchers.Main) { result.success(v != "false") }
                        }
                    }

                    // ── Contact Whitelist ─────────────────────────────────────
                    "getAllowedContacts" -> {
                        scope.launch(Dispatchers.IO) {
                            val contacts = db.allowedContactDao().getAll()
                            val list = contacts.map { mapOf("id" to it.id, "name" to it.name) }
                            withContext(Dispatchers.Main) { result.success(list) }
                        }
                    }

                    "addAllowedContact" -> {
                        val name = call.argument<String>("name") ?: ""
                        if (name.isBlank()) { result.error("INVALID", "Name is empty", null); return@setMethodCallHandler }
                        scope.launch(Dispatchers.IO) {
                            db.allowedContactDao().insert(
                                com.autopa.autopa.data.AllowedContactEntity(name = name.trim())
                            )
                            withContext(Dispatchers.Main) { result.success(true) }
                        }
                    }

                    "removeAllowedContact" -> {
                        val name = call.argument<String>("name") ?: ""
                        scope.launch(Dispatchers.IO) {
                            db.allowedContactDao().deleteByName(name)
                            withContext(Dispatchers.Main) { result.success(true) }
                        }
                    }

                    // ── Phone Book Contacts ───────────────────────────────────
                    "getPhoneContacts" -> {
                        scope.launch(Dispatchers.IO) {
                            val contacts = mutableListOf<Map<String, String>>()
                            try {
                                val cursor = contentResolver.query(
                                    android.provider.ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                                    arrayOf(
                                        android.provider.ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                                        android.provider.ContactsContract.CommonDataKinds.Phone.NUMBER
                                    ),
                                    null, null,
                                    android.provider.ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME + " ASC"
                                )
                                cursor?.use {
                                    val nameIdx = it.getColumnIndex(android.provider.ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
                                    val numIdx = it.getColumnIndex(android.provider.ContactsContract.CommonDataKinds.Phone.NUMBER)
                                    val seen = mutableSetOf<String>()
                                    while (it.moveToNext()) {
                                        val name = it.getString(nameIdx) ?: continue
                                        if (seen.add(name.lowercase())) {
                                            contacts.add(mapOf(
                                                "name" to name,
                                                "number" to (it.getString(numIdx) ?: "")
                                            ))
                                        }
                                    }
                                }
                            } catch (e: Exception) {
                                android.util.Log.e("MainActivity", "Failed to read contacts: ${e.message}")
                            }
                            withContext(Dispatchers.Main) { result.success(contacts) }
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        super.onDestroy()
        scope.cancel()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == MODEL_PICK_CODE) {
            val result = pendingModelResult
            pendingModelResult = null

            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                result?.success(mapOf(
                    "success" to false,
                    "error" to "File selection cancelled"
                ))
                return
            }

            val uri = data.data!!
            Log.i("MainActivity", "Model file selected: $uri")

            scope.launch(Dispatchers.IO) {
                try {
                    val destFile = File(filesDir, "model.gguf")
                    contentResolver.openInputStream(uri)?.use { input ->
                        FileOutputStream(destFile).use { output ->
                            input.copyTo(output)
                        }
                    }
                    val modelPath = destFile.absolutePath
                    withContext(Dispatchers.Main) {
                        result?.success(mapOf(
                            "success" to true,
                            "path" to modelPath
                        ))
                    }
                } catch(e: Exception) {
                    withContext(Dispatchers.Main) {
                        result?.success(mapOf(
                            "success" to false,
                            "error" to "Failed to copy model file: ${e.message}"
                        ))
                    }
                }
            }
        }
    }
}
