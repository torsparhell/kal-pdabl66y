import { useEffect, useRef, useState } from 'react';
import { Animated, Easing, type GestureResponderEvent, Pressable, View } from 'react-native';
import { useRolig } from '../bevegelse';
import { Ramme, TarTrykk, Tx } from '../egne/deler';
import { feir } from '../kryss';

// Festmodus i Smartflisa (Tor 31.12.2026): fra nyttårsaften til 1.1 kl. 15 viser den bare fest, nedtelling og dagen derpå.
// Nytt kort hvert 20. minutt. Går av seg selv. Midlertidig: hele fila kan slettes etter nyttår.

const START = new Date(2026, 11, 31, 0).getTime(), MIDNATT = new Date(2027, 0, 1).getTime(), SLUTT = new Date(2027, 0, 1, 15).getTime();
export const festPaa = (naa: number) => naa >= START && naa < SLUTT;

type Kort = { farge: string; tittel: string; ikon: string } & (
  | { slag: 'trekk'; emoji: string; over: string; svar: string[]; knapp: string }
  | { slag: 'bingo'; ruter: string[] }
  | { slag: 'raketter'; stort: string; under: string }
  | { slag: 'teller'; emoji: string; enhet: string; heia: string[] }
  | { slag: 'hode' }
  | { slag: 'pust' }
  | { slag: 'duell' }
  | { slag: 'reaksjon' }
  | { slag: 'stopp' }
  | { slag: 'meter' }
  | { slag: 'valg'; par: [string, string][] }
);

