using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;

namespace Brev.Win.Views
{
    /// <summary>
    /// «✦ Hva gjør vi med denne?» (Tor 18.12.2026, skisse godkjent): kortet rett under e-posten i leseren.
    /// Ett klikk (eller mikrofonen) sender e-posten til Claude (Opus, Edge-funksjonen brev-si). Valgene gjøres her:
    /// utkast åpner i skrivevinduet (sendes aldri herfra), arkiver, gjøremål med Angre, og «i morgen»/hintene lagres i
    /// brev_si så morgenkjøringen kan forberede jobben og lære av hva Tor velger. Svaret huskes per e-post så lenge
    /// Brev er åpent, så det står der når han kommer tilbake til e-posten.
    /// </summary>
    public sealed partial class HovedSide
    {
        private readonly Dictionary<string, ClaudeSvar> _claudeSvar = new Dictionary<string, ClaudeSvar>();
        private readonly Dictionary<string, string?> _claudeTale = new Dictionary<string, string?>();
        private CancellationTokenSource? _claudeArbeid;
        private string? _claudeVenterPa;
        /// <summary>Valg som gjøres akkurat nå (svar-id og tittel), så to klikk ikke gir to gjøremål.</summary>
        private readonly HashSet<string> _claudeValgGjores = new HashSet<string>();

        private static string ClaudeNokkel(EpostRad rad) =>
            string.IsNullOrEmpty(rad.Epost.MessageId) ? rad.Id : rad.Epost.MessageId!;

        private void KobleClaude()
        {
            Leseren.ClaudeAktiv = true;
            ClaudeKort kort = Leseren.ClaudeKort;
            Leseren.ClaudeForEpost += (_, rad) => VisClaudeFor(rad);
            // Den store knappen (tale = null) er alltid Opus. Det Tor sier, går til samme modell som svaret han har oppe
            // (Tor 18.12.2026: «trykker jeg på Haiku må den bruke Haiku») – Opus når ingen svar er oppe ennå.
            kort.Bestilt += (_, tale) => { if (_apen is EpostRad rad) _ = SporClaudeAsync(rad, tale, null, tale == null ? "opus" : ModellFor(rad)); };
            kort.BestiltModell += (_, modell) => { if (_apen is EpostRad rad) _ = SporClaudeAsync(rad, null, null, modell); };
            kort.Snakk += (_, _) => { if (_apen is EpostRad rad) _ = SnakkMedClaudeAsync(rad); };
            kort.AndreValg += (_, sett) =>
            {
                if (_apen is EpostRad rad)
                {
                    _claudeTale.TryGetValue(ClaudeNokkel(rad), out string? tale);
                    _claudeSvar.TryGetValue(ClaudeNokkel(rad), out ClaudeSvar? forrige);
                    _ = SporClaudeAsync(rad, tale, sett, forrige?.Modell ?? "opus");
                }
            };
            kort.Valgt += (_, e) => { if (_apen is EpostRad rad) _ = GjorClaudeValgAsync(rad, e.Valg, e.Sti); };
            kort.HintLagret += (_, hint) => { if (_apen is EpostRad rad) _ = LagreHintAsync(rad, hint, null); };
            kort.Avbrutt += (_, _) =>
            {
                _claudeArbeid?.Cancel();
                kort.VisStart();
            };
        }

        /// <summary>Leseren viser en ny e-post: svaret vi har for den, at Claude jobber med den, eller knappen.</summary>
        private void VisClaudeFor(EpostRad rad)
        {
            string n = ClaudeNokkel(rad);
            if (_claudeSvar.TryGetValue(n, out ClaudeSvar? svar))
            {
                Leseren.ClaudeKort.VisSvar(svar);
            }
            else if (_claudeVenterPa == n)
            {
                _claudeTale.TryGetValue(n, out string? tale);
                Leseren.ClaudeKort.VisVenter(tale);
            }
            else
            {
                Leseren.ClaudeKort.VisStart();
            }
        }

        /// <summary>Modellen til svaret Tor har oppe for e-posten (Opus, Sonnet eller Haiku), ellers Opus.</summary>
        private string ModellFor(EpostRad rad) =>
            _claudeSvar.TryGetValue(ClaudeNokkel(rad), out ClaudeSvar? svar) ? svar.Modell : "opus";

        private bool ErApen(string nokkel) => _apen is EpostRad r && ClaudeNokkel(r) == nokkel;

