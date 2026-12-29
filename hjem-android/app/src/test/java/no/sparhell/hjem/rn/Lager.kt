package no.sparhell.hjem.rn

import android.content.Context
import android.content.SharedPreferences
import androidx.test.core.app.ApplicationProvider

/** Tomt lager til hver prøve */
internal fun prove(): SharedPreferences = ApplicationProvider.getApplicationContext<Context>().getSharedPreferences("prove-${System.nanoTime()}", Context.MODE_PRIVATE)
