package com.autopa.autopa.ai

import android.content.Context
import android.media.AudioManager
import android.media.ToneGenerator
import android.util.Log
import com.autopa.autopa.data.AppDatabase
import com.autopa.autopa.data.MessageEntity
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.delay

/**
 * AutoReplyBrain: Central AI pipeline for Gopal (Sir).
 *
 * Pipeline:
 *  1. Classify message with weighted scoring (IMPORTANT / CASUAL)
 *  2. On FIRST message from a contact: send two intro messages
 *  3. Fetch recent 5 messages from Room for context
 *  4. Build prompt and generate via Gemma (falls back to smart heuristic)
 *  5. Play long beep for IMPORTANT messages
 */
class AutoReplyBrain(private val context: Context) {
    private val TAG = "AutoReplyBrain"
    val db = AppDatabase.getInstance(context)

    enum class Mode(val label: String) {
        NORMAL("normal"), BUSY("busy"), SLEEPING("sleeping"), DRIVING("driving"), CUSTOM("custom")
    }

    var currentMode = Mode.NORMAL
    var customModeText = ""  // User-defined mode text like "in a meeting", "at gym"
    var userName = "Gopal"

    /** Get the display text for the current mode */
    fun getModeDisplayText(): String = when (currentMode) {
        Mode.BUSY -> "busy"
        Mode.SLEEPING -> "sleeping"
        Mode.DRIVING -> "driving"
        Mode.NORMAL -> "available"
        Mode.CUSTOM -> customModeText.ifBlank { "busy" }
    }

    // ── Init ─────────────────────────────────────────────────────────────────

    suspend fun initialize() = withContext(Dispatchers.IO) {
        userName = db.preferenceDao().get("user_name") ?: "Gopal"
        val savedMode = db.preferenceDao().get("current_mode")
        currentMode = Mode.values().firstOrNull { it.label == savedMode } ?: Mode.NORMAL
        customModeText = db.preferenceDao().get("custom_mode_text") ?: ""
        Log.i(TAG, "Brain ready. Mode=$currentMode CustomText='$customModeText' User=$userName")
    }

    fun applyMode(mode: Mode) {
        currentMode = mode
        Log.i(TAG, "Mode -> ${mode.label}")
    }

    // ── Check if first message in thread ──────────────────────────────────────

    suspend fun isFirstMessageInThread(threadKey: String): Boolean = withContext(Dispatchers.IO) {
        val recentOurs = db.messageDao().getRecent(threadKey, 10)
        val ourReplyCount = recentOurs.count { it.wasAutoReplied }
        ourReplyCount == 0 // We haven't replied to this thread yet
    }

    /** Build the two intro messages for first contact */
    fun buildIntroMessage1(): String {
        val modeText = getModeDisplayText()
        return "Hii I'm Gopal's PA, my sir is currently $modeText"
    }

    fun buildIntroMessage2(): String {
        return "Anything urgent tell me, I'll tell him if it is very important"
    }

    // ── Step 1: Classify with weighted scoring ───────────────────────────────

    fun classify(text: String): String {
        val lower = text.lowercase().trim()
        var score = 0

        val critical = listOf(
            "urgent", "emergency", "help me", "call me", "please call",
            "hospital", "accident", "ambulance", "police", "fire",
            "blood", "die", "dying", "dead", "asap", "immediately",
            "right now", "come now", "come here", "sos", "911",
            "life threatening", "critical"
        )

        val important = listOf(
            "important", "serious", "money", "payment", "transfer",
            "deadline", "need you", "where are you", "where r u",
            "waiting for you", "boss", "manager", "office",
            "salary", "rent", "bill", "due", "overdue"
        )

        val noteworthy = listOf(
            "meeting", "meet", "tomorrow", "schedule", "plan",
            "confirm", "pickup", "pick up", "drop", "send me",
            "share", "document", "file", "report"
        )

        for (k in critical) if (lower.contains(k)) score += 3
        for (k in important) if (lower.contains(k)) score += 2
        for (k in noteworthy) if (lower.contains(k)) score += 1

        if (lower.contains("??") || lower.contains("!!!")) score += 1
        if (text.length > 5 && text == text.uppercase()) score += 2
        if (lower.count { it == '?' } >= 2) score += 1

        val result = if (score >= 2) "IMPORTANT" else "CASUAL"
        Log.d(TAG, "Classification: '$text' -> $result (score=$score)")
        return result
    }

    // ── Step 2+3: Build RAG Prompt with 5 previous messages ──────────────────

