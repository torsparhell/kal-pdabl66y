using System;
using System.ComponentModel;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Dispatching;
using Velopack;
using Velopack.Sources;

namespace Felles.App
{
    /// <summary>Det oppdateringsknappen trenger å vite.</summary>
    public enum OppdateringsTilstand
    {
        /// <summary>Ingenting å vise (ingen ny versjon, eller den sjekkes/lastes ned i det stille).</summary>
        Ingen,

        /// <summary>Ser etter eller laster ned en ny versjon fordi Tor trykket «Se etter ny versjon».</summary>
        Ser,

        /// <summary>Tor trykket, og han har den nyeste. Står et par sekunder, så tilbake til <see cref="Ingen"/>.</summary>
        Nyeste,

        /// <summary>Tor trykket, men sjekken feilet (uten nett o.l.). Står et par sekunder, så tilbake til <see cref="Ingen"/>.</summary>
        Feilet,

        /// <summary>En ny versjon er lastet ned. Knappen «Start på nytt for å oppgradere» vises.</summary>
        KlarTilOmstart,

        /// <summary>Knappen er trykket. Oppdateringen legges inn og appen starter på nytt.</summary>
        Oppgraderer,
    }

    /// <summary>
    /// Oppdatering som i Chrome (Velopack):
    ///  – sjekker kort tid etter oppstart, så hvert 30. minutt, og når vinduet hentes fram etter over 30 minutter,
    ///  – laster ned i det stille, uten noe på skjermen,
    ///  – sier fra gjennom <see cref="Tilstand"/> når en ny versjon ligger klar,
    ///  – <see cref="StartPaaNyttOgOppgrader"/> legger den inn og starter appen på nytt,
    ///  – lukkes appen med en ferdig nedlastet versjon, legges den inn i det stille etter lukking,
    ///  – ligger den der fortsatt ved neste oppstart (appen ble stoppet), kommer knappen med en gang, også uten nett.
    /// Kjører appen fra en byggemappe (ikke installert), gjør tjenesten ingenting. Feil logges, vises aldri.
    ///
    /// Knappen (OppdateringsKnapp) lytter bare på
    /// <see cref="PropertyChanged"/>, som alltid sendes på vindustråden.
    /// </summary>
    public sealed class UpdateService : INotifyPropertyChanged
    {
        /// <summary>
        /// Fast GitHub-release per app. Der ligger releases.win.json og pakkene som vanlige filer.
        /// (Repoet har releaser for andre apper også, så «siste release» kan ikke brukes.)
        /// </summary>
        public static string Kilde => "https://github.com/torsparhell/kal-pdabl66y/releases/download/" + AppOppsett.Felles.Release + "/";

        private static readonly TimeSpan ForsteSjekk = TimeSpan.FromSeconds(15);
        private static readonly TimeSpan Mellomrom = TimeSpan.FromMinutes(30);

        public static UpdateService Felles { get; } = new UpdateService();

        /// <summary>Appen startes med dette etter en oppdatering i systemkurven, og blir da liggende skjult.</summary>
        public const string IKurvenArgument = "--i-kurven";

        private readonly SemaphoreSlim _enOmGangen = new SemaphoreSlim(1, 1);
        private readonly object _laas = new object();

        private UpdateManager? _velopack;
        private DispatcherQueue? _vindustraad;
        private Timer? _klokke;
        private VelopackAsset? _nedlastet;
        private DateTime _sistSjekket = DateTime.MinValue;
        private OppdateringsTilstand _tilstand = OppdateringsTilstand.Ingen;
        private bool _startet;
        private bool _leggesInn;

        private UpdateService()
        {
        }

        public event PropertyChangedEventHandler? PropertyChanged;

        public OppdateringsTilstand Tilstand => _tilstand;

        /// <summary>Versjonen som ligger klar, for eksempel «0.1.42». Tom når ingen er lastet ned.</summary>
        public string NyVersjon => _nedlastet?.Version?.ToString() ?? "";

        /// <summary>Sann når appen er installert med installasjonsprogrammet (og derfor kan oppdatere seg).</summary>
        public bool ErInstallert => _velopack != null;

        /// <summary>Versjonen som kjører, for eksempel «0.1.42».</summary>
        public string DenneVersjonen
        {
            get
            {
                try
                {
                    string? installert = _velopack?.CurrentVersion?.ToString();
                    if (!string.IsNullOrEmpty(installert))
                    {
                        return installert;
                    }
                }
                catch
                {
                    // Faller tilbake til versjonen i programfila.
                }

                System.Version? v = System.Reflection.Assembly.GetEntryAssembly()?.GetName().Version;
                return v == null ? "0.1.0" : v.Major + "." + v.Minor + "." + v.Build;
            }
        }

