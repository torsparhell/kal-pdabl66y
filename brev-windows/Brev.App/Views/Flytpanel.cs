using System;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Windows.Foundation;

namespace Brev.Win.Views
{
    /// <summary>
    /// Legger barna etter hverandre og bryter til ny linje når det ikke er plass (WinUI har ingen WrapPanel).
    /// Brukes til navneboblene og vedleggskortene i leseren, så ingenting kuttes.
    /// </summary>
    public sealed class Flytpanel : Panel
    {
        public double Mellomrom { get; set; } = 6;

        public double Linjeavstand { get; set; } = 6;

        protected override Size MeasureOverride(Size availableSize)
        {
            double maks = double.IsInfinity(availableSize.Width) ? double.MaxValue : availableSize.Width;
            double x = 0, y = 0, linje = 0, bredest = 0;
            foreach (UIElement barn in Children)
            {
                barn.Measure(new Size(availableSize.Width, double.PositiveInfinity));
                Size s = barn.DesiredSize;
                if (x > 0 && x + s.Width > maks)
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
            foreach (UIElement barn in Children)
            {
                Size s = barn.DesiredSize;
                if (x > 0 && x + s.Width > finalSize.Width)
                {
                    y += linje + Linjeavstand;
                    x = 0;
                    linje = 0;
                }
                barn.Arrange(new Rect(x, y, Math.Min(s.Width, finalSize.Width), s.Height));
                x += s.Width + Mellomrom;
                linje = Math.Max(linje, s.Height);
            }
            return finalSize;
        }
    }
}