const SPAA: Kort = { slag: 'trekk', farge: '#3B2A6B', tittel: 'Spåkula 2027', ikon: 'sparkles', emoji: '🔮', over: 'Ta på kula og tenk på 2027', knapp: 'Spå meg', svar: ['Du får rett i en krangel. Bare én', 'En sokk kommer tilbake fra de døde', 'Du sier «jeg skal bare» 4 000 ganger', 'Noen spanderer pizza på deg', 'Du finner penger i en gammel jakke', 'Du begynner med en hobby. Kort', 'Toget er presist. Du er ikke', 'Stor lykke. Liten oppvask'] };
const BINGO: Kort = { slag: 'bingo', farge: '#12504A', tittel: 'Nyttårsbingo', ikon: 'square.grid.3x3.fill', ruter: ['«Vi sees neste år»', 'Et glass velter', 'Noen ser på klokka', '«Jeg skulle egentlig ikke»', 'Raketten går feil vei', 'Noen synger feil tekst', '«Hva skal du i 2027?»', 'Chipsen er tom', 'Noen gjesper før 23'] };
const HVEM: Kort = { slag: 'trekk', farge: '#1F4E8C', tittel: 'Pek på en', ikon: 'hand.point.right.fill', emoji: '👉', over: 'Alle peker samtidig: hvem vil mest sannsynlig', knapp: 'Ny runde', svar: ['sovne før midnatt?', 'ringe noen kl. 00.01 og gråte litt?', 'brenne seg på et stjerneskudd?', 'love å begynne å trene?', 'spise kald pizza til frokost?', 'holde tale uten at noen ba om det?', 'miste telefonen i kveld?', 'fortsatt danse kl. 03?'] };
const FORSETT: Kort = { slag: 'trekk', farge: '#2F5D2A', tittel: 'Forsett du ikke holder', ikon: 'checklist', emoji: '📝', over: 'Ditt nyttårsforsett er', knapp: 'Nei, et annet', svar: ['Brette klærne samme dag', 'Lese bruksanvisningen først', 'Legge meg før kl. 22', 'Svare på meldinger med en gang', 'Drikke to liter vann før lunsj', 'Aldri trykke slumre igjen', 'Rydde boden. Hele', 'Lære meg trekkspill'] };
const SKAAL: Kort = { slag: 'trekk', farge: '#7A4A0E', tittel: 'Skåltalen', ikon: 'wineglass.fill', emoji: '🥂', over: 'Reis deg, løft glasset og si høyt', knapp: 'Ny tale', svar: ['«For dem som vasker opp i morgen»', '«For alt vi nesten fikk gjort i 2026»', '«For naboen med de dyre rakettene»', '«For katten, som hater hele kvelden»', '«Må 2027 ha færre passord»', '«For sofaen. Den sviktet aldri»', '«For oss, og særlig meg»'] };
const DANS: Kort = { slag: 'trekk', farge: '#7A1F63', tittel: 'Dansekommando', ikon: 'music.note', emoji: '🕺', over: 'Hele rommet, i ti sekunder', knapp: 'Neste trekk', svar: ['Roboten', 'Pappadansen', 'Sakte film', 'Luftgitar på gulvet', 'Sprinkleren', 'Frys til noen ler', 'Ballett uten å kunne ballett'] };
const MIM: Kort = { slag: 'trekk', farge: '#205A63', tittel: 'Mim det', ikon: 'theatermasks.fill', emoji: '🎭', over: 'En mimer uten lyd, resten gjetter', knapp: 'Nytt ord', svar: ['Lokfører som har forsovet seg', 'Katt som ser en rakett', 'Noen som leter etter nøklene', 'Første dag på treningssenteret', 'Pinnekjøtt som koker tørt', 'Selfie i motvind', 'Å bære inn alle posene på én gang'] };
const BATTERI: Kort = { slag: 'raketter', farge: '#0B1F45', tittel: 'Rakettbatteriet', ikon: 'sparkles', stort: '🎆', under: 'Trykk hvor som helst. Gratis og uten bråk' };
const GODTNYTT: Kort = { slag: 'raketter', farge: '#141B45', tittel: 'Nå skjedde det', ikon: 'party.popper.fill', stort: 'Godt nytt år!', under: '2027 er her. Trykk for flere raketter' };
const NATTMAT: Kort = { slag: 'trekk', farge: '#6B3410', tittel: 'Nattmathjulet', ikon: 'fork.knife', emoji: '🌭', over: 'Hjulet har bestemt', knapp: 'Spinn', svar: ['Pølse i lompe', 'Kald pizza', 'Ostesmørbrød', 'Restene av desserten', 'Knekkebrød med alt', 'Nudler', 'Chips med skje'] };
const FORSTE: Kort = { slag: 'trekk', farge: '#3F2A75', tittel: 'Første i 2027', ikon: 'trophy.fill', emoji: '🏆', over: 'Kåre noen. Hvem var først ute med', knapp: 'Ny pris', svar: ['å gjespe?', 'å bryte et forsett?', 'å si «i fjor» som en vits?', 'å ta av seg skoene?', 'å søle?', 'å snakke om å dra hjem?'] };
const TELEFON: Kort = { slag: 'trekk', farge: '#24406B', tittel: 'Telefonvakta', ikon: 'hand.raised.fill', emoji: '📵', over: 'Før du sender den meldingen', knapp: 'Spør vakta', svar: ['Send den i morgen', 'Les den høyt for rommet først', 'Drikk et glass vann, tenk igjen', 'Et hjerte holder', 'Vakta sier nei', 'Ikke til sjefen. Aldri til sjefen'] };
const SOVE: Kort = { slag: 'trekk', farge: '#1E2F55', tittel: 'Soveplasslotteriet', ikon: 'bed.double.fill', emoji: '🛌', over: 'Din plass i natt', knapp: 'Trekk', svar: ['Sofaen, den gode enden', 'Sofaen, sprekken i midten', 'Gulvet med én pute', 'Din egen seng. Jackpot', 'Lenestolen, sittende', 'Du får ikke sove, du rydder'] };
const HYSJ: Kort = { slag: 'trekk', farge: '#274B57', tittel: 'God morgen, hviskende', ikon: 'speaker.slash.fill', emoji: '🤫', over: 'Husreglene før frokost', knapp: 'Neste regel', svar: ['Ingen støvsuger', 'Gardinene blir der de er', 'Spørsmål besvares med nikk', 'Den som lager kaffe, er helt', 'Ingen snakker om i går ennå', 'Joggebukse er pliktig antrekk'] };
const HODE: Kort = { slag: 'hode', farge: '#4A3263', tittel: 'Hodemåleren', ikon: 'waveform.path.ecg' };
const VANN: Kort = { slag: 'teller', farge: '#0F4C75', tittel: 'Vannredningen', ikon: 'drop.fill', emoji: '💧', enhet: 'glass', heia: ['Trykk for hvert glass', 'En god start', 'Hodet sier takk', 'Nå snakker vi', 'Nesten et menneske', 'Frisk som en fisk'] };
const FROKOST: Kort = { slag: 'trekk', farge: '#7A5210', tittel: 'Reparasjonsfrokost', ikon: 'fork.knife', emoji: '🍳', over: 'Legen på veggen skriver ut', knapp: 'Ny resept', svar: ['Egg og bacon', 'Rester rett fra kjøleskapet', 'Toast med alt for mye ost', 'Brus med is', 'Buljong i kopp', 'Pizza. Det er lov i dag'] };
const RYDD: Kort = { slag: 'trekk', farge: '#24593A', tittel: 'Ryddelotteriet', ikon: 'trash.fill', emoji: '🧹', over: 'Trekk ett lodd hver', knapp: 'Trekk lodd', svar: ['Du samler glass', 'Du tar søpla', 'Du åpner et vindu', 'Du starter oppvaskmaskinen', 'Du finner fjernkontrollen', 'Fri! Ikke si det til noen', 'Du lager kaffe til alle'] };
const BEVIS: Kort = { slag: 'trekk', farge: '#55306B', tittel: 'Bevisrunden', ikon: 'magnifyingglass', emoji: '🕵️', over: 'Etterforsk i fellesskap', knapp: 'Neste sak', svar: ['Hvem spiste den siste biten?', 'Hvem sin er den sokken?', 'Hvem satte på den sangen tre ganger?', 'Hva lovte du bort i går?', 'Hvorfor står osten der?', 'Hvem tok 47 bilder av taket?'] };
const PUST: Kort = { slag: 'pust', farge: '#14505A', tittel: 'Pust med ringen', ikon: 'wind' };
const SOFA: Kort = { slag: 'trekk', farge: '#3C4A1F', tittel: 'Dagens treningsøkt', ikon: 'sofa.fill', emoji: '🛋️', over: 'Ingen reiser seg. Øvelsen er', knapp: 'Neste øvelse', svar: ['Snu puta, 3 ganger', 'Strekk deg etter fjernkontrollen', 'Liggende teppebrett', 'Løft ett øyelokk. Så det andre', 'Planken, men på ryggen', 'Gå til kjøleskapet. Maks innsats'] };
const STATUS: Kort = { slag: 'trekk', farge: '#2D3F73', tittel: 'Forsettstatus', ikon: 'chart.bar.fill', emoji: '📉', over: 'Offisiell måling, 1. januar', knapp: 'Mål igjen', svar: ['Fortsatt i live. Så vidt', 'Utsatt til mandag', 'Brutt kl. 09.14', 'Holder, fordi du sover', 'Omdøpt til «ønske»', 'Sterk innsats i teorien'] };

