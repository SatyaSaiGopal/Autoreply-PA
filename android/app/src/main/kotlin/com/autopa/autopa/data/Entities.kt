package com.autopa.autopa.data

import androidx.room.Entity
import androidx.room.PrimaryKey

@Entity(tableName = "messages")
data class MessageEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val threadKey: String,
    val packageName: String,
    val sender: String,
    val text: String,
    val timestamp: Long,
    val importance: String = "CASUAL",
    val autoReplySent: String? = null,
    val wasAutoReplied: Boolean = false
)

@Entity(tableName = "threads")
data class ThreadEntity(
    @PrimaryKey val threadKey: String,
    val packageName: String,
    val contactName: String,
    val lastMessage: String,
    val lastTimestamp: Long,
    val lastImportance: String = "CASUAL",
    val autoRepliedCount: Int = 0
)

@Entity(tableName = "contact_rules")
data class ContactRuleEntity(
    @PrimaryKey val threadKey: String,
    val isVip: Boolean = false,
    val isMuted: Boolean = false,
    val replyStyle: String = "friendly" // "friendly" | "formal" | "brief"
)

@Entity(tableName = "preferences")
data class UserPreferenceEntity(
    @PrimaryKey val key: String,
    val value: String
)

@Entity(tableName = "allowed_contacts")
data class AllowedContactEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val name: String,         // Sender name as it appears in notification
    val addedAt: Long = System.currentTimeMillis()
)
