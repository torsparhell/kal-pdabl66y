"""python -m bildekopi --oppsett <fil> <kommando>

  lag-oppsett   lager oppsett.json fra malen hvis den ikke finnes
  finn          viser hvor iCloud-bildene ligger og hvor mange det er
  kopier        kopierer alt nytt, kontrollerer og melder fra (den faste jobben)
  godkjenn      neste kjøring går selv om massesperren slo til
  status        viser STATUS.txt
"""
import argparse
import importlib.resources
import shutil
import sqlite3
import sys
import time
from datetime import datetime
from pathlib import Path

from . import VERSJON, bilde, felles, kilde, vakt
from .felles import Feil
from .lager import Lager

SOVN = time.sleep
FORKLARING = {
    "ok": "Alt iCloud viser på PC-en, er kopiert.",
    "delvis": "Noen filer lot seg ikke hente. De prøves igjen neste gang.",
    "ikke-funnet": kilde.HJELP + ".",
    "tom": "iCloud-mappa er tom. Åpne iCloud for Windows og se at du er logget inn og at iCloud Photos er på.",
    "icloud": "iCloud gir ikke fra seg filene nå. Åpne iCloud for Windows og se at du er logget inn. Prøves igjen av seg selv.",
    "c-full": "C: er nesten full, og iCloud har ikke frigjort plass ennå. Prøves igjen av seg selv.",
    "plass": "Disken med kopien er nesten full.",
    "disk": "Fikk ikke skrevet til disken med kopien.",
    "sperre": "STOPPET: uvanlig mye er endret eller borte på én gang. Ingenting i kopien er rørt. Si fra til Claude før du gjør noe.",
    "feil": "Stoppet med en feil. Si fra til Claude.",
}