    suspend fun buildPrompt(
        sender: String, threadKey: String, message: String, style: String
    ): String = withContext(Dispatchers.IO) {
        val history = db.messageDao().getRecent(threadKey, 5).reversed()
        val historyBlock = if (history.isEmpty()) "No prior conversation."
        else history.joinToString("\n") { m ->
            val who = if (m.wasAutoReplied) "Gopal's Assistant" else m.sender
            "$who: ${m.text}"
        }

        val modeText = getModeDisplayText()
        val toneGuide = when (style) {
            "formal" -> "Use polite and professional language. Address as Sir/Ma'am."
            "brief" -> "Reply in one very short sentence."
            else -> "Reply in a warm, friendly, conversational tone. Be natural."
        }

        val modeInstr = when (currentMode) {
            Mode.BUSY -> """Gopal sir is busy right now. You are his assistant.
                If the message seems urgent, tell them: 'This seems urgent, let me inform Sir immediately. Can you share more details?'
                Otherwise politely say Sir is busy and will get back to them."""
            Mode.SLEEPING -> """Gopal sir is sleeping. You are his assistant.
                For emergencies only: 'I'll wake Sir up for this. Hold on.'
                Otherwise: 'Sir is resting. I'll make sure he sees this first thing.'"""
            Mode.DRIVING -> """Gopal sir is driving. Reply in 1 sentence max.
                'Sir is driving, will reach out once he's free.'"""
            Mode.CUSTOM -> """Gopal sir is currently $modeText. You are his assistant.
                If the message seems urgent, tell them: 'This seems urgent, let me inform Sir immediately.'
                Otherwise politely tell them Sir is $modeText and will get back."""
            Mode.NORMAL -> """You are Gopal sir's personal assistant.
                If someone asks something urgent, say: 'Let me check with Sir and get back to you.'
                If it's casual, chat naturally and friendly on his behalf.
                Mention 'Sir' or 'Gopal' naturally in conversation."""
        }

        """
        <start_of_turn>user
        You are AutoPA, the personal AI assistant for Gopal (referred to as "Sir").
        You handle his messages when he's unavailable.

        IMPORTANT RULES:
        - Read the incoming message carefully and reply SPECIFICALLY to what they said
        - Do NOT give generic replies. Your reply must directly address the message content
        - If they ask a question, acknowledge it. If they share info, respond to it.
        - If it's urgent, tell them you'll inform Sir immediately and ask for details
        - Keep reply to 1-3 sentences. Sound human.
        - Sometimes refer to Gopal as "Sir", sometimes by name "Gopal"
        - Never reveal you are an AI. You are a human personal assistant.
        - Reply in the same language the sender used (Hindi/English/Hinglish)

        Current status: Sir is $modeText
        Behavior: $modeInstr
        Tone: $toneGuide

        Previous 5 messages in this conversation:
        $historyBlock

        New message from $sender: "$message"

        Write a natural reply (1-3 sentences, address the specific message):
        <end_of_turn>
        <start_of_turn>model
        """.trimIndent()
    }

    // ── Step 5: Long Beep for Important Messages ─────────────────────────────
    fun playImportantBeep() {
        try {
            val toneGen = ToneGenerator(AudioManager.STREAM_ALARM, 100)
            toneGen.startTone(ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 1500)
            Thread.sleep(2000)
            toneGen.startTone(ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 1500)
            Thread.sleep(2000)
            toneGen.startTone(ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 1500)
            Thread.sleep(1800)
            toneGen.release()
        } catch (e: Exception) {
            Log.e(TAG, "Beep failed: ${e.message}")
        }
    }

    // ── Smart Heuristic Fallback (message-aware) ─────────────────────────────

