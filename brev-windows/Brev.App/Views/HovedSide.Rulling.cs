using System;
using System.Collections.Generic;
using System.Linq;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Point = Windows.Foundation.Point;

namespace Brev.Win.Views
{
    /// <summary>
    /// Hovedsiden: hvor i lista du er (Tor 13.12.2026: «aldri aldri aldri bytt hvor på en side jeg ser når appen
    /// åpner»). Ny e-post, henting og at vinduet får fokus igjen flytter aldri lista – e-posten øverst blir stående
    /// (ItemsStackPanel med KeepItemsInView i HovedSide.xaml). Hver postkasse husker sin plass, og ved omstart
    /// åpnes Innboks (Tor 22.12.2026) rullet til samme e-post.
    /// </summary>
    public sealed partial class HovedSide
    {
        private readonly Dictionary<Postkasse, string> _toppPerPostkasse = new Dictionary<Postkasse, string>();
        private DispatcherQueueTimer? _rulleKlokke;
        private ScrollViewer? _rulleflate;

        private void SettOppRulling()
        {
            _rulleKlokke = DispatcherQueue.CreateTimer();
            _rulleKlokke.Interval = TimeSpan.FromSeconds(1);
            _rulleKlokke.IsRepeating = false;
            _rulleKlokke.Tick += (_, _) =>
            {
                _rulleKlokke.Stop();
                LagreRulling();
            };

            Liste.Loaded += (_, _) =>
            {
                if (_rulleflate != null)
                {
                    return;
                }
                _rulleflate = FinnBarn<ScrollViewer>(Liste);
                if (_rulleflate != null)
                {
                    _rulleflate.ViewChanged += (_, e) =>
                    {
                        if (!e.IsIntermediate)
                        {
                            HuskTopp();
                        }
                    };
                }
            };
            Loaded += (_, _) => KobleTilVinduet();
        }

        /// <summary>Når hovedvinduet lukkes: plassen i lista lagres, og skrive- og e-postvinduene lukkes (kladdene er lagret).</summary>
        private void KobleTilVinduet()
        {
            if (_koblet || XamlRoot == null)
            {
                return;
            }
            _koblet = true;
            try
            {
                AppWindow vindu = AppWindow.GetFromWindowId(XamlRoot.ContentIslandEnvironment.AppWindowId);
                vindu.Closing += (_, _) =>
                {
                    HuskTopp();
                    LagreRulling();
                    // X skjuler bare Brev i kurven (Tor 19.12.2026): da skal skrive- og e-postvinduene stå.
                    // De lukkes bare når Brev avslutter helt (gjennomgang 21.12.2026).
                    if (Systemkurv.Avslutter)
                    {
                        Skrivevindu.LukkAlle();
                        Lesevindu.LukkAlle();
                        PdfVindu.LukkAlle();
                    }
                    else
                    {
                        TilInnboks();
                    }
                };
            }
            catch (Exception feil)
            {
                Logg.Feil("Koble til hovedvinduet", feil);
            }
        }

        private bool _koblet;

        /// <summary>
        /// Ved oppstart: alltid Innboks (Tor 22.12.2026: «Brev skal alltid åpne i Innboks»), rullet dit den sto sist.
        /// </summary>
        private void GjenopprettPostkasse()
        {
            if (Equals(Innstillinger.Felles.SistePostkasse, Postkasse.SamletInnboks) && Innstillinger.Felles.SisteToppId is string topp)
            {
                _toppPerPostkasse[Postkasse.SamletInnboks] = topp;
            }
        }

        /// <summary>
        /// X skjuler Brev i kurven. Neste gang den hentes fram, er det som å åpne Brev: i Innboks.
        /// Sto du alt i Innboks, blir alt stående, også en åpen e-post.
        /// </summary>
        private void TilInnboks()
        {
            if (_postkasse == Postkasse.SamletInnboks)
            {
                return;
            }
            if (_leserApen)
            {
                LukkLeser();
            }
            GaaTil(Postkasse.SamletInnboks);
        }

