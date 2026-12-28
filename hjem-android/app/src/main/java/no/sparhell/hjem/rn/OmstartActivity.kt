package no.sparhell.hjem.rn

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Process
import no.sparhell.hjem.MainActivity

/**
 * Starter appen på nytt når React Native stoppet på en feil: en ny prosess er det eneste som gir en ren start. Ligger i en egen
 * prosess, stopper den gamle, og åpner forsiden med «Fliser til iPaden» oppå, så tilbakeknappen virker som før.
 */
class OmstartActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Process.killProcess(intent.getIntExtra(GAMMEL, 0))
        startActivities(arrayOf(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK), Intent(this, FlisActivity::class.java)))
        finish()
        Runtime.getRuntime().exit(0)
    }
    companion object {
        private const val GAMMEL = "gammel"
        fun start(c: Context) = c.startActivity(Intent(c, OmstartActivity::class.java).putExtra(GAMMEL, Process.myPid()).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK))
    }
}
