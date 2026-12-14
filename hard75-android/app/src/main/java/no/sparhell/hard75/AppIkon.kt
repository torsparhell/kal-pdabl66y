package no.sparhell.hard75

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import androidx.annotation.ColorRes
import androidx.annotation.DrawableRes

/**
 * App-ikonet (Tor 15.12.2026): tre ikoner som activity-alias i manifestet, bare ett slått på om gangen.
 * Søt goth er standard. Valget lagres på telefonen.
 */
object AppIkon {
    enum class Ikon(val tekst: String, val alias: String, @DrawableRes val forgrunn: Int, @ColorRes val bakgrunn: Int) {
        GOTH("Søt goth", ".IkonGoth", R.drawable.ikon_goth_forgrunn, R.color.ikon_goth_bakgrunn),
        RING("Ring", ".IkonRing", R.drawable.ikon_ring_forgrunn, R.color.ikon_ring_bakgrunn),
        RUTENETT("Rutenett", ".IkonRutenett", R.drawable.ikon_rutenett_forgrunn, R.color.ikon_rutenett_bakgrunn),
    }

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE)

    fun komponent(ctx: Context, i: Ikon) = ComponentName(ctx.packageName, ctx.packageName + i.alias)

    fun valgt(ctx: Context): Ikon = Ikon.entries.firstOrNull { it.name == prefs(ctx).getString("app_ikon", null) } ?: Ikon.GOTH

    /** Slår på det valgte ikonet først, så av de andre, så det aldri er null ikoner på hjemskjermen. */
    fun velg(ctx: Context, ikon: Ikon) {
        val pm = ctx.packageManager
        pm.setComponentEnabledSetting(komponent(ctx, ikon), PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
        Ikon.entries.filter { it != ikon }.forEach {
            pm.setComponentEnabledSetting(komponent(ctx, it), PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
        }
        prefs(ctx).edit().putString("app_ikon", ikon.name).apply()
    }
}