const DUELL: Kort = { slag: 'duell', farge: '#1B1F5C', tittel: 'Rakettkappløpet', ikon: 'flag.checkered' };
const REAKSJON: Kort = { slag: 'reaksjon', farge: '#263F35', tittel: 'Lynrefleks', ikon: 'bolt.fill' };
const STOPP: Kort = { slag: 'stopp', farge: '#3A2458', tittel: 'Treff 10 sekunder', ikon: 'stopwatch.fill' };
const METER: Kort = { slag: 'meter', farge: '#55205F', tittel: 'Stemningsmåleren', ikon: 'flame.fill' };
const ENTEN: Kort = { slag: 'valg', farge: '#1D4A66', tittel: 'Velg side', ikon: 'arrow.left.arrow.right', par: [['Pinnekjøtt', 'Kalkun'], ['Raketter', 'Stjerneskudd'], ['Danse', 'Sitte i sofaen'], ['Ananas på pizza', 'Aldri i livet'], ['Morgenfugl', 'Nattugle'], ['Sjokolade', 'Chips'], ['Hytte', 'Storby'], ['Synge høyt', 'Mime stille']] };
const OPPDRAG: Kort = { slag: 'trekk', farge: '#2B2B55', tittel: 'Hemmelig oppdrag', ikon: 'eye.fill', emoji: '🤐', over: 'Les alene. Ikke bli avslørt', knapp: 'Nytt oppdrag', svar: ['Få noen til å si «nyttårsaften»', 'Bruk ordet «fantastisk» tre ganger', 'Få to personer til å skåle for ingenting', 'Snakk om vær i to minutter', 'Gi tre komplimenter til sko', 'Få noen til å vise et bilde av et dyr', 'Nynn samme sang til noen blir smittet'] };
const KAPSEL: Kort = { slag: 'trekk', farge: '#5A3A14', tittel: 'Tidskapselen', ikon: 'hourglass', emoji: '⏳', over: 'Svar høyt. Vi sjekker om ett år', knapp: 'Nytt spørsmål', svar: ['Hva har du lært innen neste nyttår?', 'Hvor feirer du om ett år?', 'Hva blir årets sang i 2027?', 'Hva i rommet finnes ikke om ett år?', 'Hvem får den største nyheten?', 'Hva gleder du deg mest til?', 'Hvilken matrett oppdager du?'] };
const BOKSTAV: Kort = { slag: 'trekk', farge: '#1E5A4A', tittel: 'Bokstavjakten', ikon: 'textformat', emoji: '🔤', over: 'Rundt bordet. Stopper du, er du ute', knapp: 'Ny runde', svar: ['Mat på P', 'Sted på B', 'Dyr på S', 'Ting i en bod på K', 'Yrke på L', 'Snop på M', 'Noe kaldt på I', 'Sang med en farge i'] };
const FORTELL: Kort = { slag: 'trekk', farge: '#6A2440', tittel: 'Fortell om', ikon: 'bubble.left.and.bubble.right.fill', emoji: '💬', over: 'Den yngste starter. Ett minutt', knapp: 'Nytt tema', svar: ['Årets flaueste øyeblikk', 'Beste kjøpet i år', 'Verste gaven du har fått', 'Din første jobb', 'Noe du trodde på altfor lenge', 'Årets beste måltid', 'En gang du gikk helt feil'] };
const TERNING: Kort = { slag: 'trekk', farge: '#24515E', tittel: 'Festterningen', ikon: 'die.face.5.fill', emoji: '🎲', over: 'Kast, og gjør det terningen sier', knapp: 'Kast', svar: ['Gi en high five til alle', 'Bytt plass med en valgfri', 'Snakk som en konduktør i ett minutt', 'Velg neste sang', 'Hent noe godt til naboen', 'Stå på ett bein til neste kast', 'Alle andre skryter av deg'] };