        /// <summary>Kalles én gang når hovedvinduet er laget, fra vindustråden.</summary>
        public void Start(DispatcherQueue vindustraad)
        {
            if (_startet)
            {
                return;
            }
            _startet = true;
            _vindustraad = vindustraad;

            try
            {
                var velopack = new UpdateManager(new SimpleWebSource(Kilde));
                if (!velopack.IsInstalled)
                {
                    return; // Kjøres fra en byggemappe: ingen oppdatering, ingen logg, ingen feil.
                }
                _velopack = velopack;
                // Den grå «Se etter ny versjon» vises først når vi vet at appen er installert
                PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(ErInstallert)));
                // Lastet ned forrige gang, men ikke lagt inn: klar med en gang, uten å vente på nettet
                if (velopack.UpdatePendingRestart is VelopackAsset venter)
                {
                    _nedlastet = venter;
                    SettTilstand(OppdateringsTilstand.KlarTilOmstart);
                }
                Logg.Info(AppOppsett.Felles.Navn + " " + DenneVersjonen + " startet. Ser etter nye versjoner hvert " + (int)Mellomrom.TotalMinutes + ". minutt.");
            }
            catch (Exception feil)
            {
                Logg.Feil("Oppstart av oppdatering", feil);
                return;
            }

            _klokke = new Timer(tilstand => { _ = SjekkAsync(); OppgraderHvisIKurven(); }, null, ForsteSjekk, Mellomrom);
        }

        /// <summary>
        /// Den grå knappen «Se etter ny versjon» (Tor 16.12.2026): ser etter med en gang, laster ned hvis det finnes
        /// noe, og blir blå når den er klar. Finnes ingenting nyere, står «Du har den nyeste» et par sekunder.
        /// </summary>
        public async void SeEtterNaa()
        {
            if (_velopack == null || _tilstand != OppdateringsTilstand.Ingen)
            {
                return;
            }
            SettTilstand(OppdateringsTilstand.Ser);
            bool sjekket = await SjekkAsync(vent: true);
            if (_tilstand == OppdateringsTilstand.Ser)
            {
                // Feilet sjekken, vet vi ikke om han har den nyeste – si det som det er
                OppdateringsTilstand svar = sjekket ? OppdateringsTilstand.Nyeste : OppdateringsTilstand.Feilet;
                SettTilstand(svar);
                await Task.Delay(3000);
                if (_tilstand == svar)
                {
                    SettTilstand(OppdateringsTilstand.Ingen);
                }
            }
        }

        /// <summary>Kalles når vinduet hentes fram. Sjekker hvis det er over 30 minutter siden sist.</summary>
        public void VinduetBleAktivt()
        {
            if (_velopack == null)
            {
                return;
            }
            if (DateTime.UtcNow - _sistSjekket > Mellomrom)
            {
                _ = SjekkAsync();
            }
        }

        /// <summary>
        /// Ligger appen skjult i systemkurven (Tor 19.12.2026: «da arbeider jeg jo åpenbart ikke med den»), legges en
        /// nedlastet versjon inn med en gang, og appen starter igjen skjult i kurven. Kalles når en versjon er klar
        /// og når hovedvinduet skjules. Gjør ingenting når vinduet vises eller et annet av appens vinduer står åpent.
        /// </summary>
        public void OppgraderHvisIKurven()
        {
            void Prov()
            {
                try
                {
                    if (_tilstand == OppdateringsTilstand.KlarTilOmstart && Appvert.LiggerIKurven)
                    {
                        Logg.Info("Appen ligger i systemkurven. Oppgraderer og starter igjen i kurven.");
                        StartPaaNyttOgOppgrader(iKurven: true);
                    }
                }
                catch (Exception feil)
                {
                    Logg.Feil("Oppgradering i systemkurven", feil);
                }
            }

            DispatcherQueue? traad = _vindustraad;
            if (traad == null || traad.HasThreadAccess)
            {
                Prov();
            }
            else
            {
                traad.TryEnqueue(Prov);
            }
        }

        /// <summary>Bare prøveappen: viser knappen slik den ser ut, uten at noe er lastet ned.</summary>
        internal void VisIProve(OppdateringsTilstand tilstand) => SettTilstand(tilstand);

        /// <summary>Knappen: legg inn den nedlastede versjonen og start appen på nytt. Ingen spørsmål.</summary>
        public void StartPaaNyttOgOppgrader() => StartPaaNyttOgOppgrader(iKurven: false);

        private async void StartPaaNyttOgOppgrader(bool iKurven)
        {
            UpdateManager? velopack = _velopack;
            VelopackAsset? nedlastet = _nedlastet;
            if (velopack == null || nedlastet == null || _tilstand != OppdateringsTilstand.KlarTilOmstart)
            {
                return;
            }

            lock (_laas)
            {
                if (_leggesInn)
                {
                    return;
                }
                _leggesInn = true;
            }

            SettTilstand(OppdateringsTilstand.Oppgraderer);
            try
            {
                // Et øyeblikk, så knappen rekker å vise at den jobber.
                await Task.Delay(400);
                Logg.Info("Starter på nytt for å oppgradere til " + nedlastet.Version + " (stille).");
                // Stille (Tor 16.12.2026): ingen installasjonsvindu, ingen lyd, ingen hvit fremdriftslinje.
                // Velopack venter til appen er lukket, legger inn den nye versjonen og starter den igjen.
                string[]? argumenter = iKurven ? new[] { IKurvenArgument } : null;
                await Task.Run(() => velopack.WaitExitThenApplyUpdates(nedlastet, silent: true, restart: true, restartArgs: argumenter));
                // Lukker hovedvinduet som vanlig (kladder og vinduer lagres); AppenLukkes gjør ingenting mer nå
                Appvert.Avslutt();
            }
            catch (Exception feil)
            {
                Logg.Feil("Oppgradering med omstart", feil);
                lock (_laas)
                {
                    _leggesInn = false;
                }
                SettTilstand(OppdateringsTilstand.KlarTilOmstart);
            }
        }

        /// <summary>
        /// Kalles når hovedvinduet lukkes. Ligger en ny versjon klar, legges den inn i det stille rett etter
        /// at appen er avsluttet – uten å starte appen igjen. Neste gang appen åpnes, er det den nye versjonen.
        /// </summary>
        public void AppenLukkes()
        {
            try
            {
                _klokke?.Dispose();
                _klokke = null;

                UpdateManager? velopack = _velopack;
                VelopackAsset? nedlastet = _nedlastet;
                if (velopack == null || nedlastet == null)
                {
                    return;
                }

                lock (_laas)
                {
                    if (_leggesInn)
                    {
                        return;
                    }
                    _leggesInn = true;
                }

                Logg.Info("Appen lukkes. Legger inn " + nedlastet.Version + " i det stille.");
                velopack.WaitExitThenApplyUpdates(nedlastet, silent: true, restart: false);
            }
            catch (Exception feil)
            {
                // Da kommer knappen ved neste oppstart i stedet.
                Logg.Feil("Oppgradering ved lukking", feil);
            }
        }

        /// <summary>Sann når sjekken gikk gjennom (også når det ikke fantes noe nytt), usann når den feilet.</summary>
        private async Task<bool> SjekkAsync(bool vent = false)
        {
            UpdateManager? velopack = _velopack;
            if (velopack == null || _leggesInn)
            {
                return true;
            }
            // Trykket Tor på knappen mens en automatisk sjekk går, venter han på den i stedet
            if (!await _enOmGangen.WaitAsync(vent ? Timeout.Infinite : 0).ConfigureAwait(false))
            {
                return true; // En sjekk eller nedlasting går allerede.
            }

            try
            {
                _sistSjekket = DateTime.UtcNow;

                UpdateInfo? funn = await Task.Run(() => velopack.CheckForUpdatesAsync()).ConfigureAwait(false);
                if (funn == null)
                {
                    // Ingenting nyere på nett. Ligger det en nedlastet versjon fra forrige gang, er den klar.
                    VelopackAsset? venter = velopack.UpdatePendingRestart;
                    if (venter != null)
                    {
                        MeldKlar(venter);
                    }
                    return true;
                }

                VelopackAsset maal = funn.TargetFullRelease;
                string maalVersjon = maal.Version?.ToString() ?? "";

                if (_nedlastet != null && (_nedlastet.Version?.ToString() ?? "") == maalVersjon)
                {
                    return true; // Denne er alt lastet ned og meldt.
                }

                VelopackAsset? alt = velopack.UpdatePendingRestart;
                if (alt == null || (alt.Version?.ToString() ?? "") != maalVersjon)
                {
                    Logg.Info("Ny versjon " + maalVersjon + " funnet. Laster ned.");
                    await Task.Run(() => velopack.DownloadUpdatesAsync(funn)).ConfigureAwait(false);
                }

                Logg.Info("Versjon " + maalVersjon + " er lastet ned og klar.");
                MeldKlar(maal);
                return true;
            }
            catch (Exception feil)
            {
                // Uten nett, GitHub nede, full disk og lignende: prøv igjen ved neste sjekk.
                Logg.Feil("Sjekk etter ny versjon", feil);
                return false;
            }
            finally
            {
                _enOmGangen.Release();
            }
        }

        private void MeldKlar(VelopackAsset versjon)
        {
            _nedlastet = versjon;
            if (_tilstand is OppdateringsTilstand.Ingen or OppdateringsTilstand.Ser or OppdateringsTilstand.Nyeste or OppdateringsTilstand.Feilet)
            {
                SettTilstand(OppdateringsTilstand.KlarTilOmstart);
            }
            OppgraderHvisIKurven();
        }

        private void SettTilstand(OppdateringsTilstand ny)
        {
            void Sett()
            {
                if (_tilstand == ny)
                {
                    return;
                }
                _tilstand = ny;
                PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(Tilstand)));
                PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(NyVersjon)));
            }

            DispatcherQueue? traad = _vindustraad;
            if (traad == null || traad.HasThreadAccess)
            {
                Sett();
            }
            else if (!traad.TryEnqueue(() => Sett()))
            {
                Sett();
            }
        }
    }
}
