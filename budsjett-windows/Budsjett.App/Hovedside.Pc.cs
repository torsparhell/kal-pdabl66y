using Budsjett.Win.Sider;

namespace Budsjett.Win
{
    /// <summary>Budsjettet på PC-en: låsen over vinduet, opplåsingen med iPhone og linja om når tallene er hentet.</summary>
    internal sealed partial class Hovedside
    {
        private const string PcSted = "Budsjett på PC-en";

        private Laasskjerm? _laas;
        private bool _pcSvart;
        private bool _laaserOpp;
        private string _hentetSist = "";

        /// <summary>Null i prøvemodus.</summary>
        public PcKlient? Pc { get; }

        private bool TrengerLaas => Pc != null && Lager.Innlogget && (Pc.IBruk ? !Pc.Apen : Pc.Adresse.Length == 0 || !_pcSvart);

        private void StartPc()
        {
            if (Pc == null)
            {
                return;
            }
            Pc.ApenEndret += () => Appvert.PaaVinduet("Låsen", () =>
            {
                VisLaas();
                Oeverst.Oppfrisk();
            });
            Pc.TattIBruk += () => Appvert.PaaVinduet("Låsen", VisLaas);
            var klokke = DispatcherQueue.CreateTimer();
            klokke.Interval = TimeSpan.FromSeconds(30);
            klokke.Tick += (_, _) => Appvert.Vern("Låsen", () =>
            {
                // Tegner bare på nytt når teksten faktisk er en annen, så ingen mister det de skriver
                if (!Pc.LaasHvisUbrukt() && Pc.IBruk && _hentetSist.Length > 0 && HentetLinje().Tekst != _hentetSist)
                {
                    _hentetSist = HentetLinje().Tekst;
                    Oeverst.Oppfrisk();
                }
            });
            klokke.Start();
            VisLaas();
        }

        private void VisLaas()
        {
            if (TrengerLaas)
            {
                if (_laas == null)
                {
                    _laas = new Laasskjerm(Pc!, LaasOppAsync, LaasOppMedKodeAsync, KobleTilAsync);
                    Microsoft.UI.Xaml.Controls.Canvas.SetZIndex(_laas, 10);
                    _plass.Children.Add(_laas);
                    Boble.Skjul();
                    VisOeverst(framover: false);
                }
                _laas.Oppdater();
            }
            else if (_laas != null)
            {
                _plass.Children.Remove(_laas);
                _laas = null;
                Feilbanner.Skjul(PcSted);
                VisOeverst(framover: false);
            }
        }

        /// <summary>Ved oppstart, og når vinduet kommer fram: er PC-en der, og er den fortsatt åpen for oss?</summary>
        public async Task SporPcAsync()
        {
            if (Pc == null || Pc.Adresse.Length == 0 || !Lager.Innlogget)
            {
                return;
            }
            try
            {
                if (!Pc.LaasHvisUbrukt() && Pc.Apen)
                {
                    await Pc.SjekkAsync();
                }
                await Pc.StatusAsync();
                _pcSvart = true;
                Feilbanner.Skjul(PcSted);
                VisLaas();
                Oeverst.Oppfrisk();
            }
            catch (PcFeil f)
            {
                PcFeilet(f, SporPcAsync);
                _laas?.UtenKontakt();
            }
        }

        private void PcFeilet(PcFeil f, Func<Task> igjen) => Feilbanner.Vis(PcSted, f.Kode, f.Message, igjen, f);

        /// <summary>Windows viser QR-koden, Tor skanner med iPhone, og så hentes tallene.</summary>
        private async Task LaasOppAsync()
        {
            if (Pc == null || _laaserOpp)
            {
                return;
            }
            _laaserOpp = true;
            _laas?.Venter(true);
            Feilbanner.Skjul(PcSted);
            try
            {
                await Pc.LaasOppAsync(new PasskeyNokkel(() => Appvert.Vindushandtak, Pc));
                await HentAltAsync();
            }
            catch (OperationCanceledException)
            {
            }
            catch (PcFeil f)
            {
                PcFeilet(f, LaasOppAsync);
                if (f.Kode.EndsWith("ingen kontakt", StringComparison.Ordinal))
                {
                    _laas?.UtenKontakt();
                }
            }
            catch (Exception e)
            {
                Feilbanner.Vis(PcSted, e.GetType().Name + " · " + PasskeyNokkel.Utgave(0), "Passkeyen kunne ikke brukes. Bruk reservekoden.", LaasOppAsync, e);
            }
            finally
            {
                _laaserOpp = false;
                _laas?.Venter(false);
            }
        }

        private async Task<string?> LaasOppMedKodeAsync(string kode)
        {
            try
            {
                await Pc!.LaasOppMedKodeAsync(kode);
            }
            catch (PcFeil f)
            {
                return f.Message;
            }
            Lager.Kjor(HentAltAsync);
            return null;
        }

        private async Task<string?> KobleTilAsync(string adresse)
        {
            if (!Pc!.SettAdresse(adresse) || Pc.Adresse.Length == 0)
            {
                return "Adressen må slutte på ts.net";
            }
            _pcSvart = false;
            try
            {
                PcStatus s = await Pc.StatusAsync();
                if (!s.Finnes)
                {
                    return "Budsjettet er ikke satt opp på PC-en. Gjør det fra iPhone først.";
                }
                _pcSvart = true;
                Feilbanner.Skjul(PcSted);
            }
            catch (PcFeil f)
            {
                PcFeilet(f, async () => await KobleTilAsync(adresse));
                return f.Message;
            }
            Appvert.PaaVinduet("Låsen", VisLaas);
            return null;
        }

        private async Task HentAltAsync()
        {
            Lager.LukkFeil();
            await Lager.LastAsync();
            await _meny.LastAsync();
            await Lager.SynkAsync();
            try
            {
                await Pc!.StatusAsync();
            }
            catch (PcFeil f)
            {
                PcFeilet(f, HentAltAsync);
            }
            Oeverst.Oppfrisk();
        }

        /// <summary>«Hentet i dag kl. 14:10», oransje når tallene er over 6 timer gamle.</summary>
        private (string Tekst, bool Gammel) HentetLinje() =>
            Lager.Synker ? ("Henter fra banken", false) : PcTekst.Hentet(Pc?.SistHentet, Lager.Naa);
    }
}