        /// <summary>Sender e-posten (og det Tor sa) til Claude og viser valgene.</summary>
        private async Task SporClaudeAsync(EpostRad rad, string? tale, IReadOnlyList<string>? unnta, string modell = "opus")
        {
            if (!Kontohenting.ErInnlogget)
            {
                Boble.Vis("Logg inn, så kan Claude hjelpe med e-posten", () => InnstillingerVindu.Vis(InnstillingerDel.Kontoer), 10, "Logg inn");
                return;
            }
            _claudeArbeid?.Cancel();
            using var avbryt = new CancellationTokenSource();
            _claudeArbeid = avbryt;
            string n = ClaudeNokkel(rad);
            _claudeVenterPa = n;
            _claudeTale[n] = tale;
            // Etter mikrofonen kan Tor ha byttet e-post: da skal ikke «Claude ser på det» stå på den nye
            if (ErApen(n))
            {
                Leseren.ClaudeKort.VisVenter(tale);
            }
            try
            {
                var epost = await EpostTilClaudeAsync(rad);
                epost["message_id"] = rad.Epost.MessageId;
                ClaudeSvar svar = await Kontohenting.Synk.HvaGjorViAsync(epost, tale, unnta, modell, avbryt.Token);
                _claudeSvar[n] = svar;
                if (ErApen(n))
                {
                    Leseren.ClaudeKort.VisSvar(svar);
                }
            }
            catch (OperationCanceledException)
            {
                // Avbrutt med knappen eller av et nytt klikk
            }
            catch (KontosynkException feil)
            {
                if (ErApen(n))
                {
                    Leseren.ClaudeKort.VisStart();
                }
                Feilbanner.Vis("Claude (brev-si)", feil.Kode > 0 ? "HTTP " + feil.Kode : feil.Type.ToString(), Feiltekst.Norsk(feil),
                    () => SporClaudeAsync(rad, tale, unnta, modell), feil);
            }
            catch (Exception feil)
            {
                if (ErApen(n))
                {
                    Leseren.ClaudeKort.VisStart();
                }
                Feilbanner.Vis("Claude (brev-si)", Feilbanner.Kode(feil), "Fikk ikke valg fra Claude: " + Feiltekst.Norsk(feil),
                    () => SporClaudeAsync(rad, tale, unnta, modell), feil);
            }
            finally
            {
                if (_claudeVenterPa == n)
                {
                    _claudeVenterPa = null;
                }
                if (ReferenceEquals(_claudeArbeid, avbryt))
                {
                    _claudeArbeid = null;
                }
            }
        }

        /// <summary>Mikrofonen i kortet: lytter, gjør talen om til tekst på PC-en og spør Claude med den.</summary>
        private async Task SnakkMedClaudeAsync(EpostRad rad)
        {
            if (_stemme != null)
            {
                _stemme.Cancel();
                return;
            }
            using var avbryt = new CancellationTokenSource();
            _stemme = avbryt;
            void Avbryt() => avbryt.Cancel();
            string? tale = null;
            try
            {
                if (!Stemme.ModellFinnes)
                {
                    Boble.Vis("Laster ned norsk tale (ca. 0,5 GB, bare første gang)", Avbryt, 600, "Avbryt");
                    await Stemme.LastNedModellAsync(p => DispatcherQueue.TryEnqueue(() =>
                        Boble.Vis("Laster ned norsk tale: " + p + " %", Avbryt, 600, "Avbryt")), avbryt.Token);
                }
                Boble.Vis("Lytter. Si hva du tenker om e-posten", Avbryt, 120, "Avbryt");
                byte[] lyd = await Stemme.TaOppAsync(avbryt.Token);
                if (lyd.Length == 0)
                {
                    Boble.Vis("Hørte ingenting. Prøv igjen og snakk litt nærmere.", null, 10);
                    return;
                }
                Boble.Vis("Gjør talen om til tekst", Avbryt, 120, "Avbryt");
                tale = await Stemme.GjenkjennAsync(lyd, avbryt.Token);
                Boble.Skjul();
                if (string.IsNullOrWhiteSpace(tale))
                {
                    Boble.Vis("Fikk ikke tak i hva du sa. Prøv igjen.", null, 6);
                    return;
                }
            }
            catch (OperationCanceledException)
            {
                Boble.Vis("Avbrutt", null, 3);
                return;
            }
            catch (Exception feil)
            {
                Boble.Skjul();
                Feilbanner.Vis("Stemme", Feilbanner.Kode(feil),
                    "Mikrofonen feilet: " + Feiltekst.Norsk(feil) + " (mikrofon, nedlasting eller talegjenkjenning).", () => SnakkMedClaudeAsync(rad), feil);
                return;
            }
            finally
            {
                _stemme = null;
            }
            await SporClaudeAsync(rad, tale, null, ModellFor(rad));
        }