/** Nytt kort hvert 20. minutt. Kvelden fra kl. 16, natta fra midnatt (nedtellingen tar timen før), dagen derpå fra kl. 06. */
const KVELD = [DUELL, OPPDRAG, ENTEN, REAKSJON, KAPSEL, METER, BOKSTAV, STOPP, FORTELL, TERNING, BINGO, HVEM, SPAA, FORSETT, SKAAL, DANS, MIM, BATTERI];
const NATT = [GODTNYTT, DUELL, NATTMAT, METER, FORSTE, TERNING, DANS, STOPP, TELEFON, ENTEN, SOVE, REAKSJON];
const MORGEN = [HYSJ, HODE, VANN, FROKOST, RYDD, BEVIS, PUST, SOFA, STATUS];
const BOLK = 20 * 60000, KL16 = new Date(2026, 11, 31, 16).getTime(), KL06 = new Date(2027, 0, 1, 6).getTime();
function kortFor(naa: number): { k: Kort; nr: number } {
  const [liste, fra] = naa < MIDNATT ? [KVELD, KL16] : naa < KL06 ? [NATT, MIDNATT] : [MORGEN, KL06];
  const nr = Math.floor((naa - fra) / BOLK);
  return { k: nr < 0 ? SPAA : liste[nr % liste.length], nr: Math.floor(naa / BOLK) };
}

const HVIT = '#FFFFFF', GUL = '#FFD27A', DUS = 'rgba(255,255,255,0.75)';
const Stor = ({ t, str, farge = HVIT }: { t: string; str: number; farge?: string }) => <Tx maxFontSizeMultiplier={1} style={{ fontSize: str, lineHeight: Math.round(str * 1.25), fontWeight: '800', textAlign: 'center', color: farge }}>{t}</Tx>;
const Knapp = ({ t }: { t: string }) => <View style={{ alignSelf: 'center', minHeight: 48, paddingHorizontal: 24, borderRadius: 24, justifyContent: 'center', backgroundColor: 'rgba(255,255,255,0.18)' }}><Tx style={{ fontSize: 19, fontWeight: '700', color: HVIT }}>{t}</Tx></View>;
const MIDT = { flex: 1, alignItems: 'center', justifyContent: 'center', gap: 12 } as const;

/** Spretter inn hver gang `nokkel` byttes */
function Sprett({ nokkel, children }: { nokkel: string | number; children: React.ReactNode }) {
  const rolig = useRolig(), v = useRef(new Animated.Value(1)).current;
  useEffect(() => { if (rolig) return; v.setValue(0.4); const a = Animated.spring(v, { toValue: 1, friction: 4, tension: 90, useNativeDriver: true }); a.start(); return () => { a.stop(); v.setValue(1); }; }, [nokkel, rolig]);
  return <Animated.View style={{ alignSelf: 'stretch', transform: [{ scale: v }] }}>{children}</Animated.View>;
}

