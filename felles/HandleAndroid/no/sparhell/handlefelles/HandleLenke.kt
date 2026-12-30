package no.sparhell.handlefelles

import java.net.URL
import java.net.URLDecoder

// Varer som er (eller inneholder) en lenke (Tor 30.12.2026). Varen i databasen endres aldri, bare visningen.
// Samme regler som felles/Handle/HandleLenke.swift. Ren tekstbehandling; nett og visning ligger i HandleLenkeVisning.kt.

/** Det en varetekst består av: lenkene i den, og det som står utenom ([egenTekst] er tom når varen bare er en lenke). */
data class HandleLenke(val adresser: List<String>, val egenTekst: String) {
    companion object {
        private const val TEGN_RUNDT = ".,;:!?()[]<>«»\"'"

        fun les(tekst: String): HandleLenke? {
            val adresser = mutableListOf<String>()
            val resten = mutableListOf<String>()
            for (ord in tekst.split(Regex("\\s+")).filter { it.isNotEmpty() }) {
                var k = ord.trim { it in TEGN_RUNDT }.toString()
                // En parentes som hører til adressen («…/Mars_(planet)»), beholdes
                // balanse-ok: parentesene her står i tekststrenger
                if (k.contains("(") && !k.endsWith(")") && ord.contains("$k)")) k += ")"
                val liten = k.lowercase()
                val adresse = when {
                    liten.startsWith("http://") -> "http://" + k.drop(7)
                    liten.startsWith("https://") -> "https://" + k.drop(8)
                    liten.startsWith("www.") -> "https://$k"
                    else -> null
                }
                if (adresse != null && vert(adresse).contains(".")) adresser.add(adresse) else resten.add(ord)
            }
            if (adresser.isEmpty()) return null
            return HandleLenke(adresser, resten.joinToString(" ").trim { it in " :-–|" }.toString())
        }

        fun vert(adresse: String): String = runCatching { URL(adresse).host }.getOrDefault("")

        fun domene(adresse: String): String = vert(adresse).lowercase().removePrefix("www.")

        /** Ord i adressen som ikke sier noe om hva det er */
        private val TOMME_ORD = setOf(
            "p", "product", "products", "produkt", "produkter", "item", "items", "vare", "varer", "shop", "butikk", "no", "nb",
            "nn", "en", "dp", "gp", "watch", "index", "search", "sok", "søk", "category", "kategori", "c", "s", "share", "view",
        )

        /** Navnet utledet av adressen: den siste delen av stien som ser ut som ord. null = ingen slik del. */
        fun fraSti(adresse: String): String? {
            val sti = runCatching { URL(adresse).path }.getOrNull() ?: return null
            var reserve: String? = null
            for (del in sti.split("/").filter { it.isNotEmpty() }.reversed()) {
                var s = runCatching { URLDecoder.decode(del, "UTF-8") }.getOrDefault(del)
                listOf(".html", ".htm", ".aspx", ".php").forEach { if (s.lowercase().endsWith(it)) s = s.dropLast(it.length) }
                val ord = s.split('-', '_', '+', ' ').filter { it.isNotEmpty() && !erVarenummer(it) }
                val samlet = ord.joinToString(" ")
                val bokstaver = samlet.count { it.isLetter() }
                if (bokstaver < 3 || bokstaver < samlet.count { it.isDigit() } || samlet.lowercase() in TOMME_ORD) continue
                val navn = samlet.replaceFirstChar { it.uppercase() }
                if (ord.size > 1) return navn
                if (reserve == null && samlet.all { it.isLetter() }) reserve = navn
            }
            return reserve
        }

        private fun erVarenummer(ord: String): Boolean {
            val tall = ord.count { it.isDigit() }
            if (tall >= 5 && tall == ord.length) return true
            return ord.length >= 8 && tall >= 3 && ord.any { it.isLetter() }
        }

        private val KODER = listOf(
            "&quot;" to "\"", "&apos;" to "'", "&lt;" to "<", "&gt;" to ">", "&nbsp;" to " ", "&ndash;" to "–", "&mdash;" to "—",
            "&aring;" to "å", "&oslash;" to "ø", "&aelig;" to "æ", "&Aring;" to "Å", "&Oslash;" to "Ø", "&AElig;" to "Æ", "&eacute;" to "é",
        )

        /** Sidetittelen uten butikkens navn. null = ubrukelig (sperreside, bare butikknavnet eller for lang til å vises). */
        fun ryddTittel(raa: String, adresse: String): String? {
            var t = KODER.fold(raa) { s, (kode, tegn) -> s.replace(kode, tegn) }
            // Tallkoder: &#39; og &#xF8;
            t = Regex("&#([xX]?)([0-9a-fA-F]+);").replace(t) { m ->
                val tall = m.groupValues[2].toIntOrNull(if (m.groupValues[1].isEmpty()) 10 else 16)
                if (tall != null && Character.isValidCodePoint(tall)) String(Character.toChars(tall)) else " "
            }
            t = t.replace("&amp;", "&").split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")
            val liten = t.lowercase()
            if (listOf("just a moment", "access denied", "attention required", "captcha", "are you a robot", "forbidden",
                    "page not found", "siden finnes ikke").any { it in liten }) return null
            fun bare(s: String) = s.lowercase().filter { it.isLetterOrDigit() }
            val deler = domene(adresse).split(".")
            val butikk = bare(if (deler.size > 1) deler[deler.size - 2] else deler.firstOrNull() ?: "")
            val biter = t.split(Regex(" [|–—·-] ")).filter {
                val b = bare(it)
                b.isNotEmpty() && !(butikk.length > 2 && (b.startsWith(butikk) || b == butikk + bare(deler.last())))
            }
            val forste = biter.firstOrNull() ?: return null
            val alt = biter.joinToString(" – ")
            // Aldri avkuttet (Tor 11.12.2026): er den for lang, brukes første del, ellers navnet fra adressen
            val navn = if (alt.length <= 80) alt else forste
            return navn.takeIf { it.length <= 80 }
        }

        /** og:title, ellers <title> */
        fun tittelI(side: String): String? {
            val valg = setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
            fun forste(monster: String) = Regex(monster, valg).find(side)?.groupValues?.last()
            return forste("<meta[^>]*property=[\"']og:title[\"'][^>]*content=([\"'])(.*?)\\1")
                ?: forste("<meta[^>]*content=([\"'])([^<>]*?)\\1[^>]*property=[\"']og:title[\"']")
                ?: forste("<title[^>]*>(.*?)</title>")
        }
    }
}
