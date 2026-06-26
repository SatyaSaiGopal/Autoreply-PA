package com.autopa.autopa.data

import androidx.room.*
import kotlinx.coroutines.flow.Flow

@Dao
interface MessageDao {
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insert(message: MessageEntity)

    @Query("SELECT * FROM messages WHERE threadKey = :key ORDER BY timestamp DESC LIMIT :limit")
    suspend fun getRecent(key: String, limit: Int = 10): List<MessageEntity>

    @Query("SELECT COUNT(*) FROM messages WHERE wasAutoReplied = 1 AND timestamp >= :since")
    suspend fun countAutoRepliesSince(since: Long): Int

    @Query("SELECT COUNT(*) FROM messages WHERE importance = 'IMPORTANT' AND timestamp >= :since")
    suspend fun countImportantSince(since: Long): Int
}

@Dao
interface ThreadDao {
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(thread: ThreadEntity)

    @Query("SELECT * FROM threads ORDER BY lastTimestamp DESC")
    suspend fun getAll(): List<ThreadEntity>

    @Query("SELECT * FROM threads WHERE threadKey = :key LIMIT 1")
    suspend fun getByKey(key: String): ThreadEntity?

    @Query("UPDATE threads SET autoRepliedCount = autoRepliedCount + 1 WHERE threadKey = :key")
    suspend fun incrementReplyCount(key: String)
}

@Dao
interface ContactRuleDao {
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(rule: ContactRuleEntity)

    @Query("SELECT * FROM contact_rules WHERE threadKey = :key LIMIT 1")
    suspend fun getRule(key: String): ContactRuleEntity?
}

@Dao
interface PreferenceDao {
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun setEntity(pref: UserPreferenceEntity)

    @Query("SELECT value FROM preferences WHERE `key` = :key LIMIT 1")
    suspend fun get(key: String): String?

    suspend fun set(key: String, value: String) = setEntity(UserPreferenceEntity(key, value))
}

@Dao
interface AllowedContactDao {
    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insert(contact: AllowedContactEntity)

    @Delete
    suspend fun delete(contact: AllowedContactEntity)

    @Query("DELETE FROM allowed_contacts WHERE name = :name")
    suspend fun deleteByName(name: String)

    @Query("SELECT * FROM allowed_contacts ORDER BY name ASC")
    suspend fun getAll(): List<AllowedContactEntity>

    @Query("SELECT COUNT(*) FROM allowed_contacts")
    suspend fun count(): Int
}
