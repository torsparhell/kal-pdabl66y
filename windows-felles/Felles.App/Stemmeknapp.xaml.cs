using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;
using Felles.Core;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace Felles.App
{
    /// <summary>
    /// Stemmeknappen fra Brev: trykk (eller Ctrl+M → <see cref="TrykkAsync"/>) og snakk. Talen blir tekst på PC-en, og
    /// <see cref="Kommandoer"/> gjør kommandoen eller sender teksten til fritekst. <see cref="Boble"/> viser hva som skjer,
    /// med Avbryt. Trykk igjen mens den lytter = ferdig å snakke; mens den arbeider = avbryt.
    /// </summary>
    public sealed partial class Stemmeknapp : UserControl
    {
        private CancellationTokenSource? _avbryt;
        private CancellationTokenSource? _stopp;

        public Stemmeknapp()
        {
            InitializeComponent();
            ToolTipService.SetToolTip(Knapp, AppOppsett.Felles.Mikrofontekst);
        }

        /// <summary>Bobla nederst i vinduet. Må settes.</summary>
        public AngreBoble? Boble { get; set; }

        /// <summary>Det som kan sies. Må settes.</summary>
        public Talekommandoer? Kommandoer { get; set; }

        /// <summary>Åpner appens innstillinger for stemme (<see cref="Stemmepanel"/>). Uten den vises ikke punktet i menyen.</summary>
        public Action? AapneInnstillinger { get; set; }

        /// <summary>Det som ble sagt, før det tolkes (til visning).</summary>
        public event Action<string>? Hort;

        public bool Arbeider => _avbryt != null;

        private async void Knapp_Click(object sender, RoutedEventArgs e) => await TrykkAsync();

        private void Meny_Opening(object sender, object e) => Stemmemeny.Fyll((MenuFlyout)sender, AapneInnstillinger);

        /// <summary>Samme som et trykk på knappen. Kaster ikke: feil vises i feilbanneret.</summary>
        public async Task TrykkAsync()
        {
            if (_avbryt != null)
            {
                if (_stopp is { IsCancellationRequested: false })
                {
                    _stopp.Cancel();
                }
                else
                {
                    _avbryt.Cancel();
                }
                return;
            }
            AngreBoble boble = Boble ?? throw new InvalidOperationException("Stemmeknapp.Boble er ikke satt.");
            Talekommandoer kommandoer = Kommandoer ?? throw new InvalidOperationException("Stemmeknapp.Kommandoer er ikke satt.");

            using var avbryt = new CancellationTokenSource();
            _avbryt = avbryt;
            void Avbryt() => avbryt.Cancel();
            string tale;
            try
            {
                if (!Stemme.Modell.Finnes)
                {
                    bool laster = true;
                    boble.Vis("Laster ned norsk tale (ca. 0,5 GB, bare første gang)", Avbryt, 3600, "Avbryt");
                    await Stemme.Modell.LastNedAsync(p => DispatcherQueue.TryEnqueue(() =>
                    {
                        // Et tall som kommer etter at det er avbrutt eller ferdig, skal ikke hente bobla fram igjen
                        if (laster && !avbryt.IsCancellationRequested)
                        {
                            boble.Vis("Laster ned norsk tale: " + p + " %", Avbryt, 3600, "Avbryt");
                        }
                    }), avbryt.Token);
                    laster = false;
                }

                byte[] lyd;
                using (var stopp = new CancellationTokenSource())
                {
                    _stopp = stopp;
                    boble.Vis("Lytter. Snakk, så stopper " + AppOppsett.Felles.Navn + " når du tar en pause", Avbryt, 120, "Avbryt");
                    lyd = await Stemme.TaOppAsync(avbryt.Token, stopp.Token);
                    if (lyd.Length == 0 && !stopp.IsCancellationRequested)
                    {
                        // Lagres i app_feil, så Claude ser hver mikrofon og hvilket nivå den ga
                        Feillogg.Send("Stemme: hørte ingenting", "Ingen mikrofon ga lyd",
                            new Dictionary<string, string> { ["mikrofoner"] = Stemme.AlleMikrofoner, ["standard"] = Stemme.Standardmikrofon() });
                    }
                }
                _stopp = null; // opptaket er ferdig: neste trykk avbryter
                if (lyd.Length == 0)
                {
                    boble.Vis("Hørte ingenting fra mikrofonen. Prøv igjen og snakk litt nærmere.", null, 12);
                    return;
                }

                Stemmemeny.Arbeider(Knapp, true);
                boble.Vis("Gjør talen om til tekst", Avbryt, 120, "Avbryt");
                tale = await Stemme.GjenkjennAsync(lyd, avbryt.Token);
                avbryt.Token.ThrowIfCancellationRequested();
                if (string.IsNullOrWhiteSpace(tale))
                {
                    boble.Vis("Fikk ikke tak i hva du sa. Prøv igjen.", null, 6);
                    return;
                }
                boble.Skjul();
            }
            catch (OperationCanceledException)
            {
                boble.Vis("Avbrutt", null, 3);
                return;
            }
            catch (Exception feil)
            {
                boble.Skjul();
                Feilbanner.Vis("Stemme", feil, TrykkAsync);
                return;
            }
            finally
            {
                _stopp = null;
                _avbryt = null;
                Stemmemeny.Arbeider(Knapp, false);
            }
            Hort?.Invoke(tale);
            await UtforAsync(kommandoer, tale);
        }

        /// <summary>Gjør det som ble sagt. Feiler det, prøver «Prøv igjen» med samme tale – Tor skal ikke måtte si det om igjen.</summary>
        private async Task UtforAsync(Talekommandoer kommandoer, string tale)
        {
            Stemmemeny.Arbeider(Knapp, true);
            bool gikk = false;
            try
            {
                await kommandoer.UtforAsync(tale);
                gikk = true;
            }
            catch (OperationCanceledException)
            {
                // Handlingen ble avbrutt
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Stemme: «" + tale + "»", feil, () => UtforAsync(kommandoer, tale));
            }
            // Har Tor begynt å snakke igjen imens, eier det nye opptaket knappen
            if (_avbryt == null)
            {
                Stemmemeny.Arbeider(Knapp, false);
                if (gikk)
                {
                    Stemmemeny.Ferdig(Knapp);
                }
            }
        }
    }
}