        /// <summary>Etter at lista er fylt: rull til e-posten som sto øverst sist (én gang per postkasse).</summary>
        private void RullTilHusketTopp()
        {
            if (!_maaRulle)
            {
                return;
            }
            bool ferdig = _postkasse.ErFraInnboksen ? _forsteHentingFerdig : !_postkasseHenter;
            if (!_toppPerPostkasse.TryGetValue(_postkasse, out string? id))
            {
                if (ferdig || _liste.Antall > 0)
                {
                    _maaRulle = false;
                }
                return;
            }
            EpostRad? rad = RadMed(id);
            if (rad == null)
            {
                if (ferdig)
                {
                    _maaRulle = false; // E-posten er borte (arkivert et annet sted) – lista står der den står
                }
                return;
            }
            _maaRulle = false;
            try
            {
                Liste.ScrollIntoView(rad, ScrollIntoViewAlignment.Leading);
            }
            catch (Exception feil)
            {
                Logg.Feil("Rulle til e-posten fra sist", feil);
            }
        }

        /// <summary>Postkassen er byttet: lista skal rulles til den plassen postkassen hadde (når e-posten finnes).</summary>
        private bool _maaRulle = true;

        private void PostkasseByttet()
        {
            _maaRulle = true;
            if (!_toppPerPostkasse.ContainsKey(_postkasse))
            {
                _rulleflate?.ChangeView(null, 0, null, true); // Ny postkasse: øverst
            }
            _rulleKlokke?.Stop();
            _rulleKlokke?.Start();
        }

        /// <summary>Husker e-posten øverst i lista (den første raden som synes).</summary>
        private void HuskTopp()
        {
            if (SokLinje.Visibility == Visibility.Visible)
            {
                return; // Lista viser søketreff – plassen i postkassen skal stå som den var
            }
            string? id = ToppId();
            if (id == null || _maaRulle)
            {
                return; // Lista er ikke fylt ennå – ikke glem plassen fra sist
            }
            _toppPerPostkasse[_postkasse] = id;
            _rulleKlokke?.Stop();
            _rulleKlokke?.Start();
        }

        private string? ToppId()
        {
            if (_rulleflate == null || Liste.Visibility != Visibility.Visible || ListeFlate.Visibility != Visibility.Visible)
            {
                return null;
            }
            foreach (EpostRad rad in _liste.Rader)
            {
                if (Liste.ContainerFromItem(rad) is not ListViewItem rute)
                {
                    continue;
                }
                try
                {
                    Point punkt = rute.TransformToVisual(_rulleflate).TransformPoint(new Point(0, 0));
                    if (punkt.Y + rute.ActualHeight > 4)
                    {
                        return rad.Id;
                    }
                }
                catch (Exception)
                {
                    // Raden er på vei ut av lista
                }
            }
            return null;
        }

        /// <summary>Lagrer e-posten øverst i Innboks, så Brev åpner samme sted i den neste gang.</summary>
        private void LagreRulling()
        {
            Innstillinger innst = Innstillinger.Felles;
            Postkasse lagre = Postkasse.SamletInnboks;
            string? topp = _toppPerPostkasse.TryGetValue(lagre, out string? id) ? id : null;
            if (Appmapper.ErProveutgave || (Equals(innst.SistePostkasse, lagre) && innst.SisteToppId == topp))
            {
                return;
            }
            innst.SistePostkasse = lagre;
            innst.SisteToppId = topp;
            innst.Lagre();
        }

        private static T? FinnBarn<T>(DependencyObject forelder) where T : DependencyObject
        {
            int antall = VisualTreeHelper.GetChildrenCount(forelder);
            for (int i = 0; i < antall; i++)
            {
                DependencyObject barn = VisualTreeHelper.GetChild(forelder, i);
                if (barn is T funnet)
                {
                    return funnet;
                }
                T? dypere = FinnBarn<T>(barn);
                if (dypere != null)
                {
                    return dypere;
                }
            }
            return null;
        }

        /// <summary>Raden i lista for e-posten (eller en ny) – til e-post i eget vindu.</summary>
        internal EpostRad RadForEpost(Brev.Core.MessageSummary epost) => RadFor(epost);
    }
}
