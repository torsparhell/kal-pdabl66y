using System.Text.RegularExpressions;
using Budsjett.Win.Sider;

namespace Budsjett.Win
{
    /// <summary>
    /// Stemmen: teksten går til <see cref="Talekommando.Tolk"/> i motoren, med kategorien som er åpen som sammenheng. Er noe
    /// uklart, gjøres ingenting: da vises valgene, eller hva som ikke ble forstått.
    /// </summary>
    internal sealed partial class Hovedside
    {
        /// <summary>Det som ble sagt, så lenge kommandoen arbeider.</summary>
        private string? _hort;
        private bool _taleSvarte;

        /// <summary>Tar imot det som ble sagt. Kan også kalles med tekst (prøvemodus).</summary>
        public async Task TaleAsync(string tale)
        {
            LukkValg();
            tale = tale.Trim().TrimEnd('.', '!', '?', ' ');
            await UtforTaleAsync(tale, MedSammenheng(tale, Oeverst.Aapen?.Navn));
        }

        /// <summary>
        /// Står Tor i en kategori, kan den utelates: «fordel 500», «legg til 200», «flytt 200 fra kafé» (hit) og
        /// «flytt 200 til kafé» (herfra). Setninger som alt nevner kategorien, endres ikke.
        /// </summary>
        internal static string MedSammenheng(string tale, string? aapen)
        {
            if (aapen == null)
            {
                return tale;
            }
            const string belop = @"[\d\s.,]*\d(?:\s*(?:kroner|kr))?";
            if (Regex.Match(tale, "^(fordel|sett av|sett|legg til)\\s+(" + belop + ")(?:\\s+(?:her|hit))?$", RegexOptions.IgnoreCase) is { Success: true } f)
            {
                return f.Groups[1].Value + " " + f.Groups[2].Value + " til " + aapen;
            }
            if (Regex.Match(tale, "^flytt\\s+(" + belop + ")\\s+fra\\s+(.+?)(\\s+(?:hit|til denne))?$", RegexOptions.IgnoreCase) is { Success: true } hit
                && (hit.Groups[3].Success || !tale.Contains(" til ", StringComparison.OrdinalIgnoreCase)))
            {
                return "flytt " + hit.Groups[1].Value + " fra " + hit.Groups[2].Value + " til " + aapen;
            }
            if (Regex.Match(tale, "^flytt\\s+(" + belop + ")\\s+(?:herfra\\s+)?til\\s+(.+)$", RegexOptions.IgnoreCase) is { Success: true } bort)
            {
                return "flytt " + bort.Groups[1].Value + " fra " + aapen + " til " + bort.Groups[2].Value;
            }
            return tale;
        }

        private async Task UtforTaleAsync(string sagt, string setning)
        {
            Talekommando k = Talekommando.Tolk(setning, Lager);
            if (k.Handling == Talehandling.FlereTreff)
            {
                VisKandidater(sagt, setning, k);
                return;
            }
            if (k.Handling == Talehandling.Ukjent)
            {
                Svar(sagt, (k.Svar ?? "Jeg forsto ikke kommandoen.") + " Ingenting er endret.", 10);
                return;
            }
            _hort = sagt;
            _taleSvarte = false;
            int feilFor = Lager.FeilNr;
            bool hentetFra = Lager.Synker;
            try
            {
                if (!await k.UtforAsync(Lager))
                {
                    await UtforPaaSkjermenAsync(sagt, k);
                    return;
                }
            }
            finally
            {
                _hort = null;
            }
            if (_taleSvarte)
            {
                return; // bobla har alt Angre
            }
            if (Lager.FeilNr != feilFor)
            {
                Svar(sagt, k.Handling is Talehandling.HentFraBanken or Talehandling.Oppdater or Talehandling.VisManed
                    ? "tallene ble ikke hentet. Meldingen øverst sier hvorfor" : "det gikk ikke. Meldingen øverst sier hvorfor", 8);
                return;
            }
            if (!Lager.Innlogget)
            {
                Svar(sagt, k.Handling is Talehandling.VisManed ? "viser " + Lager.ManedNavn.ToLowerInvariant() + ", men du er ikke logget inn"
                    : k.Handling is Talehandling.HentFraBanken or Talehandling.Oppdater or Talehandling.FordelAutomatisk ? "det gikk ikke, for du er ikke logget inn"
                    : "det venter på PC-en til du logger inn igjen", 8);
                return;
            }
            switch (k.Handling)
            {
                case Talehandling.VisManed:
                    if (Oeverst.Rot == null && Oeverst is not KategoriSkjerm)
                    {
                        await GaaTilAsync("budsjett");
                    }
                    Svar(sagt, "viser " + Lager.ManedNavn.ToLowerInvariant());
                    break;
                case Talehandling.HentFraBanken:
                case Talehandling.Oppdater:
                    Svar(sagt, hentetFra && k.Handling == Talehandling.HentFraBanken ? "bankene hentes alt" : Lager.FrakobletTekst == null ? "tallene er hentet" : "du er uten nett, så tallene er ikke hentet");
                    break;
                case Talehandling.Angre:
                    Svar(sagt, "angret");
                    break;
                case Talehandling.Fordel when Lager.TallForManeden && k.Kategori is BudsjettKategori til && Lager.Oversikt?.Kategori(til.Id)?.Fordelt == k.Belop:
                    Svar(sagt, "beløpet var alt slik, så ingenting er endret");
                    break;
                default:
                    Svar(sagt, "det ble ikke gjort. Prøv igjen når tallene er hentet", 8);
                    break;
            }
        }