class Kjoring:
    def __init__(self, o, logg):
        self.o, self.logg = o, logg
        self.nye = self.feilet = self.uleselige = self.behandlet = 0
        self.sist_status = 0
        self.sist_meldt = -1e9
        self.status = {"kode": "feil", "icloud": None, "mangler": None}

    def kjor(self):
        o, logg = self.o, self.logg
        felles.lav_prioritet()
        kilde.vis_plassholdere()
        with felles.EnOmGangen(o.rot / "logg" / "kopiering.las"):
            try:
                self.lager = Lager(o.rot)
            except Feil as e:
                logg(f"{e.kode}: {e}")
                vakt.meld(o, {"kode": e.kode})
                return 1
            try:
                self._alt()
            except Feil as e:
                self.status["kode"] = e.kode
                logg(f"{e.kode}: {e}")
            except Exception as e:
                t = e.__traceback__
                while t.tb_next:
                    t = t.tb_next
                logg(f"Uventet feil ({type(e).__name__}, {t.tb_frame.f_code.co_name}:{t.tb_lineno})")
                self.lager.db.rollback()
            finally:
                self._avslutt()
        return 0 if self.status["kode"] == "ok" else 1

    def _alt(self):
        o, lager, logg = self.o, self.lager, self.logg
        godkjent = lager.info("godkjent") == "1"
        if lager.reddet:
            logg("Lista var ødelagt eller borte. Bruker reserven")
        if n := lager.ta_opp_ukjente():
            logg(f"{n} filer i kopien manglet i lista og er tatt inn")
        if time.time() - float(lager.info("kontrollert") or 0) > 20 * 3600 or godkjent:
            antall = lager.db.execute("select count(*) from fil").fetchone()[0]
            skadd, sett = lager.kontroller(max(500, antall // 30), 10**9 if godkjent else o.sperre["kopiSkadet"])
            lager.info("kontrollert", time.time())
            logg(f"Kontrollerte {sett} kopier mot avtrykket. {skadd} skadet eller borte" + (", hentes på nytt hvis de finnes i iCloud" if skadd else ""))

        try:
            self.mappe = kilde.finn(o.kilde)
            self._frigjor_ventende()
            funnet = dict(kilde.filer(self.mappe))
        except OSError as e:                     # iCloud svarer ikke: en halv liste skal aldri telle som at resten er slettet
            raise Feil("icloud", f"iCloud-mappa lot seg ikke lese ({type(e).__name__} {getattr(e, 'winerror', None) or e.errno})")
        self.status["icloud"] = len(funnet)
        if not funnet:
            raise Feil("tom", "iCloud-mappa er tom")
        kjente = {r: (st, mt, t) for r, st, mt, t in lager.db.execute(
            "select rel, k.storrelse, mtime, tilstand from kilde k join fil f on f.id=k.fil where borte is null")}
        if not godkjent:
            self._massesperre(kjente, funnet)
        lager.info("godkjent", "0")
        naa = int(time.time())
        lager.db.executemany("update kilde set borte=? where rel=?", [(naa, r) for r in kjente.keys() - funnet.keys()])
        # Et bilde som er kommet tilbake uendret, trenger ikke lastes ned igjen
        for r, st, mt in lager.db.execute("select rel, storrelse, mtime from kilde where borte is not null").fetchall():
            if r in funnet and (funnet[r].st_size, funnet[r].st_mtime_ns) == (st, mt):
                lager.db.execute("update kilde set borte=null where rel=?", (r,))
        lager.db.commit()
        kjente = {r: (st, mt, t) for r, st, mt, t in lager.db.execute(
            "select rel, k.storrelse, mtime, tilstand from kilde k join fil f on f.id=k.fil where borte is null")}
        gjenstaar = [(r, st) for r, st in funnet.items() if kjente.get(r) != (st.st_size, st.st_mtime_ns, "ok")]
        gjenstaar.sort(key=lambda x: -x[1].st_mtime_ns)       # de nyeste først
        self.status["mangler"] = len(gjenstaar)
        logg(f"iCloud viser {len(funnet)} filer. {len(gjenstaar)} skal kopieres")
        self._skriv_status(gaar=True)
        paa_rad = 0
        for rel, st in gjenstaar:
            try:
                self._en(rel, st)
                paa_rad = 0
                self.status["mangler"] -= 1
            except FileNotFoundError:                          # slettet mens vi holdt på
                self.status["mangler"] -= 1
                self.status["icloud"] -= 1
            except OSError as e:
                self.feilet += 1
                paa_rad += 1
                logg(f"En fil lot seg ikke lese fra iCloud ({type(e).__name__} {getattr(e, 'winerror', None) or e.errno})")
                if paa_rad >= 15:
                    raise Feil("icloud", "15 filer på rad lot seg ikke hente")
            except (Feil, sqlite3.Error):                      # gjelder alt: disken, plassen eller lista
                raise
            except Exception as e:                             # én rar fil skal aldri stoppe de andre
                self.lager.db.rollback()
                self._slipp(rel)
                self.feilet += 1
                paa_rad += 1
                logg(f"En fil lot seg ikke kopiere ({type(e).__name__})")
                if paa_rad >= 15:
                    raise
            if not godkjent and self.behandlet >= o.sperre["uleselig"] and self.uleselige * 2 > self.behandlet:
                raise Feil("sperre", f"{self.uleselige} av {self.behandlet} filer fra iCloud kan ikke leses som bilder")
            if time.monotonic() - self.sist_status > 60:
                self._skriv_status(gaar=True)
        self.status["kode"] = "delvis" if self.status["mangler"] else "ok"

    def _massesperre(self, kjente, funnet):
        """Skadevare, eller noe som har gått galt i iCloud, treffer mange filer på én gang. Vanlig rydding og redigering gjør ikke det."""
        s, n = self.o.sperre, len(kjente)
        borte = len(kjente.keys() - funnet.keys())
        annen_storrelse = [r for r, k in kjente.items() if r in funnet and funnet[r].st_size != k[0]]
        bare_tid = [r for r, k in kjente.items() if r in funnet and funnet[r].st_size == k[0] and funnet[r].st_mtime_ns != k[1]]
        ukjent = sum(1 for r in funnet.keys() - kjente.keys() if bilde.endelse(r) not in bilde.KJENTE)
        grense = max(s["endret"], n * s["endretProsent"] / 100)
        if borte > max(s["borte"], n * s["borteProsent"] / 100):
            raise Feil("sperre", f"{borte} av {n} kjente filer er borte fra iCloud-mappa. Ingenting er rørt")
        if len(annen_storrelse) > grense:
            raise Feil("sperre", f"{len(annen_storrelse)} av {n} kjente filer er endret på én gang. Ingenting er rørt")
        if n and ukjent >= s["ukjentType"]:
            raise Feil("sperre", f"{ukjent} nye filer har en ukjent filtype. Ingenting er rørt")
        if len(bare_tid) > grense:
            # iCloud kan sette nye tidsstempler uten at bildene er endret. Prøv et utvalg i stedet for å laste ned alt på nytt
            for r in bare_tid[::max(1, len(bare_tid) // 20)]:
                if self._sha_i_kilden(r, funnet[r]) != self.lager.db.execute(
                        "select sha from kilde k join fil f on f.id=k.fil where rel=?", (r,)).fetchone()[0]:
                    raise Feil("sperre", f"{len(bare_tid)} av {n} kjente filer er endret på én gang. Ingenting er rørt")
            self.lager.db.executemany("update kilde set mtime=? where rel=?", [(funnet[r].st_mtime_ns, r) for r in bare_tid])
            self.lager.db.commit()
            self.logg(f"{len(bare_tid)} filer hadde fått nytt tidsstempel. Et utvalg er lest, og innholdet er det samme")

    # ---- Én fil fra iCloud, og plassen på C: ----
    def _les(self, rel, st):
        """Leser fila. Var den ikke på PC-en fra før, blir den frigjort igjen etterpå."""
        sti = self.mappe / rel
        if kilde.bare_i_skyen(kilde.attributter(sti)):
            self._vent_paa_plass(st.st_size)
            self.lager.db.execute("insert or ignore into hentet values (?)", (rel,))   # huskes selv om strømmen går nå
            self.lager.db.commit()
        start, n = time.monotonic(), 0
        for b in kilde.les(sti):
            n += len(b)
            yield b
        if self.o.maks_mbit > 0:
            SOVN(max(0, n / (self.o.maks_mbit * 125_000) - (time.monotonic() - start)))

    def _slipp(self, rel):
        if self.lager.db.execute("select 1 from hentet where rel=?", (rel,)).fetchone() and kilde.frigjor(self.mappe / rel):
            self.lager.db.execute("delete from hentet where rel=?", (rel,))
            self.lager.db.commit()

    def _sha_i_kilden(self, rel, st):
        import hashlib
        h = hashlib.sha256()
        for b in self._les(rel, st):
            h.update(b)
        self._slipp(rel)
        return h.hexdigest()

    def _en(self, rel, st):
        try:
            fid, ny = self.lager.ta_imot(self._les(rel, st), st, rel.rpartition("/")[2], self.o.minste_kopi)
        except OSError:
            self._slipp(rel)
            raise
        # Stemplene leses på nytt: iCloud kan sette dem når fila lastes ned
        etter = (self.mappe / rel).lstat()
        self.lager.koble(rel, etter if etter.st_size == st.st_size else st, fid)
        self._slipp(rel)
        self.behandlet += 1
        self.nye += ny
        if self.lager.db.execute("select lesbar from fil where id=?", (fid,)).fetchone()[0] == 0:
            self.uleselige += 1

    def _frigjor_ventende(self):
        for rel, in self.lager.db.execute("select rel from hentet").fetchall():
            self._slipp(rel)

    def _vent_paa_plass(self, trenger):
        """C: skal aldri under grensen. iCloud frigjør i sin egen takt, så vent litt før vi gir oss."""
        slutt = time.monotonic() + self.o.vent_min * 60
        while shutil.disk_usage(self.mappe).free - trenger < self.o.minste_kilde:
            self._frigjor_ventende()
            if time.monotonic() > slutt:
                raise Feil("c-full", f"Mindre enn {self.o.minste_kilde / 1e9:.0f} GB ledig der iCloud laster ned")
            self._skriv_status(gaar=True, merknad="Venter på at iCloud skal frigjøre plass på C:.")
            SOVN(15)

    # ---- Status ----
    def _avslutt(self):
        try:
            if hasattr(self, "mappe"):
                self._frigjor_ventende()
            if not self.lager.skriv_liste():      # ellers er reserven gammel den dagen den trengs, uten at noen vet det
                self.logg("Fikk ikke skrevet reserven av lista")
                if self.status["kode"] == "ok":
                    self.status["kode"] = "disk"
        except (Feil, OSError) as e:
            self.logg(f"Fikk ikke avsluttet rent ({type(e).__name__})")
        self.status |= self.lager.tall() | {"nye": self.nye}
        s = self.status
        ventende = self.lager.db.execute("select count(*) from hentet").fetchone()[0]
        self.logg(f"{s['kode']}. iCloud {s['icloud']}, i kopien {s['kopi']}, nye {s['nye']}, mangler {s['mangler']}, slettet i iCloud {s['borte']}, "
                  f"uleselige {s['uleselig']}, tapte kopier {s['tapt']}, ikke frigjort på C: {ventende}")
        self._skriv_status()
        self.lager.lukk()
        if not vakt.meld(self.o, s):
            self.logg("Fikk ikke meldt fra til vakta")

    def _skriv_status(self, gaar=False, merknad=""):
        self.sist_status = time.monotonic()
        t, s = self.lager.tall(), self.status
        if gaar and s["mangler"] and self.sist_status - self.sist_meldt > 3600:      # første runde tar mange timer: vakta skal se at den går
            self.sist_meldt = self.sist_status
            vakt.meld(self.o, s | t | {"kode": "delvis", "nye": self.nye})
        vis = lambda n: "?" if n is None else f"{n:,}".replace(",", " ")
        linjer = [f"Bildekopi {VERSJON} – {datetime.now():%d.%m.%Y kl. %H:%M}", "",
                  ("Kopierer nå. " + merknad).strip() if gaar else FORKLARING[s["kode"]], "",
                  f"iCloud viser på PC-en:        {vis(s['icloud'])}",
                  f"Mangler i kopien:             {vis(s['mangler'])}",
                  f"I kopien:                     {vis(t['kopi'])}  ({t['byte'] / 1e9:.1f} GB)",
                  f"Slettet i iCloud, beholdt:    {vis(t['borte'])}"]
        if t["uleselig"]:
            linjer.append(f"Ser skadet ut alt i iCloud:   {vis(t['uleselig'])}  (se «NEI» i liste\\liste.csv – kanskje bildet er helt på telefonen)")
        if t["tapt"]:
            linjer.append(f"Tapte kopier:                 {vis(t['tapt'])}  (hentes på nytt hvis de finnes i iCloud)")
        linjer += ["", "Sammenlign tallet med det som står nederst i Bilder på iPhone. En Live Photo kan telles litt ulikt."]
        try:
            (self.o.rot / "STATUS.txt").write_text("\n".join(linjer) + "\n", "utf-8-sig")
        except OSError:
            pass


def main(argv=None):
    a = argparse.ArgumentParser(prog="bildekopi", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("--oppsett", default="oppsett.json")
    a.add_argument("--versjon", action="version", version=VERSJON)
    a.add_argument("kommando", choices=["lag-oppsett", "finn", "kopier", "godkjenn", "status"])
    v = a.parse_args(argv)
    for s in (sys.stdout, sys.stderr):
        if s is not None:
            s.reconfigure(encoding="utf-8", errors="replace")
    try:
        if v.kommando == "lag-oppsett" and not Path(v.oppsett).exists():
            Path(v.oppsett).write_text(importlib.resources.files(__package__).joinpath("mal.json").read_text("utf-8"), "utf-8")
        o = felles.Oppsett(v.oppsett)
        if v.kommando == "kopier":
            return Kjoring(o, felles.Logg(o.rot / "logg")).kjor()
        if v.kommando == "finn":
            kilde.vis_plassholdere()
            m = kilde.finn(o.kilde)
            print(f"Fant iCloud-bildene i {str(m).removeprefix(chr(92) * 2 + '?' + chr(92))}: {sum(1 for _ in kilde.filer(m))} filer.")
        elif v.kommando == "godkjenn":
            with felles.EnOmGangen(o.rot / "logg" / "kopiering.las"):
                lager = Lager(o.rot)
                lager.info("godkjent", "1")
                lager.lukk()
        elif v.kommando == "status":
            f = o.rot / "STATUS.txt"
            print(f.read_text("utf-8-sig") if f.exists() else "Ingen kjøring ennå.")
    except Feil as e:
        print(str(e) + ".")          # vanlig tekst: PowerShell gjør stderr til rød feil
        return 2
    except KeyboardInterrupt:
        return 130
    return 0


if __name__ == "__main__":
    sys.exit(main())