/** Trykk og få et nytt svar. Ruller gjennom noen først, som et hjul. */
function Trekk({ k, m }: { k: Extract<Kort, { slag: 'trekk' }>; m: number }) {
  const [i, settI] = useState(() => Math.floor(Math.random() * k.svar.length)), rull = useRef<ReturnType<typeof setInterval>>(undefined);
  useEffect(() => () => clearInterval(rull.current), []);
  const trekk = (e: GestureResponderEvent) => {
    feir(e); clearInterval(rull.current);
    let n = 0;
    rull.current = setInterval(() => { settI((x) => (x + 1 + Math.floor(Math.random() * (k.svar.length - 1))) % k.svar.length); if (++n >= 9) clearInterval(rull.current); }, 90);
  };
  return (
    <Pressable onPress={trekk} accessibilityRole="button" accessibilityLabel={k.knapp} style={MIDT}>
      <Stor t={k.emoji} str={m * 0.24} />
      <Tx style={{ fontSize: 19, textAlign: 'center', color: DUS }}>{k.over}</Tx>
      <Sprett nokkel={i}><Stor t={k.svar[i]} str={Math.max(24, m * 0.085)} farge={GUL} /></Sprett>
      <Knapp t={k.knapp} />
    </Pressable>
  );
}

const RADER = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]];
function Bingo({ k }: { k: Extract<Kort, { slag: 'bingo' }> }) {
  const [tatt, settTatt] = useState<number[]>([]);
  const bingo = RADER.some((r) => r.every((x) => tatt.includes(x)));
  return (
    <View style={{ flex: 1, gap: 6 }}>
      <Stor t={bingo ? '🎉 BINGO! 🎉' : 'Tre på rad vinner'} str={bingo ? 32 : 20} farge={GUL} />
      {[0, 3, 6].map((r) => (
        <View key={r} style={{ flex: 1, flexDirection: 'row', gap: 6 }}>
          {[r, r + 1, r + 2].map((i) => { const paa = tatt.includes(i); return (
            <Pressable key={i} onPress={(e) => { if (!paa) feir(e); settTatt((x) => (paa ? x.filter((y) => y !== i) : [...x, i])); }} accessibilityRole="checkbox" accessibilityState={{ checked: paa }}
              style={{ flex: 1, borderRadius: 14, padding: 4, alignItems: 'center', justifyContent: 'center', backgroundColor: paa ? GUL : 'rgba(255,255,255,0.14)' }}>
              <Tx adjustsFontSizeToFit numberOfLines={4} style={{ fontSize: 16, fontWeight: '700', textAlign: 'center', color: paa ? '#1B2233' : HVIT }}>{k.ruter[i]}</Tx>
            </Pressable>
          ); })}
        </View>
      ))}
    </View>
  );
}

const FARGER = [GUL, '#FF8FB3', '#8FD0FF', '#7FD6A0', '#C79BEB'];
type Smell = { nr: number; x: number; y: number; farge: string };
function Gnist({ s }: { s: Smell }) {
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => { const a = Animated.timing(v, { toValue: 1, duration: 1400, easing: Easing.out(Easing.cubic), useNativeDriver: true }); a.start(); return () => a.stop(); }, []);
  return (
    <View pointerEvents="none" style={{ position: 'absolute', left: s.x, top: s.y }}>
      {Array.from({ length: 16 }, (_, i) => { const a = (i / 16) * 2 * Math.PI, r = i % 2 ? 55 : 95; return (
        <Animated.View key={i} style={{ position: 'absolute', width: 9, height: 9, borderRadius: 5, backgroundColor: s.farge, opacity: v.interpolate({ inputRange: [0, 0.05, 0.6, 1], outputRange: [0, 1, 0.9, 0] }),
          transform: [{ translateX: v.interpolate({ inputRange: [0, 1], outputRange: [0, Math.cos(a) * r] }) }, { translateY: v.interpolate({ inputRange: [0, 0.6, 1], outputRange: [0, Math.sin(a) * r, Math.sin(a) * r + 30] }) }] }} />
      ); })}
    </View>
  );
}
/** Fyrverkeri: ett av seg selv innimellom, og ett der han trykker */
function Himmel({ b, h, children }: { b: number; h: number; children: React.ReactNode }) {
  const rolig = useRolig(), [smell, settSmell] = useState<Smell[]>([]), nr = useRef(0);
  const nytt = (x: number, y: number) => { const s = { nr: ++nr.current, x, y, farge: FARGER[nr.current % FARGER.length] }; settSmell((l) => [...l.slice(-5), s]); };
  useEffect(() => { if (rolig || !b) return; const t = setInterval(() => nytt(b * (0.15 + Math.random() * 0.7), h * (0.1 + Math.random() * 0.45)), 2200); return () => clearInterval(t); }, [b, h, rolig]);
  return (
    <Pressable onPress={(e) => { feir(e); nytt(e.nativeEvent.locationX, e.nativeEvent.locationY); }} accessibilityRole="button" accessibilityLabel="Skyt opp en rakett" style={{ flex: 1 }}>
      <View pointerEvents="none" style={MIDT}>{children}</View>
      {smell.map((s) => <Gnist key={s.nr} s={s} />)}
    </Pressable>
  );
}

