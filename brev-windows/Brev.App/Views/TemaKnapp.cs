using System;
using Brev.Win.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;

namespace Brev.Win.Views
{
    /// <summary>
    /// Bytter mellom mørk og lys modus (Tor 26.12.2026): sol når Brev er mørk, måne når den er lys. Den samme knappen
    /// står øverst til høyre i Magasin (bare symbol) og nederst i venstremenyen i Klassisk (med tekst).
    /// </summary>
    public sealed class TemaKnapp : UserControl
    {
        private readonly Button _knapp = new Button();
        private readonly FontIcon _ikon = new FontIcon { FontSize = 16 };
        private readonly TextBlock _tekst = new TextBlock { VerticalAlignment = VerticalAlignment.Center };
        private bool _kompakt;

        public TemaKnapp()
        {
            var innhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            innhold.Children.Add(_ikon);
            innhold.Children.Add(_tekst);
            _knapp.Content = innhold;
            _knapp.Click += (_, _) => Tema.Bytt();
            Content = _knapp;
            Tema.Endret += (_, _) => Vis();
            Vis();
        }

        /// <summary>Bare symbolet, i samme størrelse som tannhjulet.</summary>
        public bool Kompakt
        {
            get => _kompakt;
            set
            {
                _kompakt = value;
                Vis();
            }
        }

        private void Vis()
        {
            string navn = Tema.Lys ? "Mørk modus" : "Lys modus";
            _ikon.Glyph = Tema.Lys ? "\uE708" : "\uE706";
            _tekst.Text = navn;
            _tekst.Visibility = _kompakt ? Visibility.Collapsed : Visibility.Visible;
            _knapp.Width = _kompakt ? 36 : double.NaN;
            _knapp.Height = _kompakt ? 34 : double.NaN;
            _knapp.Padding = _kompakt ? new Thickness(0) : new Thickness(12, 7, 14, 8);
            ToolTipService.SetToolTip(_knapp, "Bytt til " + navn.ToLowerInvariant());
            AutomationProperties.SetName(_knapp, navn);
        }
    }
}
