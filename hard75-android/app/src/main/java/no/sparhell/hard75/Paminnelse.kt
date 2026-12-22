package no.sparhell.hard75

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import java.time.Duration
import java.time.LocalDate
import java.time.LocalDateTime
import java.util.concurrent.TimeUnit
import no.sparhell.felles.Konto

/**
 * Daglig påminnelse (lokalt varsel) om å fylle inn hva hun har gjennomført. Standard kl. 20:00, av/på og klokkeslett i Profil.
 * Lagres på telefonen (varselet er per telefon). Planlegges på nytt når innstillingen endres og hver gang varselet har gått.
 */
object Paminnelse {
    const val STANDARD_MINUTT = 20 * 60
    const val VARSEL_ID = 4244
    private const val JOBB = "paminnelse"
    private const val KANAL = "paminnelse"

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("paminnelse", Context.MODE_PRIVATE)
    fun pa(ctx: Context) = prefs(ctx).getBoolean("pa", true)
    fun minutt(ctx: Context) = prefs(ctx).getInt("minutt", STANDARD_MINUTT)
    fun tekst(minutt: Int) = "%02d:%02d".format(minutt / 60, minutt % 60)

    /** Neste gang varselet skal gå: i dag på klokkeslettet hvis det ikke er passert, ellers i morgen. */
    fun neste(naa: LocalDateTime, minutt: Int): LocalDateTime {
        val idag = naa.toLocalDate().atTime(minutt / 60, minutt % 60)
        return if (idag.isAfter(naa)) idag else idag.plusDays(1)
    }

    /** Med tidssone, så varselet går til riktig klokkeslett også når vi stiller klokka. */
    fun ventMs(naa: LocalDateTime, minutt: Int, sone: java.time.ZoneId): Long =
        Duration.between(naa.atZone(sone), neste(naa, minutt).atZone(sone)).toMillis()

    fun sett(ctx: Context, pa: Boolean, minutt: Int) {
        prefs(ctx).edit().putBoolean("pa", pa).putInt("minutt", minutt).apply()
        planlegg(ctx)
    }

    /** Planlegger (eller fjerner) neste varsel. Erstatter det som lå der fra før. */
    fun planlegg(ctx: Context) {
        val wm = WorkManager.getInstance(ctx)
        if (!pa(ctx)) { wm.cancelUniqueWork(JOBB); return }
        val naa = LocalDateTime.now()
        val ventMs = ventMs(naa, minutt(ctx), java.time.ZoneId.systemDefault()).coerceAtLeast(1000)
        wm.enqueueUniqueWork(JOBB, ExistingWorkPolicy.REPLACE,
            OneTimeWorkRequestBuilder<PaminnelseJobb>().setInitialDelay(ventMs, TimeUnit.MILLISECONDS).build())
    }

    /** Skal hun minnes på det i dag? Bare når runden er i gang og dagen ikke er fullført. */
    fun skalMinne(d: Data, idag: LocalDate): Boolean {
        val start = d.start ?: return false
        return !idag.isBefore(start) && !d.dag(idag).fullfort(d.regler)
    }

    fun vis(ctx: Context) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return
        ctx.getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(KANAL, "Daglig påminnelse", NotificationManager.IMPORTANCE_DEFAULT),
        )
        val apne = PendingIntent.getActivity(
            ctx, 9, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val v = NotificationCompat.Builder(ctx, KANAL)
            .setSmallIcon(R.drawable.ic_varsel)
            .setContentTitle("Hva har du gjennomført i dag?")
            .setContentText("Trykk for å krysse av dagens oppgaver i 75 Hard.")
            .setContentIntent(apne)
            .setAutoCancel(true)
            .build()
        NotificationManagerCompat.from(ctx).notify(VARSEL_ID, v)
    }
}

class PaminnelseJobb(ctx: Context, p: WorkerParameters) : CoroutineWorker(ctx, p) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        if (Paminnelse.pa(ctx) && Konto.id(ctx) != null && Paminnelse.skalMinne(Lager.last(ctx), Klokke.idag())) Paminnelse.vis(ctx)
        Paminnelse.planlegg(ctx)
        return Result.success()
    }
}
