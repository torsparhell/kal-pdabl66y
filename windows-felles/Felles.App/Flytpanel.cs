using System;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Windows.Foundation;

namespace Felles.App
{
    /// <summary>
    /// Legger barna etter hverandre og bryter til ny linje når det ikke er plass (WinUI har ingen WrapPanel).
    /// Brukes til navneboblene og vedleggskortene i leseren, så ingenting kuttes.
    /// </summary>
    public sealed class Flytpanel : Panel
    {
        public double Mellomrom { get; set; } = 6;

        public double Linjeavstand { get; set; } = 6;

        /// <summary>Midtstiller barna i høyden på hver linje. Ellers står de i overkant.</summary>
        public bool Midtstilt { get; set; }

        /// <summary>Bredden rundes av til hele piksler på veien hit. Uten dette brytes en linje som akkurat får plass.</summary>
        private const double Slingring = 1;

        protected override Size MeasureOverride(Size availableSize)
        {
            double maks = double.IsInfinity(availableSize.Width) ? double.MaxValue : availableSize.Width;
            double x = 0, y = 0, linje = 0, bredest = 0;
            foreach (UIElement barn in Children)
            {
                barn.Measure(new Size(availableSize.Width, double.PositiveInfinity));
                Size s = barn.DesiredSize;
                if (x > 0 && x + s.Width > maks + Slingring)
                {
                    y += linje + Linjeavstand;
                    x = 0;
                    linje = 0;
                }
                bredest = Math.Max(bredest, x + s.Width);
                x += s.Width + Mellomrom;
                linje = Math.Max(linje, s.Height);
            }
            return new Size(Math.Min(bredest, maks), y + linje);
        }

        protected override Size ArrangeOverride(Size finalSize)
        {
            double x = 0, y = 0, linje = 0;
            int forste = 0;
            var plass = new Rect[Children.Count];
            void Ferdig(int til)
            {
                for (; forste < til; forste++)
                {
                    Rect r = plass[forste];
                    Children[forste].Arrange(new Rect(r.X, Midtstilt ? r.Y + (linje - r.Height) / 2 : r.Y, r.Width, r.Height));
                }
            }
            for (int n = 0; n < plass.Length; n++)
            {
                Size s = Children[n].DesiredSize;
                if (x > 0 && x + s.Width > finalSize.Width + Slingring)
                {
                    Ferdig(n);
                    y += linje + Linjeavstand;
                    x = 0;
                    linje = 0;
                }
                plass[n] = new Rect(x, y, Math.Min(s.Width, finalSize.Width), s.Height);
                x += s.Width + Mellomrom;
                linje = Math.Max(linje, s.Height);
            }
            Ferdig(plass.Length);
            return finalSize;
        }
    }
}
