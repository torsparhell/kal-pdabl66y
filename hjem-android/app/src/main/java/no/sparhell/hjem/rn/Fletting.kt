package no.sparhell.hjem.rn

import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener

// Radene i minnet er vanlige kart og lister, så de kan sammenlignes på innhold. Tall er alltid Double, og null i JSON er
// JSONObject.NULL, så et felt som er tatt bort og et felt som er satt til null, kan skilles.

typealias Kart = Map<String, Any?>

object Json {
    fun les(s: String): Any? = runCatching { inn(JSONTokener(s).nextValue()) }.getOrNull()
    fun inn(v: Any?): Any? = when (v) {
        null -> JSONObject.NULL
        is JSONObject -> LinkedHashMap<String, Any?>().also { m -> v.keys().forEach { m[it] = inn(v.get(it)) } }
        is JSONArray -> (0 until v.length()).map { inn(v.get(it)) }
        is Number -> v.toDouble()
        else -> v
    }
    fun ut(v: Any?): Any = when (v) {
        null -> JSONObject.NULL
        is Map<*, *> -> JSONObject().also { o -> v.forEach { (k, x) -> o.put(k as String, ut(x)) } }
        is Iterable<*> -> JSONArray().also { a -> v.forEach { a.put(ut(it)) } }
        // 2.0 skrives som 2, som JSON fra iPhone
        is Double -> if (v.isNaN() || v.isInfinite()) JSONObject.NULL else if (v == Math.rint(v) && Math.abs(v) < 9e15) v.toLong() else v
        else -> v
    }
    fun tekst(v: Any?): String = ut(v).toString()
    @Suppress("UNCHECKED_CAST") fun kart(v: Any?): Kart? = v as? Map<String, Any?>
    @Suppress("UNCHECKED_CAST") fun kartliste(v: Any?): List<Kart>? = (v as? List<*>)?.takeIf { l -> l.all { it is Map<*, *> } } as List<Kart>?
    fun likt(a: Any?, b: Any?) = a == b
}

/** To skjermer kan ha endret det samme samtidig. De samme reglene og prøvene som hjem-ios/Hjem/Fletting.swift. */
object Fletting {
    /**
     * Slår sammen to utgaver av det samme innholdet. `b` er det begge startet med, `m` er endret her, `t` på den andre skjermen.
     * Er det samme feltet endret begge steder, vinner det som er endret her. Slettet ett sted og endret det andre: blir stående.
     */
    fun flett(b: Kart?, m: Kart, t: Kart): Kart {
        val ut = LinkedHashMap(t)
        for (k in m.keys + b?.keys.orEmpty() + t.keys) {
            val v = flettVerdi(b?.get(k), m[k], t[k], utenGrunn = b == null)
            if (v == null) ut.remove(k) else ut[k] = v
        }
        return ut
    }

    private fun ulikt(x: Any?, y: Any?): Boolean = (if (x == JSONObject.NULL) null else x) != (if (y == JSONObject.NULL) null else y)
    private fun id(p: Kart): String = p["id"] as? String ?: ""

    /** Lister der alt har «id», slås sammen punkt for punkt. Objekter felt for felt. Alt annet: det som er endret her, vinner. */
    private fun flettVerdi(b: Any?, m: Any?, t: Any?, utenGrunn: Boolean): Any? {
        val mo = Json.kart(m); val to = Json.kart(t)
        if (mo != null && to != null) return flett(Json.kart(b), mo, to)
        fun punkter(v: Any?): List<Kart>? = if (v == null) emptyList() else Json.kartliste(v)?.takeIf { l -> l.all { it["id"] is String } }
        if (m is List<*> || t is List<*>) {
            val mine = punkter(m); val deres = punkter(t)
            if (mine != null && deres != null && !(mine.isEmpty() && deres.isEmpty())) return flettListe(punkter(b).orEmpty(), mine, deres)
        }
        if (utenGrunn) return m ?: t
        return if (ulikt(m, b)) m else t
    }