        /// <summary>Gjør valget Tor klikket på, og lagrer veien han valgte (Claude lærer av den).</summary>
        private async Task GjorClaudeValgAsync(EpostRad rad, ClaudeValg valg, IReadOnlyList<string> sti)
        {
            string n = ClaudeNokkel(rad);
            _claudeSvar.TryGetValue(n, out ClaudeSvar? svar);
            // Dobbelttrykk: samme valg gjøres ikke én gang til mens det første går
            string gjores = (svar != null && !string.IsNullOrEmpty(svar.Id) ? svar.Id : n) + "\n" + valg.Tittel;
            if (!_claudeValgGjores.Add(gjores))
            {
                return;
            }
            if (svar != null && !string.IsNullOrEmpty(svar.Id))
            {
                _ = Stille(Kontohenting.Synk.HvaGjorViValgtAsync(svar.Id, sti, null), "lagre valget");
            }
            // Kortet er ett for hele leseren: «ferdig» skrives bare når det fortsatt er denne e-posten som er åpen
            void Ferdig(string hva)
            {
                if (ErApen(n))
                {
                    Leseren.ClaudeKort.VisFerdig(hva);
                }
            }
            try
            {
                switch (valg.Type)
                {
                    case ClaudeValgType.Utkast:
                        await SkrivSvarAsync(rad, valg.SvarAlle ? KladdType.SvarAlle : KladdType.Svar, valg.Tekst);
                        Ferdig("Utkastet er åpnet i skrivevinduet. Du sender selv.");
                        break;
                    case ClaudeValgType.Arkiver:
                        await FlyttAsync(rad, MoveKind.Archive);
                        break;
                    case ClaudeValgType.IMorgen:
                        await LagreHintAsync(rad, new[] { string.IsNullOrWhiteSpace(valg.Hint) ? valg.Tittel : valg.Hint! }, "Lagt klart til i morgen");
                        break;
                    case ClaudeValgType.Gjoremal:
                        {
                            string tittel = string.IsNullOrWhiteSpace(valg.GjoremalTittel) ? valg.Tittel : valg.GjoremalTittel!;
                            string tekst = (valg.GjoremalTekst ?? valg.Beskrivelse)
                                + (string.IsNullOrWhiteSpace(rad.Epost.MessageId) ? "" : "\n• Message-ID: " + rad.Epost.MessageId);
                            string id = await Kontohenting.Synk.LagGjoremalAsync(tittel, tekst);
                            Boble.Vis("Gjøremål laget: " + tittel, () => _ = SlettGjoremalAsync(id), 8);
                            Ferdig("Gjøremål laget: " + tittel);
                            break;
                        }
                    default:
                        Ferdig(valg.Tittel);
                        break;
                }
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Claude: " + valg.Tittel, Feilbanner.Kode(feil), "Valget kunne ikke gjøres: " + Feiltekst.Norsk(feil),
                    () => GjorClaudeValgAsync(rad, valg, sti), feil);
            }
            finally
            {
                _claudeValgGjores.Remove(gjores);
            }
        }

        /// <summary>Retningene til i morgen: lagres på svaret i brev_si, og morgenkjøringen bruker dem.</summary>
        private async Task LagreHintAsync(EpostRad rad, IReadOnlyList<string> hint, string? ferdigTekst)
        {
            if (!_claudeSvar.TryGetValue(ClaudeNokkel(rad), out ClaudeSvar? svar) || string.IsNullOrEmpty(svar.Id))
            {
                return;
            }
            try
            {
                await Kontohenting.Synk.HvaGjorViValgtAsync(svar.Id, null, hint);
                string tekst = ferdigTekst ?? (hint.Count == 1 ? "Lagret til i morgen: " + hint[0] : hint.Count + " retninger lagret til i morgen");
                if (ErApen(ClaudeNokkel(rad)))
                {
                    Leseren.ClaudeKort.VisFerdig(tekst);
                }
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Claude: lagre til i morgen", Feilbanner.Kode(feil), "Hintene ble ikke lagret: " + Feiltekst.Norsk(feil),
                    () => LagreHintAsync(rad, hint, ferdigTekst), feil);
            }
        }

        private static async Task Stille(Task t, string hva)
        {
            try
            {
                await t;
            }
            catch (Exception feil)
            {
                Logg.Feil("Claude: " + hva, feil);
            }
        }
    }
}
