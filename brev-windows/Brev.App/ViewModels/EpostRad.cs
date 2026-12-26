using System;
using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Runtime.CompilerServices;
using Brev.Core;
using Brev.Win.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media;
using Windows.UI.Text;

namespace Brev.Win.ViewModels
{
    /// <summary>
    /// Én e-post i lista. Lages og endres bare på vindustråden (penslene er XAML-objekter).
    /// </summary>
    public sealed class EpostRad : INotifyPropertyChanged
    {
        private MessageSummary _epost;

        public EpostRad(MessageSummary epost, Account? konto)
        {
            _epost = epost;
            Konto = konto;
            string nokkel = string.IsNullOrWhiteSpace(epost.FromAddress) ? epost.FromDisplay : epost.FromAddress;
            AvatarPensel = new SolidColorBrush(Farger.Avatar(nokkel));
            KontoPensel = new SolidColorBrush(konto == null ? Farger.Konto(0) : Farger.Konto(konto.ColorIndex));
        }

        public event PropertyChangedEventHandler? PropertyChanged;

        public MessageSummary Epost => _epost;

        public Account? Konto { get; }

        public string Id => _epost.Id;

        public string Avsender => string.IsNullOrWhiteSpace(_epost.FromDisplay) ? "(ukjent avsender)" : _epost.FromDisplay;

        public string Emne => string.IsNullOrWhiteSpace(_epost.Subject) ? "(uten emne)" : _epost.Subject;

        public string Forhandsvisning => (_epost.Preview ?? "").Replace("\r", " ").Replace("\n", " ").Trim();

        /// <summary>Tiden til høyre på raden. Utsatt e-post viser når den kommer tilbake.</summary>
        public string Tid => Utsatt.Til(_epost) is DateTimeOffset tilbake ? "Tilbake " + Utsatt.Beskriv(tilbake) : Datotekst.Liste(_epost.Date);

        /// <summary>Gul stjerne foran navnet når avsenderen er VIP (som iPhone/Mac 20.12.2026).</summary>
        public string VipStjerne => VipListe.Er(_epost.FromAddress) ? "★ " : "";

        /// <summary>VIP-lista er endret: stjerna på raden oppdateres.</summary>
        public void VipEndret() => Endret(nameof(VipStjerne));

        /// <summary>«  · Til Lillebu» etter avsenderen når regningen er foreslått sendt til hyttekomiteen (se <see cref="Hyttemerker"/>).</summary>
        public string Hyttemerke => Hyttemerker.For(_epost);

        public void HytteEndret() => Endret(nameof(Hyttemerke));

        /// <summary>E-posten er utsatt (eller ikke lenger utsatt): tiden på raden vises på nytt.</summary>
        public void UtsattEndret() => Endret(nameof(Tid));

        private int _antall = 1;

        /// <summary>Hvor mange e-poster raden står for (samtalen). Tallet vises ved tiden når det er flere enn én.</summary>
        public int Antall
        {
            get => _antall;
            set
            {
                if (_antall != value)
                {
                    _antall = value;
                    Endret(nameof(AntallTekst));
                    Endret(nameof(AntallSynlig));
                    Endret(nameof(Beskrivelse));
                }
            }
        }

        public string AntallTekst => _antall.ToString(System.Globalization.CultureInfo.InvariantCulture);

        public Visibility AntallSynlig => _antall > 1 ? Visibility.Visible : Visibility.Collapsed;

        public string Initialer => Farger.Initialer(Avsender);

        public SolidColorBrush AvatarPensel { get; }

        public SolidColorBrush KontoPensel { get; }

        public string KontoNavn => Konto == null ? "" : Services.Epost.Navn(Konto);

        public bool ErLest => _epost.IsRead;

        public bool ErFestet => _epost.IsFlagged;

        public Visibility UlestSynlig => _epost.IsRead ? Visibility.Collapsed : Visibility.Visible;

        public Visibility FestetSynlig => _epost.IsFlagged ? Visibility.Visible : Visibility.Collapsed;

        /// <summary>«Ikke spam»-knappen står bare på rader i Søppelpost.</summary>
        public Visibility IkkeSpamSynlig => SpecialFolders.IsSpamName(_epost.Folder) ? Visibility.Visible : Visibility.Collapsed;

        public Visibility VedleggSynlig => _epost.HasAttachments ? Visibility.Visible : Visibility.Collapsed;

        public FontWeight AvsenderVekt => _epost.IsRead ? Microsoft.UI.Text.FontWeights.Normal : Microsoft.UI.Text.FontWeights.SemiBold;

        public FontWeight EmneVekt => _epost.IsRead ? Microsoft.UI.Text.FontWeights.Normal : Microsoft.UI.Text.FontWeights.SemiBold;

        /// <summary>Teksten skjermleseren leser for raden.</summary>
        public string Beskrivelse =>
            (ErLest ? "" : "Ulest. ") + (ErFestet ? "Festet. " : "") + Avsender + ". " + Emne + ". "
            + (_antall > 1 ? _antall + " e-poster i samtalen. " : "") + Tid;

        /// <summary>Bytter til nyere opplysninger om samme e-post (lest, festet, ny forhåndsvisning).</summary>
        public void Oppdater(MessageSummary ny)
        {
            MessageSummary gammel = _epost;
            _epost = ny;
            if (gammel.IsRead != ny.IsRead)
            {
                Endret(nameof(ErLest));
                Endret(nameof(UlestSynlig));
                Endret(nameof(AvsenderVekt));
                Endret(nameof(EmneVekt));
                Endret(nameof(Beskrivelse));
            }
            if (gammel.IsFlagged != ny.IsFlagged)
            {
                Endret(nameof(ErFestet));
                Endret(nameof(FestetSynlig));
                Endret(nameof(Beskrivelse));
            }
            if (gammel.Preview != ny.Preview)
            {
                Endret(nameof(Forhandsvisning));
            }
            if (gammel.Subject != ny.Subject)
            {
                Endret(nameof(Emne));
            }
            Endret(nameof(Tid));
            Endret(nameof(Epost));
        }

        public void SettLest(bool lest) => Oppdater(_epost with { IsRead = lest });

        public void SettFestet(bool festet) => Oppdater(_epost with { IsFlagged = festet });

        private void Endret([CallerMemberName] string? navn = null) =>
            PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(navn));
    }

    /// <summary>En datooverskrift i lista («I dag», «I går» …) med e-postene under.</summary>
    public sealed class Datogruppe : ObservableCollection<EpostRad>
    {
        public Datogruppe(string tittel)
        {
            Tittel = tittel;
        }

        public string Tittel { get; }
    }
}