    private fun flettListe(grunn: List<Kart>, mine: List<Kart>, deres: List<Kart>): List<Kart> {
        fun etter(l: List<Kart>) = LinkedHashMap<String, Kart>().also { k -> l.forEach { p -> k.putIfAbsent(id(p), p) } }
        val foer = etter(grunn); val her = etter(mine); val der = deres.map(::id).toSet()
        val rader = mutableListOf<Kart>()
        for (p in deres) {
            val mitt = her[id(p)]
            if (mitt != null) rader += flett(foer[id(p)], mitt, p)
            else if (foer[id(p)] == null || ulikt(p, foer[id(p)])) rader += p   // nytt der, eller slettet her og endret der
        }
        // Det som bare finnes her: nytt, eller slettet der og endret her. Settes etter det punktet det sto etter.
        mine.forEachIndexed { i, p ->
            if (id(p) in der || !(foer[id(p)] == null || ulikt(p, foer[id(p)]))) return@forEachIndexed
            val foran = mine.subList(0, i).asReversed().firstNotNullOfOrNull { q -> rader.indexOfFirst { id(it) == id(q) }.takeIf { it >= 0 } }
            rader.add(foran?.plus(1) ?: if (i == 0) 0 else rader.size, p)
        }
        return rader
    }

    /**
     * Flisene på en vegg, endret på to skjermer samtidig: hver flis for seg, etter id. Plassen følger flisa som ett. Havner to
     * oppå hverandre, flytter den som kom derfra til et ledig sted, eller blir mindre. Ingen flis går tapt.
     */
    fun flettVegg(b: List<Kart>?, m: List<Kart>, t: List<Kart>, kol: Int = 3, rad: Int = 4): List<Kart> {
        fun medId(l: List<Kart>) = l.map { f -> if (f["id"] is String) f else f + ("id" to (f["type"] as? String ?: "")) }
        fun kart(l: List<Kart>) = LinkedHashMap<String, Kart>().also { k -> l.forEach { p -> k.putIfAbsent(id(p), p) } }
        val felt = listOf("x", "y", "b", "h")
        fun plass(f: Kart?): List<Int>? = f?.let { x -> felt.map { (x[it] as? Number)?.toInt() ?: 0 } }
        val b1 = medId(b.orEmpty()); val m1 = medId(m); val t1 = medId(t)
        val foer = kart(b1); val her = kart(m1); val der = kart(t1)
        val derfra = mutableSetOf<String>()
        val ut = flettListe(b1, m1, t1).map { f0 ->
            val i = id(f0); val f = LinkedHashMap(f0)
            val flyttetHer = her[i] != null && plass(her[i]) != plass(foer[i])
            val kilde = if (flyttetHer) her[i] else der[i] ?: her[i]
            if (!flyttetHer && der[i] != null && plass(der[i]) != plass(foer[i])) derfra += i
            for (n in felt) { val v = kilde?.get(n); if (v == null) f.remove(n) else f[n] = v }
            f
        }.toMutableList()
        fun over(a: List<Int>, c: List<Int>) = a[0] < c[0] + c[2] && c[0] < a[0] + a[2] && a[1] < c[1] + c[3] && c[1] < a[1] + a[3]
        fun krasj(i: Int) = ut.indices.any { it != i && over(plass(ut[it])!!, plass(ut[i])!!) }
        // De som kom derfra, viker først
        for (i in ut.indices.sortedBy { if (id(ut[it]) in derfra) 0 else 1 }) {
            if (!krasj(i)) continue
            val p = plass(ut[i])!!; val andre = ut.indices.filter { it != i }.map { plass(ut[it])!! }
            val ledig = listOf(p[2] to p[3], p[2] to 1, 1 to p[3], 1 to 1).filter { it.first in 1..p[2] && it.second in 1..p[3] }.firstNotNullOfOrNull { (bb, hh) ->
                (0 until maxOf(1, rad - hh + 1)).firstNotNullOfOrNull { y -> (0 until maxOf(1, kol - bb + 1)).firstOrNull { x -> andre.none { over(it, listOf(x, y, bb, hh)) } }?.let { x -> listOf(x, y, bb, hh) } }
            } ?: continue
            felt.zip(ledig).forEach { (n, v) -> ut[i][n] = v.toDouble() }
        }
        return ut
    }
}