const HODER: [string, string][] = [['😎', 'Mistenkelig frisk. Du får rydde'], ['🙂', 'Godkjent. Hent kaffe til de andre'], ['😐', 'Vann, mat, lav stemme'], ['🤕', 'Sofa er vedtatt. Ingen ankemulighet'], ['🧟', 'Vi later som du sover. Lykke til']];
function Hode({ m }: { m: number }) {
  const [v, settV] = useState<number | null>(null);
  return (
    <View style={MIDT}>
      <Stor t="Hvordan står det til?" str={Math.max(22, m * 0.075)} />
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'center', gap: 6 }}>
        {HODER.map(([e], i) => <Pressable key={e} onPress={(x) => { feir(x); settV(i); }} accessibilityRole="button" accessibilityLabel={HODER[i][1]} style={{ padding: 6, borderRadius: 18, backgroundColor: v === i ? 'rgba(255,255,255,0.28)' : 'transparent' }}><Stor t={e} str={Math.max(34, m * 0.11)} /></Pressable>)}
      </View>
      <Sprett nokkel={v ?? -1}><Stor t={v === null ? 'Trykk på ansiktet ditt' : HODER[v][1]} str={Math.max(20, m * 0.065)} farge={GUL} /></Sprett>
    </View>
  );
}

function Teller({ k, m }: { k: Extract<Kort, { slag: 'teller' }>; m: number }) {
  const [n, settN] = useState(0);
  return (
    <Pressable onPress={(e) => { feir(e); settN((x) => x + 1); }} accessibilityRole="button" accessibilityLabel="Ett glass til" style={MIDT}>
      <Sprett nokkel={n}><Stor t={k.emoji} str={m * 0.26} /></Sprett>
      <Stor t={`${n} ${k.enhet}`} str={m * 0.14} farge={GUL} />
      <Tx style={{ fontSize: 20, textAlign: 'center', color: DUS }}>{k.heia[Math.min(n, k.heia.length - 1)]}</Tx>
    </Pressable>
  );
}

function Pust({ m }: { m: number }) {
  const v = useRef(new Animated.Value(0)).current, [inn, settInn] = useState(true);
  useEffect(() => {
    let paa = true;
    const ta = (opp: boolean) => { if (!paa) return; settInn(opp); Animated.timing(v, { toValue: opp ? 1 : 0, duration: opp ? 4000 : 6000, easing: Easing.inOut(Easing.sin), useNativeDriver: true }).start(({ finished }) => { if (finished) ta(!opp); }); };
    ta(true);
    return () => { paa = false; v.stopAnimation(); };
  }, []);
  const d = m * 0.55;
  return (
    <View style={MIDT}>
      <View style={{ width: d, height: d, alignItems: 'center', justifyContent: 'center' }}>
        <Animated.View style={{ position: 'absolute', width: d, height: d, borderRadius: d / 2, backgroundColor: 'rgba(143,208,255,0.35)', transform: [{ scale: v.interpolate({ inputRange: [0, 1], outputRange: [0.45, 1] }) }] }} />
        <Stor t={inn ? 'Inn' : 'Ut'} str={m * 0.1} />
      </View>
      <Tx style={{ fontSize: 19, textAlign: 'center', color: DUS }}>Ingen forventer mer av deg nå</Tx>
    </View>
  );
}

