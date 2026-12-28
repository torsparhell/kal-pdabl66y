package no.sparhell.hjem.rn

import android.app.Activity
import android.app.Application
import android.os.Bundle
import android.view.View
import com.facebook.react.PackageList
import com.facebook.react.ReactHost
import com.facebook.react.ReactNativeApplicationEntryPoint.loadReactNative
import com.facebook.react.bridge.JSBundleLoader
import com.facebook.react.bridge.JSBundleLoaderDelegate
import com.facebook.react.common.annotations.UnstableReactNativeAPI
import com.facebook.react.defaults.DefaultComponentsRegistry
import com.facebook.react.defaults.DefaultReactHostDelegate
import com.facebook.react.defaults.DefaultTurboModuleManagerDelegate
import com.facebook.react.fabric.ComponentFactory
import com.facebook.react.interfaces.fabric.ReactSurface
import com.facebook.react.modules.core.DefaultHardwareBackBtnHandler
import com.facebook.react.runtime.ReactHostImpl
import expo.modules.ApplicationLifecycleDispatcher
import expo.modules.brownfield.BrownfieldMessaging
import org.json.JSONObject

/**
 * React Native i Hjemme for Android (Tor 28.12.2026). Erstatter vertsklassen i malen fra expo-brownfield, som bare kan laste
 * koden som fulgte med appen. Samme ansvar som ReactNativeHostManager på iPhone: laster, bytter og river siden. Hva som skal
 * kjøres, og kontrollen av koden, bestemmes i appen (RNKode.kt).
 */
object HjemRN {
    /** Det som ikke kan endres over nett. Kode som hentes, må være laget for den samme. */
    const val MOTOR = "@MOTOR@"
    /** Koden som følger med. Bilder og skrifter leses alltid herfra, også når koden er hentet over nett. */
    private const val INNEBYGD = "assets://index.android.bundle"

    /** Kode hentet over nett (hele stien). null: den som fulgte med appen. Leses på nytt hver gang siden startes. */
    @Volatile var kode: String? = null
    /** Koden kastet en feil, eller lot seg ikke laste. Kommer på en annen tråd enn hovedtråden. */
    @Volatile var feil: ((Throwable) -> Unit)? = null

    private var vert: ReactHost? = null

    private var lastet = false

    /** Hver kode får sin egen vert. Den forrige er revet helt ned først, så de to aldri kan røre hverandre. */
    @OptIn(UnstableReactNativeAPI::class)
    fun start(app: Application) {
        if (vert != null) return
        if (!lastet) {
            lastet = true
            loadReactNative(app)
            ApplicationLifecycleDispatcher.onApplicationCreate(app)
        }
        var denne: ReactHost? = null
        val laster = object : JSBundleLoader() {
            override fun loadScript(delegate: JSBundleLoaderDelegate): String {
                val fil = kode
                if (fil == null) delegate.loadScriptFromAssets(app.assets, INNEBYGD, true)
                else delegate.loadScriptFromFile(fil, INNEBYGD, true)
                return INNEBYGD
            }
        }
        val deler = ComponentFactory()
        DefaultComponentsRegistry.register(deler)
        vert = ReactHostImpl(
            app,
            DefaultReactHostDelegate(
                jsMainModulePath = "index",
                jsBundleLoader = laster,
                reactPackages = PackageList(app).packages,
                // En sen feil fra kode som alt er byttet ut, gjelder ikke den nye
                exceptionHandler = { e -> if (denne == null || denne === vert) feil?.invoke(e) },
                turboModuleManagerDelegateBuilder = DefaultTurboModuleManagerDelegate.Builder(),
            ),
            deler,
            false,
            false,
        ).also { denne = it }
    }

    /** River koden som kjører. Neste side starter med det `kode` peker på da. */
    fun riv(grunn: String, ferdig: () -> Unit) {
        val v = vert ?: return ferdig()
        vert = null
        v.destroy(grunn, null) { v.invalidate(); ferdig() }
    }

    /** En side som tegnes av React Native. `lukk` må kalles når den går bort, ellers fortsetter den. */
    class Side internal constructor(private val flate: ReactSurface) {
        val view: View = flate.view!!
        private var lukket = false
        fun lukk() {
            if (lukket) return
            lukket = true
            flate.stop()
            flate.detach()
        }
    }

    fun side(activity: Activity, verdier: Map<String, String>): Side {
        val b = Bundle()
        verdier.forEach { (k, v) -> b.putString(k, v) }
        val flate = vert!!.createSurface(activity, "main", b)
        flate.start()
        return Side(flate)
    }

    fun framme(activity: Activity, tilbake: () -> Unit) { vert?.onHostResume(activity, DefaultHardwareBackBtnHandler { tilbake() }) }
    fun borte(activity: Activity) { vert?.onHostPause(activity) }
    fun slutt(activity: Activity) { vert?.onHostDestroy(activity) }
    /** Tilbakeknappen: React Native svarer med `tilbake` over når den ikke har noe å gå tilbake til. false: ingen side kjører. */
    fun tilbake(): Boolean = vert?.onBackPressed() ?: false
    fun svar(activity: Activity, kode: Int, resultat: Int, data: android.content.Intent?) { vert?.onActivityResult(activity, kode, resultat, data) }
    fun innstillingerEndret(activity: Activity) { vert?.onConfigurationChanged(activity) }

    // Meldingene går som JSON-tekst i feltet «json», som på iPhone
    fun send(o: JSONObject) { BrownfieldMessaging.sendMessage(mapOf("json" to o.toString())) }
    /** `ta` kalles på tråden til React Native */
    fun lytt(ta: (String) -> Unit) { BrownfieldMessaging.addListener { m -> (m["json"] as? String)?.let(ta) } }
}
