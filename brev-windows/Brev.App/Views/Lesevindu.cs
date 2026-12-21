using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI;
using Microsoft.UI.Input;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using CoreVirtualKeyStates = Windows.UI.Core.CoreVirtualKeyStates;
using VirtualKey = Windows.System.VirtualKey;

namespace Brev.Win.Views
{
    /// <summary>
    /// En e-post i eget vindu (dobbeltklikk i lista, Spark-punkt 5). Samme leser og samme knapper som i
    /// hovedvinduet; handlingene gjøres av hovedsiden. Arkiver, Slett og Flytt lukker vinduet.
    /// </summary>
    public sealed class Lesevindu : Window
    {
        private static readonly List<Lesevindu> Apne = new List<Lesevindu>();

        /// <summary>Sann når et lesevindu står åpent (da oppgraderer ikke Brev av seg selv).</summary>
        public static bool NoeApent => Apne.Count > 0;

        private readonly Leser _leser;
        private readonly AngreBoble _boble;
        private readonly Grid _tittellinje;
        private readonly TextBlock _tittel;

        private Lesevindu()
        {
            _tittel = new TextBlock
            {
                Margin = new Thickness(16, 8, 140, 0),
                FontSize = 12,
                TextWrapping = TextWrapping.NoWrap,
                IsHitTestVisible = false,
            };
            _tittellinje = new Grid { Background = new SolidColorBrush(Colors.Transparent) };
            _tittellinje.Children.Add(_tittel);

            _boble = new AngreBoble
            {
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Bottom,
                Margin = new Thickness(0, 0, 0, 24),
            };
            Grid.SetRow(_boble, 1);

            _leser = new Leser { VisLukk = true };
            Grid.SetRow(_leser, 1);
            _leser.Handling += Leser_Handling;
            _leser.Melding += (_, varsel) => _boble.Vis(varsel.Tekst, varsel.Angre, varsel.Sekunder, varsel.Knapp);
            _leser.FinnRad = epost => HovedSide.Aktiv?.RadForEpost(epost) ?? new EpostRad(epost, Epost.Finn(epost.AccountId));
            _leser.EpostVist += (_, rad) => MerkLest(rad);


            var rot = new Grid
            {
                RequestedTheme = ElementTheme.Dark,
                Background = new SolidColorBrush(ColorHelper.FromArgb(255, 0x16, 0x16, 0x17)),
            };
            rot.RowDefinitions.Add(new RowDefinition { Height = new GridLength(32) });
            rot.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            rot.Children.Add(_tittellinje);
            rot.Children.Add(_leser);
            rot.Children.Add(_boble);
            rot.AddHandler(UIElement.KeyDownEvent, new KeyEventHandler(Rot_KeyDown), false);
            rot.CharacterReceived += Rot_CharacterReceived;
            Content = rot;

            ExtendsContentIntoTitleBar = true;
            SetTitleBar(_tittellinje);
            SettOppVinduet();
            Closed += (_, _) => Apne.Remove(this);
        }

        /// <summary>Åpner e-posten (med resten av samtalen som kort) i et nytt vindu.</summary>
        public static void Aapne(EpostRad rad, IReadOnlyList<MessageSummary> samtale)
        {
            try
            {
                var vindu = new Lesevindu();
                Apne.Add(vindu);
                vindu.Vis(rad, samtale);
                Vindusplass.HentFram(vindu);
            }
            catch (Exception feil)
            {
                Logg.Feil("Åpne e-post i eget vindu", feil);
            }
        }

        /// <summary>Innholdet i en e-post som alt er hentet i et av vinduene, eller null.</summary>
        public static MessageBody? Innhold(string id) =>
            Apne.Select(v => v._leser.Innhold(id)).FirstOrDefault(i => i != null);

        /// <summary>Lukker alle (når hovedvinduet lukkes, så Brev avslutter).</summary>
        public static void LukkAlle()
        {
            foreach (Lesevindu vindu in Apne.ToList())
            {
                try
                {
                    vindu.Close();
                }
                catch (Exception feil)
                {
                    Logg.Feil("Lukke e-postvindu", feil);
                }
            }
        }

        private void Vis(EpostRad rad, IReadOnlyList<MessageSummary> samtale)
        {
            string tittel = rad.Emne;
            _tittel.Text = tittel;
            try
            {
                AppWindow.Title = tittel + " – Brev";
            }
            catch (Exception)
            {
                // Bare tittelen på oppgavelinja
            }
            _ = _leser.VisAsync(rad, samtale);
            MerkLest(rad);
        }

