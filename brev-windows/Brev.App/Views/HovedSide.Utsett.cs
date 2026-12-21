using System;
using System.Linq;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace Brev.Win.Views
{
    /// <summary>
    /// Utsett (som Brev på iPhone og Mac): e-posten skjules i innboksen til tidspunktet Tor velger og står så lenge
    /// i postkassen «Utsatt». Knapp i leseren, på raden og i høyreklikkmenyen – de samme vage tidsvalgene alle steder.
    /// </summary>
    public sealed partial class HovedSide
    {
        private NavigationViewItem? _utsattPunkt;

        /// <summary>Telleren på «Utsatt» viser alltid antallet, også 0 (som iPhone/Mac 17.12.2026).</summary>
        private void OppdaterUtsattPunkt()
        {
            if (_utsattPunkt == null)
            {
                return;
            }
            int antall = Utsatt.Antall(_innboks.Where(m => !_skjult.ContainsKey(m.Id)));
            if (_utsattPunkt.InfoBadge is InfoBadge merke)
            {
                merke.Value = antall;
            }
            else
            {
                _utsattPunkt.InfoBadge = new InfoBadge { Value = antall };
            }
        }

        /// <summary>Utsetter e-posten til <paramref name="tid"/>, eller tar bort utsettelsen når den er null. Angre i bobla.</summary>
        internal void Utsett(EpostRad rad, DateTimeOffset? tid)
        {
            MessageSummary epost = rad.Epost;
            if (KladdLager.ErLokal(epost))
            {
                return;
            }
            DateTimeOffset? foer = Utsatt.Til(epost);
            if (tid is DateTimeOffset ny)
            {
                Utsatt.Sett(epost, ny);
            }
            else
            {
                Utsatt.Fjern(epost);
            }
            VisListe();
            _liste.Finn(epost.Id)?.UtsattEndret();
            Boble.Vis(tid is DateTimeOffset t ? "Utsatt til " + Utsatt.Beskriv(t) : "Tilbake i innboksen", () =>
            {
                if (foer is DateTimeOffset gammel)
                {
                    Utsatt.Sett(epost, gammel);
                }
                else
                {
                    Utsatt.Fjern(epost);
                }
                VisListe();
                _liste.Finn(epost.Id)?.UtsattEndret();
                VelgId(epost.Id);
            }, 6);
        }

        /// <summary>Utsett-knappen på raden: de samme valgene som i leseren, rett ved knappen.</summary>
        private void RadUtsett_Click(object sender, RoutedEventArgs e)
        {
            if (sender is not FrameworkElement knapp || knapp.DataContext is not EpostRad rad)
            {
                return;
            }
            var meny = new MenuFlyout();
            Leser.FyllUtsettMeny(meny.Items, rad.Epost, tid => Utsett(rad, tid));
            meny.ShowAt(knapp);
        }
    }
}
