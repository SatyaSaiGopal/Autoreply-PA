package com.autopa.autopa.data

import android.content.Context
import androidx.room.*

@Database(
    entities = [
        MessageEntity::class,
        ThreadEntity::class,
        ContactRuleEntity::class,
        UserPreferenceEntity::class,
        AllowedContactEntity::class
    ],
    version = 2,                    // Bumped: added allowed_contacts table
    exportSchema = false
)
abstract class AppDatabase : RoomDatabase() {
    abstract fun messageDao(): MessageDao
    abstract fun threadDao(): ThreadDao
    abstract fun contactRuleDao(): ContactRuleDao
    abstract fun preferenceDao(): PreferenceDao
    abstract fun allowedContactDao(): AllowedContactDao

    companion object {
        @Volatile private var INSTANCE: AppDatabase? = null

        fun getInstance(context: Context): AppDatabase {
            return INSTANCE ?: synchronized(this) {
                INSTANCE ?: Room.databaseBuilder(
                    context.applicationContext,
                    AppDatabase::class.java,
                    "autopa_db"
                ).fallbackToDestructiveMigration().build().also { INSTANCE = it }
            }
        }
    }
}