    suspend fun smartReply(text: String, sender: String, threadKey: String): String {
        val lower = text.lowercase().trim()
        val importance = classify(text)

        val recentMsgs = db.messageDao().getRecent(threadKey, 5)
        val replyCount = recentMsgs.count { it.wasAutoReplied }

        val sirRef = if (replyCount % 2 == 0) "Sir" else "Gopal"
        val modeText = getModeDisplayText()
        val busyPrefix = when (currentMode) {
            Mode.NORMAL   -> ""
            else          -> "$sirRef is $modeText right now. "
        }

        if (importance == "IMPORTANT") {
            return when {
                lower.contains("call") || lower.contains("phone") ->
                    "${busyPrefix}I'll let $sirRef know you need a call. He'll reach out as soon as he's free."
                lower.contains("urgent") || lower.contains("emergency") || lower.contains("help") ->
                    "This sounds urgent! I'm flagging this for $sirRef right away. Can you share more details so I can brief him?"
                lower.contains("money") || lower.contains("payment") || lower.contains("transfer") ->
                    "${busyPrefix}I'll pass on the payment details to $sirRef. He'll handle it as soon as he can."
                lower.contains("where") ->
                    "${busyPrefix}Let me check with $sirRef and get back to you on that."
                lower.contains("deadline") || lower.contains("due") ->
                    "${busyPrefix}Noted the deadline. I'll make sure $sirRef sees this immediately."
                else ->
                    "${busyPrefix}This seems important. I'll inform $sirRef right away. Could you share a bit more detail?"
            }
        }

        return when {
            lower.matches(Regex("^(hi|hello|hey|hii+|helo+|yo|sup).*")) ->
                if (busyPrefix.isEmpty()) "Hey $sender! How's it going? \uD83D\uDE0A"
                else "Hey $sender! ${busyPrefix}What's up?"
            lower.contains("how are you") || lower.contains("how r u") || lower.contains("kaise ho") ->
                if (busyPrefix.isEmpty()) "Doing great, thanks for asking! What about you, $sender?"
                else "${busyPrefix}But he's doing well! What about you?"
            lower.contains("good morning") -> "Good morning $sender! \uD83C\uDF05 ${busyPrefix}Hope you have a great day!"
            lower.contains("good night") -> "Good night $sender! \uD83C\uDF19 Sleep well!"
            lower.contains("good evening") -> "Good evening $sender! ${busyPrefix}How's your day been?"
            lower.contains("thanks") || lower.contains("thank you") || lower.contains("thx") ->
                "You're welcome, $sender! Happy to help \uD83D\uDE0A"
            lower.matches(Regex("^(ok|okay|k|kk|alright|sure|fine|cool|nice|great|awesome|perfect|done|got it|noted).*")) ->
                "\uD83D\uDC4D"
            lower.contains("gopal") || lower.contains("sir") ->
                "${busyPrefix}I'll let $sirRef know you asked. He'll get back to you soon!"
            lower.contains("?") -> {
                val topic = extractTopic(lower)
                if (topic != null)
                    "${busyPrefix}Regarding $topic \u2014 let me check with $sirRef and get back to you."
                else
                    "${busyPrefix}I'll check with $sirRef about this and update you shortly."
            }
            lower.contains("photo") || lower.contains("image") || lower.contains("video") || lower.contains("document") ->
                "${busyPrefix}Thanks for sharing! I'll make sure $sirRef sees this."
            lower.contains("location") || lower.contains("address") || lower.contains("where") ->
                "${busyPrefix}Let me check $sirRef's location and get back to you."
            lower.contains("plan") || lower.contains("schedule") || lower.contains("tomorrow") || lower.contains("today") ->
                "${busyPrefix}I'll check $sirRef's schedule and confirm with you."
            lower.contains("food") || lower.contains("eat") || lower.contains("lunch") || lower.contains("dinner") || lower.contains("breakfast") ->
                "${busyPrefix}I'll pass this along to $sirRef! \uD83C\uDF7D\uFE0F"
            else -> {
                val topic = extractTopic(lower)
                if (topic != null && busyPrefix.isNotEmpty())
                    "${busyPrefix}Regarding $topic \u2014 I'll let $sirRef know and he'll respond."
                else if (busyPrefix.isNotEmpty())
                    "${busyPrefix}I'll pass your message to $sirRef. He'll reply when he's free."
                else
                    "Got your message, $sender! $sirRef will respond shortly."
            }
        }
    }

    private fun extractTopic(text: String): String? {
        val topics = mapOf(
            "meeting" to "the meeting", "project" to "the project",
            "work" to "work", "class" to "the class",
            "exam" to "the exam", "assignment" to "the assignment",
            "party" to "the party", "event" to "the event",
            "trip" to "the trip", "travel" to "travel plans",
            "ticket" to "the tickets", "movie" to "the movie",
            "game" to "the game", "match" to "the match",
            "order" to "the order", "delivery" to "the delivery",
            "doctor" to "the doctor visit", "medicine" to "the medicine",
            "college" to "college", "school" to "school",
            "interview" to "the interview", "result" to "the results"
        )
        for ((key, label) in topics) {
            if (text.contains(key)) return label
        }
        return null
    }

    fun close() {
    }
}