/** Siste timen før midnatt: minutter og sekunder, og bare store tall det siste minuttet */
function Nedtelling({ naa, b, h }: { naa: number; b: number; h: number }) {
  const s = Math.max(0, Math.ceil((MIDNATT - naa) / 1000)), m = Math.min(b, h || b);
  const tekst = s <= 60 ? String(s) : `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
  const heia = s <= 10 ? 'NÅ TELLER ALLE!' : s <= 60 ? 'Reis dere!' : s <= 300 ? 'Fyll glassene og ta på jakka' : s <= 900 ? 'Finn skoene. Begge to' : 'Snart er 2026 historie';
  return (
    <Himmel b={b} h={h}>
      <Sprett nokkel={s <= 60 ? s : heia}><Stor t={tekst} str={s <= 60 ? m * 0.5 : m * 0.26} farge={GUL} /></Sprett>
      <Stor t={heia} str={Math.max(22, m * 0.08)} />
    </Himmel>
  );
}

const FLATE = 'rgba(255,255,255,0.14)';
const Liten = ({ t }: { t: string }) => <Tx style={{ fontSize: 19, textAlign: 'center', color: DUS }}>{t}</Tx>;

/** To spillere, hver sin halvdel. onTouchStart, så begge kan trykke samtidig. */
function Duell({ m }: { m: number }) {
  const [p, settP] = useState([0, 0]), [h, settH] = useState(0), MAAL = 30;
  const vinner = p[0] >= MAAL ? 0 : p[1] >= MAAL ? 1 : null;
  const trykk = (i: number) => settP((x) => (x[0] >= MAAL || x[1] >= MAAL ? x : x.map((v, j) => (j === i ? v + 1 : v))));
  return (
    <View style={{ flex: 1, gap: 8 }}>
      <Stor t={vinner === null ? 'Trykk fortest på din side' : vinner === 0 ? 'Venstre vant! 🏆' : 'Høyre vant! 🏆'} str={20} farge={GUL} />
      <View style={{ flex: 1, flexDirection: 'row', gap: 8 }} onLayout={(e) => settH(e.nativeEvent.layout.height)}>
        {[0, 1].map((i) => (
          <View key={i} onTouchStart={() => trykk(i)} accessible accessibilityRole="button" accessibilityLabel={i ? 'Høyre rakett' : 'Venstre rakett'} style={{ flex: 1, borderRadius: 18, backgroundColor: FLATE }}>
            <View pointerEvents="none" style={{ position: 'absolute', left: 0, right: 0, bottom: 8 + Math.max(0, h - 90) * Math.min(1, p[i] / MAAL), alignItems: 'center' }}><Stor t="🚀" str={Math.max(36, m * 0.14)} /></View>
          </View>
        ))}
      </View>
      {vinner !== null ? <Pressable onPress={() => settP([0, 0])} accessibilityRole="button"><Knapp t="En gang til" /></Pressable> : null}
    </View>
  );
}

function Reaksjon({ m }: { m: number }) {
  const [s, settS] = useState<{ f: 'klar' | 'vent' | 'naa' | 'ferdig'; t: string }>({ f: 'klar', t: 'Trykk for å starte' }), fra = useRef(0), klokke = useRef<ReturnType<typeof setTimeout>>(undefined), best = useRef(Infinity);
  useEffect(() => () => clearTimeout(klokke.current), []);
  const trykk = () => {
    clearTimeout(klokke.current);
    if (s.f === 'vent') { settS({ f: 'ferdig', t: 'For tidlig! Prøv igjen' }); return; }
    if (s.f === 'naa') { const ms = Date.now() - fra.current; best.current = Math.min(best.current, ms); settS({ f: 'ferdig', t: `${ms} millisekunder` }); return; }
    settS({ f: 'vent', t: 'Vent på grønt' });
    klokke.current = setTimeout(() => { fra.current = Date.now(); settS({ f: 'naa', t: 'NÅ!' }); }, 1500 + Math.random() * 3500);
  };
  return (
    <Pressable onPressIn={trykk} accessibilityRole="button" accessibilityLabel={s.t} style={[MIDT, { borderRadius: 18, backgroundColor: s.f === 'naa' ? '#1F9D55' : FLATE }]}>
      <Stor t="⚡️" str={m * 0.22} />
      <Stor t={s.t} str={Math.max(24, m * 0.09)} farge={GUL} />
      {Number.isFinite(best.current) ? <Liten t={`Kveldens beste her: ${best.current} ms`} /> : null}
    </Pressable>
  );
}

function Stoppeklokka({ m }: { m: number }) {
  const [gaar, settGaar] = useState(false), [tid, settTid] = useState<number | null>(null), fra = useRef(0);
  const trykk = () => { if (gaar) settTid((Date.now() - fra.current) / 1000); else { fra.current = Date.now(); settTid(null); } settGaar(!gaar); };
  const bom = tid === null ? 0 : Math.abs(tid - 10);
  return (
    <Pressable onPressIn={trykk} accessibilityRole="button" accessibilityLabel={gaar ? 'Stopp' : 'Start'} style={MIDT}>
      <Stor t={gaar ? '🤫' : '⏱️'} str={m * 0.22} />
      <Stor t={gaar ? 'Tell inni deg' : tid === null ? 'Start, og stopp på 10' : `${tid.toFixed(2).replace('.', ',')} sekunder`} str={Math.max(24, m * 0.09)} farge={GUL} />
      <Liten t={tid === null ? 'Ingen klokke å se på' : bom < 0.2 ? 'Helt vilt! Du er en klokke' : bom < 1 ? 'Ganske nær' : tid < 10 ? 'Utålmodig type' : 'God tid, ja'} />
      <Knapp t={gaar ? 'Stopp' : 'Start'} />
    </Pressable>
  );
}

const STEMNING = ['Bibliotek', 'Kaffeslabberas', 'Det tar seg', 'Dette er fest', 'Naboene hører dere', 'HELT AV HENGSLENE'];
function Meter({ m }: { m: number }) {
  const [n, settN] = useState(0);
  useEffect(() => { const t = setInterval(() => settN((x) => Math.max(0, x - 2)), 600); return () => clearInterval(t); }, []);
  const del = Math.min(1, n / 50);
  return (
    <Pressable onPressIn={() => settN((x) => Math.min(55, x + 2))} accessibilityRole="button" accessibilityLabel="Fyll opp stemningen" style={MIDT}>
      <Stor t={del >= 1 ? '🤯' : del > 0.6 ? '🥳' : del > 0.25 ? '🙂' : '😴'} str={m * 0.24} />
      <View style={{ alignSelf: 'stretch', height: 28, borderRadius: 14, backgroundColor: FLATE, overflow: 'hidden' }}><View style={{ width: `${del * 100}%`, height: 28, backgroundColor: GUL }} /></View>
      <Stor t={STEMNING[Math.min(5, Math.floor(del * 5.99))]} str={Math.max(22, m * 0.085)} farge={GUL} />
      <Liten t="Alle trykker så fort de kan" />
    </Pressable>
  );
}

function Valg({ k, m }: { k: Extract<Kort, { slag: 'valg' }>; m: number }) {
  const [i, settI] = useState(0), [st, settSt] = useState([0, 0]);
  return (
    <View style={{ flex: 1, gap: 8 }}>
      {[0, 1].map((side) => (
        <Pressable key={side} onPress={(e) => { feir(e); settSt((x) => x.map((v, j) => (j === side ? v + 1 : v))); }} accessibilityRole="button" accessibilityLabel={k.par[i][side]} style={{ flex: 1, borderRadius: 18, alignItems: 'center', justifyContent: 'center', padding: 8, backgroundColor: FLATE }}>
          <Stor t={k.par[i][side]} str={Math.max(24, m * 0.1)} />
          <Stor t={String(st[side])} str={Math.max(28, m * 0.12)} farge={GUL} />
        </Pressable>
      ))}
      <Pressable onPress={() => { settI((x) => (x + 1) % k.par.length); settSt([0, 0]); }} accessibilityRole="button"><Knapp t="Neste spørsmål" /></Pressable>
    </View>
  );
}

export function Fest() {
  const [naa, settNaa] = useState(Date.now()), [mal, settMal] = useState({ b: 0, h: 0 });
  const nedtelling = naa >= MIDNATT - 3600000 && naa < MIDNATT;
  useEffect(() => { const t = setInterval(() => settNaa(Date.now()), nedtelling ? 500 : 15000); return () => clearInterval(t); }, [nedtelling]);
  const { k, nr } = kortFor(naa), m = Math.min(mal.b || 320, (mal.h || 480) * 0.8);
  return (
    <TarTrykk stil={{ flex: 1 }}>
      <Ramme farge={nedtelling ? '#141B45' : k.farge} livlig ikon={nedtelling ? 'timer' : k.ikon} tittel={nedtelling ? 'Til 2027' : k.tittel}>
        <View style={{ flex: 1, overflow: 'hidden' }} onLayout={(e) => { const { width: b, height: h } = e.nativeEvent.layout; settMal({ b, h }); }}>
          {nedtelling ? <Nedtelling naa={naa} b={mal.b} h={mal.h} />
            : <View key={nr} style={{ flex: 1 }}>
              {k.slag === 'trekk' ? <Trekk k={k} m={m} />
                : k.slag === 'bingo' ? <Bingo k={k} />
                : k.slag === 'teller' ? <Teller k={k} m={m} />
                : k.slag === 'hode' ? <Hode m={m} />
                : k.slag === 'pust' ? <Pust m={m} />
                : k.slag === 'duell' ? <Duell m={m} />
                : k.slag === 'reaksjon' ? <Reaksjon m={m} />
                : k.slag === 'stopp' ? <Stoppeklokka m={m} />
                : k.slag === 'meter' ? <Meter m={m} />
                : k.slag === 'valg' ? <Valg k={k} m={m} />
                : <Himmel b={mal.b} h={mal.h}><Stor t={k.stort} str={k.stort.length > 3 ? m * 0.15 : m * 0.3} farge={GUL} /><Tx style={{ fontSize: 20, textAlign: 'center', color: DUS }}>{k.under}</Tx></Himmel>}
            </View>}
        </View>
      </Ramme>
    </TarTrykk>
  );
}
