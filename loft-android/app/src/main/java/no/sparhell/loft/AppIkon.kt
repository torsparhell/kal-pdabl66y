package no.sparhell.loft

import no.sparhell.felles.*
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager

/**
 * App-ikonet (Profil › App-ikon, Tor 15.12.2026). Hvert ikon er et activity-alias i manifestet med startintenten;
 * bare ett er på om gangen. Valget gjelder denne telefonen og synkes ikke.
 */
enum class Ikon(val tekst: String, val alias: String, val forgrunn: Int, val bakgrunn: Long) {
    GOTH("Søt goth", "IkonGoth", R.drawable.ikon_goth_forgrunn, 0xFF0C0810),
    LIME("Lime vektstang", "IkonLime", R.drawable.ikon_lime_forgrunn, 0xFF121417),
    PIL("Lime pil", "IkonPil", R.drawable.ikon_pil_forgrunn, 0xFFC6F432),
}

object AppIkon {
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE)
    fun komponent(ctx: Context, i: Ikon) = ComponentName(ctx.packageName, "no.sparhell.loft.${i.alias}")

    /** Det valgte ikonet. Søt goth er standard (det er det som er på i manifestet). */
    fun valgt(ctx: Context): Ikon = Ikon.entries.firstOrNull { it.name == prefs(ctx).getString("ikon", null) } ?: Ikon.GOTH

    fun velg(ctx: Context, ikon: Ikon) {
        val pm = ctx.packageManager
        // Slå på det nye først, så det aldri finnes et øyeblikk uten ikon på startskjermen.
        pm.setComponentEnabledSetting(komponent(ctx, ikon), PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
        Ikon.entries.filter { it != ikon }.forEach {
            pm.setComponentEnabledSetting(komponent(ctx, it), PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
        }
        prefs(ctx).edit().putString("ikon", ikon.name).apply()
    }
}
