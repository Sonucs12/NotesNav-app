// Small in-memory implementation for JVM regression tests of the real session store.
// Never copied into the Android application (configure_android.py copies tool/android only).
package android.content

open class Context {
    companion object { const val MODE_PRIVATE = 0 }
    private val stores = mutableMapOf<String, SharedPreferences>()
    fun getSharedPreferences(name: String, mode: Int): SharedPreferences =
        stores.getOrPut(name) { SharedPreferences() }
}

class SharedPreferences {
    private val values = mutableMapOf<String, Any>()
    fun getInt(key: String, fallback: Int) = values[key] as? Int ?: fallback
    fun getLong(key: String, fallback: Long) = values[key] as? Long ?: fallback
    fun getBoolean(key: String, fallback: Boolean) = values[key] as? Boolean ?: fallback
    fun getString(key: String, fallback: String?) = values[key] as? String ?: fallback
    @Suppress("UNCHECKED_CAST")
    fun getStringSet(key: String, fallback: Set<String>): Set<String> =
        values[key] as? Set<String> ?: fallback

    fun edit() = Editor()
    inner class Editor {
        private val pending = mutableMapOf<String, Any?>()
        fun putInt(key: String, value: Int) = apply { pending[key] = value }
        fun putLong(key: String, value: Long) = apply { pending[key] = value }
        fun putBoolean(key: String, value: Boolean) = apply { pending[key] = value }
        fun putString(key: String, value: String) = apply { pending[key] = value }
        fun putStringSet(key: String, value: Set<String>) = apply { pending[key] = value.toSet() }
        fun remove(key: String) = apply { pending[key] = null }
        fun apply() {
            pending.forEach { (key, value) ->
                if (value == null) values.remove(key) else values[key] = value
            }
        }
    }
}
