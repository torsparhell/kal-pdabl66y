package no.sparhell.mat

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager

/**
 * App-ikonet (Innstillinger › Tema og ikon). Hvert ikon er et activity-alias i manifestet med startintenten;
 * bare ett er på om gangen. Valget gjelder denne telefonen og synkes ikke.
 */
enum class Ikon(val tekst: String, val alias: String, val forgrunn: Int, val bakgrunn: Long) {
    BOLLE("Flaggermusbolle", "IkonBolle", R.drawable.ikon_bolle_forgrunn, 0xFF05070F),
    SKALLE("Sløyfeskalle", "IkonSkalle", R.drawable.ikon_skalle_forgrunn, 0xFF0C0810),
    EPLE("Vampyreple", "IkonEple", R.drawable.ikon_eple_forgrunn, 0xFF131A33),
}

object AppIkon {
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE)
    fun komponent(ctx: Context, i: Ikon) = ComponentName(ctx.packageName, "no.sparhell.mat.${i.alias}")

    /** Det valgte ikonet. Flaggermusbollen er standard (det er det som er på i manifestet). */
    fun valgt(ctx: Context): Ikon = Ikon.entries.firstOrNull { it.name == prefs(ctx).getString("ikon", null) } ?: Ikon.BOLLE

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