        private static void MerkLest(EpostRad rad)
        {
            if (!rad.ErLest && Innstillinger.Felles.MerkSomLest != MerkSomLestValg.Aldri)
            {
                HovedSide.Aktiv?.Utfor(LeserHandling.Lest, rad);
            }
        }

        private void Leser_Handling(object? sender, LeserHandlingArgs e)
        {
            HovedSide? hoved = HovedSide.Aktiv;
            if (e.Handling == LeserHandling.Lukk)
            {
                Close();
                return;
            }
            if (hoved == null)
            {
                return;
            }
            hoved.Utfor(e.Handling, e.Rad, e.Mappe, e.Tid);
            switch (e.Handling)
            {
                case LeserHandling.Arkiver:
                case LeserHandling.Slett:
                case LeserHandling.Flytt:
                case LeserHandling.IkkeSpam:
                    Close(); // Bobla med «Angre» står i hovedvinduet
                    break;
                default:
                    _leser.OppdaterVerktoy();
                    break;
            }
        }

        private static bool Holdes(VirtualKey tast) =>
            (InputKeyboardSource.GetKeyStateForCurrentThread(tast) & CoreVirtualKeyStates.Down) == CoreVirtualKeyStates.Down;

        private void Rot_KeyDown(object sender, KeyRoutedEventArgs e)
        {
            EpostRad? rad = _leser.Apen;
            bool ctrl = Holdes(VirtualKey.Control);
            if (e.Key == VirtualKey.Escape && _leser.LukkBilde())
            {
                e.Handled = true; // Bildevisningen lukkes først, vinduet blir stående
            }
            else if (e.Key == VirtualKey.Escape || (ctrl && e.Key == VirtualKey.W))
            {
                Close();
                e.Handled = true;
            }
            else if (rad != null && ctrl && e.Key == VirtualKey.R)
            {
                Leser_Handling(this, new LeserHandlingArgs(Holdes(VirtualKey.Shift) ? LeserHandling.SvarAlle : LeserHandling.Svar, rad));
                e.Handled = true;
            }
            else if (rad != null && ctrl && Holdes(VirtualKey.Shift) && e.Key == VirtualKey.F)
            {
                Leser_Handling(this, new LeserHandlingArgs(LeserHandling.Videresend, rad));
                e.Handled = true;
            }
            else if (rad != null && !ctrl && e.Key == VirtualKey.Delete)
            {
                Leser_Handling(this, new LeserHandlingArgs(LeserHandling.Slett, rad));
                e.Handled = true;
            }
        }

        /// <summary>Samme enkelttaster som i hovedvinduet: E, #, U, S, R, A, F.</summary>
        private void Rot_CharacterReceived(UIElement sender, CharacterReceivedRoutedEventArgs e)
        {
            EpostRad? rad = _leser.Apen;
            if (rad == null || Holdes(VirtualKey.Control) || Holdes(VirtualKey.Menu))
            {
                return;
            }
            LeserHandling? handling = char.ToLowerInvariant(e.Character) switch
            {
                'e' => LeserHandling.Arkiver,
                '#' => LeserHandling.Slett,
                'u' => LeserHandling.Lest,
                's' => LeserHandling.Fest,
                'r' => LeserHandling.Svar,
                'a' => LeserHandling.SvarAlle,
                'f' => LeserHandling.Videresend,
                _ => null,
            };
            if (handling is LeserHandling h)
            {
                Leser_Handling(this, new LeserHandlingArgs(h, rad));
                e.Handled = true;
            }
        }

        private void SettOppVinduet()
        {
            try
            {
                AppWindow vindu = AppWindow;
                string ikon = Path.Combine(AppContext.BaseDirectory, "Assets", "Brev.ico");
                if (File.Exists(ikon))
                {
                    vindu.SetIcon(ikon);
                }
                AppWindowTitleBar linje = vindu.TitleBar;
                linje.ButtonBackgroundColor = Colors.Transparent;
                linje.ButtonInactiveBackgroundColor = Colors.Transparent;
                linje.ButtonForegroundColor = Colors.White;
                linje.ButtonInactiveForegroundColor = Colors.Gray;
                Vindusplass.Bruk(this, "lesevindu", 960, 820);
            }
            catch (Exception feil)
            {
                Logg.Feil("Oppsett av e-postvinduet", feil);
            }
        }
    }
}
