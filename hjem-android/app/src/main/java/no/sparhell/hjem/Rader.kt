package no.sparhell.hjem

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.AnimationVector2D
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.spring
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.offset
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.round
import kotlinx.coroutines.launch

/** En rad som vises, og om den er på vei inn eller ut. */
private data class VistRad<T>(val id: String, val rad: T, val synlig: MutableTransitionState<Boolean>)

private class RadLager<T> {
    private var vist: List<VistRad<T>>? = null

    /** Den nye lista, med radene som nettopp er borte der de sto til de har glidd ut. */
    fun flett(rader: List<T>, id: (T) -> String): List<VistRad<T>> {
        val for_ = vist
        val gamle = for_.orEmpty().associateBy { it.id }
        val ut = rader.map { r ->
            val g = gamle[id(r)]
            // Første gang står alt der med en gang; etterpå glir en ny rad inn
            VistRad(id(r), r, g?.synlig ?: MutableTransitionState(for_ == null)).also { it.synlig.targetState = true }
        }.toMutableList()
        val nye = ut.mapTo(HashSet()) { it.id }
        for_.orEmpty().forEachIndexed { i, v ->
            if (v.id in nye) return@forEachIndexed
            v.synlig.targetState = false
            if (v.synlig.isIdle) return@forEachIndexed   // ferdig med å gli ut
            val foran = for_!!.take(i).lastOrNull { f -> ut.any { it.id == f.id } }
            ut.add(if (foran == null) 0 else ut.indexOfFirst { it.id == foran.id } + 1, v)
        }
        vist = ut
        return ut
    }
}

/**
 * Radene i et kort: nye rader glir inn, rader som er borte glir ut, og en rad som får ny plass (krysset av) glir dit –
 * som i Påminnelser (gk-hjem-21). E-ink tegner uten bevegelse. Følger telefonens «Fjern animasjoner».
 */
@Composable
fun <T> GliRader(rader: List<T>, id: (T) -> String, rolig: Boolean, rad: @Composable (forst: Boolean, T) -> Unit) {
    if (rolig) {
        rader.forEachIndexed { i, r -> key(id(r)) { rad(i == 0, r) } }
        return
    }
    val lager = remember { RadLager<T>() }
    val vist = remember(rader) { lager.flett(rader, id) }
    Column {
        vist.forEachIndexed { i, v ->
            key(v.id) {
                AnimatedVisibility(
                    visibleState = v.synlig,
                    modifier = Modifier.glirTilPlass(),
                    enter = expandVertically() + fadeIn(),
                    exit = shrinkVertically() + fadeOut(),
                ) { Column { rad(i == 0, v.rad) } }
            }
        }
    }
}

/** Glir til den nye plassen i kolonnen i stedet for å hoppe. */
private fun Modifier.glirTilPlass(): Modifier = composed {
    val scope = rememberCoroutineScope()
    var maal by remember { mutableStateOf(IntOffset.Zero) }
    var gang by remember { mutableStateOf<Animatable<IntOffset, AnimationVector2D>?>(null) }
    onPlaced { maal = it.positionInParent().round() }
        .offset {
            val a = gang ?: Animatable(maal, IntOffset.VectorConverter).also { gang = it }
            if (a.targetValue != maal) scope.launch { a.animateTo(maal, spring(stiffness = Spring.StiffnessMediumLow)) }
            a.value - maal
        }
}