        private async Task UtforPaaSkjermenAsync(string sagt, Talekommando k)
        {
            switch (k.Handling)
            {
                case Talehandling.VisSide:
                    switch (k.Side)
                    {
                        case Taleside.TilGjennomgang: await GaaTilAsync("gjennomgang"); break;
                        case Taleside.Transaksjoner: await GaaTilAsync("alle"); break;
                        case Taleside.Plan: await GaaTilAsync("plan"); break;
                        case Taleside.Framover: await GaaTilAsync("budsjett"); AapneFramover(); break;
                        case Taleside.Inntekter: await GaaTilAsync("budsjett"); AapneInntekter(); break;
                        case Taleside.Innstillinger: AapneInnstillinger(); break;
                        default: await GaaTilAsync("budsjett"); break;
                    }
                    Svar(sagt, "viser " + Oeverst.Navn.ToLowerInvariant());
                    break;
                case Talehandling.VisKategori when k.Kategori is BudsjettKategori kat:
                    AapneKategori(kat.Id);
                    Svar(sagt, "viser " + kat.Navn);
                    break;
                case Talehandling.Sok:
                    await GaaTilAsync("alle");
                    (Oeverst as TransaksjonerSkjerm)?.Sok(k.Tekst ?? "");
                    Svar(sagt, "søker i alle transaksjoner");
                    break;
                case Talehandling.NyTransaksjon:
                    NyTransaksjon();
                    Svar(sagt, "ny transaksjon");
                    break;
                case Talehandling.GodtaAlle:
                    await GaaTilAsync("gjennomgang");
                    if (Oeverst is GjennomgangSkjerm g)
                    {
                        // Lista må være hentet, ellers er det ikke noe å godta
                        _hort = sagt;
                        int feilFor = Lager.FeilNr;
                        try
                        {
                            await g.GodtaAlleAsync();
                        }
                        finally
                        {
                            _hort = null;
                        }
                        if (!_taleSvarte)
                        {
                            Svar(sagt, Lager.FeilNr == feilFor ? "ingen forslag kan godtas uten kategori" : "forslagene ble ikke hentet. Meldingen øverst sier hvorfor");
                        }
                    }
                    break;
                case Talehandling.Angre:
                    Svar(sagt, "det er ikke noe å angre");
                    break;
                case Talehandling.Avbryt:
                    Boble.Skjul();
                    break;
                default:
                    Svar(sagt, "Jeg forsto ikke kommandoen. Ingenting er endret.", 10);
                    break;
            }
        }

        private void Svar(string sagt, string svar, int sekunder = 5) => Boble.Vis("Hørte «" + sagt + "» · " + svar, null, sekunder);

        // ---- Flere som passer ----

        /// <summary>Kategoriene som passer, som knapper over bobla. Ingenting er gjort før Tor velger.</summary>
        private void VisKandidater(string sagt, string setning, Talekommando k)
        {
            Boble.Skjul();
            var rad = Ui.Flyt(k.Kandidater.Select(v => (UIElement)Ui.Knapp(v.Navn, () =>
            {
                LukkValg();
                Lager.Kjor(() => VelgKandidatAsync(sagt, setning, k, v));
            })).Append(Ui.Lenkeknapp("Avbryt", LukkValg)).ToArray());
            _valgpanel.Child = new Border
            {
                Background = Ui.Pensel(0x2C2C2E),
                BorderBrush = Ui.Pensel(0x4A4A4D),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(8),
                Padding = new Thickness(16, 12, 16, 14),
                MaxWidth = 640,
                Child = Ui.Stabel(10, Ui.Tekst("Hørte «" + sagt + "»"), Ui.Tekst(k.Svar, 13, Ui.Topptekst), rad),
            };
            _valgpanel.Visibility = Visibility.Visible;
            Animasjon.TonInn(_valgpanel);
        }

        private void LukkValg()
        {
            _valgpanel.Visibility = Visibility.Collapsed;
            _valgpanel.Child = null;
        }

        /// <summary>Setningen tolkes på nytt med hele navnet Tor valgte, så beløp og retning er de han sa.</summary>
        private async Task VelgKandidatAsync(string sagt, string setning, Talekommando k, BudsjettKategori valgt)
        {
            string navn = k.Tekst ?? "";
            for (int i = setning.IndexOf(navn, StringComparison.OrdinalIgnoreCase); navn.Length > 0 && i >= 0; i = setning.IndexOf(navn, i + 1, StringComparison.OrdinalIgnoreCase))
            {
                string ny = setning[..i] + valgt.Navn + setning[(i + navn.Length)..];
                Talekommando t = Talekommando.Tolk(ny, Lager);
                bool treff = t.Kategori?.Id == valgt.Id || t.Fra?.Id == valgt.Id;
                if (treff || (t.Handling == Talehandling.FlereTreff && t.Tekst != k.Tekst && t.Tekst != valgt.Navn))
                {
                    await UtforTaleAsync(sagt, ny);
                    return;
                }
            }
            Svar(sagt, "kategoriene heter det samme. Åpne den du mener, og gjør det der. Ingenting er endret.", 10);
        }
    }
}
