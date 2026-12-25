package no.sparhell.felles

import org.json.JSONArray
import org.json.JSONObject

/**
 * To telefoner kan ha hver sin versjon av appen. Den eldste leser bare det den kjenner, og fjernet før resten fra kontoen neste gang den lagret
 * (23.12.2026). Her beholdes det: alt som lå i kontoen, men som denne versjonen ikke fikk med seg da den leste, følger med tilbake uendret.
 */
object Ukjent {
    /** [server] = det som ligger i kontoen, [lest] = det samme slik denne versjonen forsto det, [ny] = det som skal lagres. Endrer og gir tilbake [ny]. */
    fun behold(server: JSONObject, lest: JSONObject, ny: JSONObject): JSONObject {
        for (k in server.keys().asSequence().toList()) {
            val s = server.get(k)
            if (!lest.has(k)) { if (!ny.has(k)) ny.put(k, s); continue } // ukjent felt
            if (!ny.has(k)) continue                                     // hun har slettet det
            val l = lest.get(k); val n = ny.get(k)
            when {
                like(l, n) -> ny.put(k, s)                               // ikke endret her: kontoens utgave, med alt som er i den
                s is JSONObject && l is JSONObject && n is JSONObject -> behold(s, l, n)
                s is JSONArray && l is JSONArray && n is JSONArray -> beholdListe(s, l, n)
            }
        }
        return ny
    }

    /** Lister med id i hver rad. Andre lister (tall, sett i en økt) er enten uendret, og da beholdt over, eller endret av henne. */
    private fun beholdListe(server: JSONArray, lest: JSONArray, ny: JSONArray) {
        fun medId(a: JSONArray) = (0 until a.length()).mapNotNull { a.optJSONObject(it) }.filter { it.optString("id").isNotBlank() }.associateBy { it.getString("id") }
        val s = medId(server); if (s.isEmpty()) return
        val l = medId(lest); val n = medId(ny)
        for ((id, rad) in s) {
            val forsto = l[id]; val na = n[id]
            if (forsto == null) { if (na == null) ny.put(rad) } // en rad denne versjonen ikke kunne lese
            else if (na != null) behold(rad, forsto, na)
        }
    }

    private fun like(a: Any?, b: Any?): Boolean = when {
        a is JSONObject && b is JSONObject -> a.length() == b.length() && a.keys().asSequence().all { b.has(it) && like(a.get(it), b.get(it)) }
        a is JSONArray && b is JSONArray -> a.length() == b.length() && (0 until a.length()).all { like(a.get(it), b.get(it)) }
        a is Number && b is Number -> a.toDouble() == b.toDouble()
        else -> a == b
    }
}
