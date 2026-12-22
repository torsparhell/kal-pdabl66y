import re
b='hjem-android/app/src/main/java/no/sparhell/hjem/'
p=b+'Api.kt';s=open(p).read()
s=s.replace('val innlogget: Boolean get() = hemmelig.getString("refresh", null) != null','val innlogget: Boolean get() = true');open(p,'w').write(s)
p=b+'HjemModell.kt';s=open(p).read()
s=s.replace('        if (!innlogget) return\n        sendVentende()','        delay(1200); if (innlogget) return\n        sendVentende()')
s=s.replace('        viewModelScope.launch','        viewModelScope.launch').replace('    suspend fun sendVentende() {','    suspend fun sendVentende() { if (innlogget) return')
open(p,'w').write(s)
p=b+'MainActivity.kt';s=open(p).read()
s=s.replace('                    Api.init(applicationContext)\n','''                    val t0 = android.os.SystemClock.uptimeMillis()
                    Api.init(applicationContext)
                    if (!Api.prefs.contains("cache-liste")) {
                        fun rad(i: Int, l: String) = org.json.JSONObject().put("id", "r$i").put("liste", l).put("tekst", "Oppdiktet ting nummer $i").put("done", false).put("created_at", "2026-12-01T10:0$i:00Z")
                        Api.prefs.edit().putString("liste", "huske").putString("cache-liste", org.json.JSONArray((1..6).map { rad(it, "huske") }).toString())
                            .putString("cache-beskjed", org.json.JSONArray((1..3).map { org.json.JSONObject().put("id", "b$it").put("fra", "Tor").put("til", "Alle").put("tekst", "Oppdiktet beskjed $it").put("created_at", "2026-12-01T10:00:00Z") }).toString()).commit()
                    }
                    android.util.Log.i("PROVE", "init ms " + (android.os.SystemClock.uptimeMillis() - t0))
''')
open(p,'w').write(s)
