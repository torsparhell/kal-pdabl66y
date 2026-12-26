using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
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
            if (Utsatt.HarRader)
            {
                var inne = new HashSet<string>(_innboks.Select(Utsatt.Nokkel), StringComparer.Ordinal);
                antall += Utsatt.Utenfor(inne, vaakne: false).Count(m => !_skjult.ContainsKey(m.Id));
            }
            if (_utsattPunkt.InfoBadge is InfoBadge merke)
            {
                merke.Value = antall;
            }
            else
            {
                _utsattPunkt.InfoBadge = new InfoBadge { Value = antall };
            }
        }

        /// <summary>Sist Brev sjekket at en vekket e-post fortsatt ligger på serveren (id → tidspunkt).</summary>
        private readonly Dictionary<string, DateTime> _vekketSjekket = new Dictionary<string, DateTime>();

        /// <summary>
        /// Utsatt e-post som ikke er blant de nyeste innboksen henter: i «Utsatt» de som sover, i innboksen de som har
        /// våknet (øverst, med tidspunktet de våknet). En utsatt e-post kommer derfor alltid tilbake, uansett hvor
        /// gammel den er. Er den arkivert eller slettet et annet sted i mellomtiden, tas den bort igjen.
        /// </summary>
        private IEnumerable<MessageSummary> UtsattUtenforInnboksen()
        {
            var inne = new HashSet<string>(_innboks.Select(Utsatt.Nokkel), StringComparer.Ordinal);
            bool sovende = _postkasse.Type == PostkasseType.Utsatt;
            List<MessageSummary> liste = Utsatt.Utenfor(inne, vaakne: !sovende)
                .Where(m => _postkasse.Type != PostkasseType.KontoInnboks || m.AccountId == _postkasse.KontoId)
                .ToList();
            if (!sovende)
            {
                foreach (MessageSummary m in liste)
                {
                    if (!_vekketSjekket.TryGetValue(m.Id, out DateTime sist) || DateTime.UtcNow - sist > TimeSpan.FromMinutes(10))
                    {
                        _vekketSjekket[m.Id] = DateTime.UtcNow;
                        _ = BekreftVekketAsync(m);
                    }
                }
            }
            return liste;
        }

        /// <summary>Ligger den vekkede e-posten fortsatt der den lå? Er den borte (arkivert på telefonen o.l.), glemmes den.</summary>
        private async Task BekreftVekketAsync(MessageSummary epost)
        {
            if (Epost.Finn(epost.AccountId) is not Account konto)
            {
                return;
            }
            try
            {
                await Epost.Tjeneste.FetchTextAsync(konto, epost);
            }
            catch (MailException feil) when (feil.Kind is MailErrorKind.MessageMissing or MailErrorKind.FolderMissing)
            {
                Utsatt.Glem(epost);
                VisListe();
            }
            catch (Exception feil)
            {
                Logg.Feil("Sjekke utsatt e-post som har våknet", feil); // Uten nett o.l.: den blir stående, sjekkes igjen senere
            }
        }

        /// <summary>Utsetter e-posten til <paramref name="tid"/>, eller tar bort utsettelsen når den er null. Angre i bobla.</summary>
        internal void Utsett(EpostRad rad, DateTimeOffset? tid)
        {
            rad = RadMed(rad.Id) ?? rad;
            MessageSummary epost = Raa(rad.Epost);
            if (KladdLager.ErLokal(epost))
            {
                return;
            }
            // Hele samtalen utsettes (som iPhone/Mac 11.12.2026), ellers sto den forrige e-posten igjen i innboksen.
            // I «Utsatt» står e-postene hver for seg: da tas de andre i samtalen som sover, med tilbake.
            List<MessageSummary> gruppe = _postkasse.Type == PostkasseType.Utsatt
                ? Samtale(epost).Where(m => m.Id != epost.Id && Utsatt.Er(m)).ToList()
                : AndreIRaden(rad.Id).Select(Raa).ToList();
            gruppe.Insert(0, epost);
            List<(MessageSummary Epost, DateTimeOffset? Til)> foer = gruppe.Select(m => (m, Utsatt.Til(m))).ToList();
            void Bruk(MessageSummary m, DateTimeOffset? til)
            {
                if (til is DateTimeOffset naar)
                {
                    Utsatt.Sett(m, naar);
                }
                else
                {
                    Utsatt.Fjern(m);
                }
            }
            foreach (MessageSummary m in gruppe)
            {
                Bruk(m, tid);
            }
            VisListe();
            _liste.Finn(epost.Id)?.UtsattEndret();
            Boble.Vis(tid is DateTimeOffset t ? "Utsatt til " + Utsatt.Beskriv(t) : "Tilbake i innboksen", () =>
            {
                foreach ((MessageSummary m, DateTimeOffset? til) in foer)
                {
                    Bruk(m, til);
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
