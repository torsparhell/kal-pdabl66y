package no.sparhell.hard75

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import androidx.annotation.ColorRes
import androidx.annotation.DrawableRes
import no.sparhell.felles.Oppdatering

/**
 * App-ikonet (Tor 15.12.2026): fire ikoner som activity-alias i manifestet, bare ett slått på om gangen.
 * Flaggermus er standard (B1). Valget lagres på telefonen.
 */
object AppIkon {
    enum class Ikon(val tekst: String, val alias: String, @DrawableRes val forgrunn: Int, @ColorRes val bakgrunn: Int) {
        FLAGGERMUS("Flaggermus", ".IkonFlaggermus", R.drawable.ikon_flaggermus_forgrunn, R.color.ikon_flaggermus_bakgrunn),
        SKALLE_PA("Skalle på 75", ".IkonSkallePa", R.drawable.ikon_skalle_pa_forgrunn, R.color.ikon_skalle_pa_bakgrunn),
        SKALLE_MED("Skalle med 75", ".IkonSkalleMed", R.drawable.ikon_skalle_med_forgrunn, R.color.ikon_skalle_med_bakgrunn),
        RING("Ring", ".IkonRing", R.drawable.ikon_ring_forgrunn, R.color.ikon_ring_bakgrunn),
    }

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE)

    fun komponent(ctx: Context, i: Ikon) = ComponentName(ctx.packageName, ctx.packageName + i.alias)

    fun valgt(ctx: Context): Ikon = Ikon.entries.firstOrNull { it.name == prefs(ctx).getString("app_ikon", null) } ?: Ikon.FLAGGERMUS

    /** Slår på det valgte ikonet først, så av de andre, så det aldri er null ikoner på hjemskjermen. */
    fun velg(ctx: Context, ikon: Ikon) {
        val pm = ctx.packageManager
        pm.setComponentEnabledSetting(komponent(ctx, ikon), PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
        Ikon.entries.filter { it != ikon }.forEach {
            pm.setComponentEnabledSetting(komponent(ctx, it), PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
        }
        prefs(ctx).edit().putString("app_ikon", ikon.name).apply()
    }

    /**
     * Etter en oppdatering: sørg for at bare det valgte ikonet er slått på (ikoner kan ha blitt fjernet eller byttet ut,
     * og et tidligere valg ligger igjen i telefonen). Gjøres én gang per versjon.
     */
    fun sikre(ctx: Context) {
        val v = Oppdatering.versjon(ctx)
        val p = prefs(ctx)
        if (p.getString("app_ikon_sikret", null) == v) return
        runCatching { velg(ctx, valgt(ctx)) }
        p.edit().putString("app_ikon_sikret", v).apply()
    }
}
