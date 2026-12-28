package no.sparhell.e1

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import no.sparhell.felles.Konto
import java.time.Duration
import java.time.ZonedDateTime
import java.util.concurrent.TimeUnit

private fun apneApp(ctx: Context) = PendingIntent.getActivity(ctx, 20, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE)

/** Det som bør gjøres nå, for den som bruker denne telefonen. */
fun borGjoresNaa(d: Data): List<Oppgave> = Klokke.idag().let { i -> sortert(d, d.aktive.filter { d.gjelder(it, Valg.hvem(d)) }, i).filter { it.second.bor }.map { it.first } }

/** Ett rolig varsel om dagen, av som standard. Er ingenting forfalt, kommer det ikke noe. */
class Paminnelse(ctx: Context, p: WorkerParameters) : CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext; Valg.last(ctx)
        val kl = Valg.varselKl.value ?: return Result.success()
        if (Konto.id(ctx) != null) { Lager.hent(ctx); vis(ctx, borGjoresNaa(Lager.last(ctx))) }
        planlegg(ctx, kl)
        return Result.success()
    }

    companion object {
        fun ventMs(naa: ZonedDateTime, time: Int): Long {
            var neste = naa.toLocalDate().atTime(time, 0).atZone(naa.zone)
            if (!neste.isAfter(naa)) neste = naa.toLocalDate().plusDays(1).atTime(time, 0).atZone(naa.zone)
            return Duration.between(naa, neste).toMillis() + 1000
        }
        fun planlegg(ctx: Context, time: Int) { WorkManager.getInstance(ctx).enqueueUniqueWork("paminnelse", ExistingWorkPolicy.REPLACE,
            OneTimeWorkRequestBuilder<Paminnelse>().setInitialDelay(ventMs(ZonedDateTime.now(), time), TimeUnit.MILLISECONDS).build()) }
        fun stopp(ctx: Context) { WorkManager.getInstance(ctx).cancelUniqueWork("paminnelse") }

        private fun vis(ctx: Context, l: List<Oppgave>) {
            if (l.isEmpty() || Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(ctx, android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
            ctx.getSystemService(NotificationManager::class.java).createNotificationChannel(NotificationChannel("paminnelse", "Daglig påminnelse", NotificationManager.IMPORTANCE_LOW))
            NotificationManagerCompat.from(ctx).notify(4500, NotificationCompat.Builder(ctx, "paminnelse").setSmallIcon(R.drawable.ic_varsel).setContentTitle("Gjøry")
                .setContentText(if (l.size == 1) "Én ting passer å gjøre i dag: ${l[0].navn}" else "Vil du ta én ting? ${l[0].navn} passer nå.").setContentIntent(apneApp(ctx)).setAutoCancel(true).build())
        }
    }
}

/** Widgeten på hjemskjermen: de fire tingene som trengs mest. */
class Widget : AppWidgetProvider() {
    override fun onUpdate(ctx: Context, m: AppWidgetManager, ider: IntArray) { settOppAppInfo(ctx.applicationContext); Valg.last(ctx); tegn(ctx, m, ider) }

    companion object {
        private val linjer = listOf(R.id.linje1, R.id.linje2, R.id.linje3, R.id.linje4)
        private fun navn(ctx: Context) = ComponentName(ctx, Widget::class.java)

        fun oppdater(ctx: Context) { runCatching { val m = AppWidgetManager.getInstance(ctx) ?: return; val ider = m.getAppWidgetIds(navn(ctx)); if (ider.isNotEmpty()) tegn(ctx, m, ider) } }
        fun beOm(ctx: Context) {
            val m = AppWidgetManager.getInstance(ctx)
            if (m != null && m.isRequestPinAppWidgetSupported) m.requestPinAppWidget(navn(ctx), null, null) else no.sparhell.felles.visAngre("Hold inne på hjemskjermen og velg Gjøry under widgeter", null)
        }
        private fun tegn(ctx: Context, m: AppWidgetManager, ider: IntArray) {
            val d = if (Konto.id(ctx) == null) null else Lager.last(ctx)
            val l = d?.let { borGjoresNaa(it) } ?: emptyList()
            val v = RemoteViews(ctx.packageName, R.layout.widget)
            v.setTextViewText(R.id.tittel, if (d == null) "Åpne Gjøry og logg inn" else if (l.isEmpty()) "Alt er i orden" else if (l.size == 1) "1 ting bør gjøres" else "${l.size} ting bør gjøres")
            linjer.forEachIndexed { i, id -> v.setTextViewText(id, l.getOrNull(i)?.let { o -> "${o.navn}, ${d?.romFor(o)?.navn ?: ""}" } ?: "") }
            v.setOnClickPendingIntent(R.id.rot, apneApp(ctx))
            m.updateAppWidget(ider, v)
        }
    }
}
