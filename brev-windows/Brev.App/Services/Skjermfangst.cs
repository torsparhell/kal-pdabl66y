using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics.Imaging;
using Windows.Storage.Streams;

namespace Brev.Win.Services
{
    /// <summary>
    /// Claude-knappen (Tor 16.12.2026): bilde av Brev-vinduet Tor ser på, hvor musa er, og hvilken knapp eller
    /// hvilket felt som ligger under den. Bare Brevs egne vinduer – aldri resten av skjermen.
    /// </summary>
    public static class Skjermfangst
    {
        [StructLayout(LayoutKind.Sequential)]
        private struct Punkt
        {
            public int X;
            public int Y;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct Firkant
        {
            public int Venstre;
            public int Topp;
            public int Hoyre;
            public int Bunn;
        }

        [DllImport("user32.dll")]
        private static extern bool GetCursorPos(out Punkt punkt);

        [DllImport("user32.dll")]
        private static extern bool ScreenToClient(IntPtr hwnd, ref Punkt punkt);

        [DllImport("user32.dll")]
        private static extern bool GetClientRect(IntPtr hwnd, out Firkant firkant);

        /// <summary>Et bilde av vinduet: JPEG, størrelsen i piksler og hvor mange bildepiksler én vinduspiksel er.</summary>
        public sealed record Bilde(byte[] Jpeg, int Bredde, int Hoyde, double Skala);

        /// <summary>Musa i vinduet, i vindus-piksler. Null når musa er utenfor vinduet.</summary>
        public static (int X, int Y)? Mus(Window vindu)
        {
            try
            {
                IntPtr hwnd = WinRT.Interop.WindowNative.GetWindowHandle(vindu);
                if (!GetCursorPos(out Punkt p) || !ScreenToClient(hwnd, ref p) || !GetClientRect(hwnd, out Firkant f))
                {
                    return null;
                }
                if (p.X < 0 || p.Y < 0 || p.X > f.Hoyre || p.Y > f.Bunn)
                {
                    return null;
                }
                return (p.X, p.Y);
            }
            catch
            {
                return null;
            }
        }

        /// <summary>Tar bilde av innholdet i vinduet, høyst 1600 piksler bredt.</summary>
        public static async Task<Bilde?> TaAsync(Window vindu)
        {
            try
            {
                if (vindu.Content is not UIElement rot)
                {
                    return null;
                }
                var rtb = new RenderTargetBitmap();
                await rtb.RenderAsync(rot);
                IBuffer piksler = await rtb.GetPixelsAsync();
                int b = rtb.PixelWidth;
                int h = rtb.PixelHeight;
                if (b <= 0 || h <= 0)
                {
                    return null;
                }

                double ned = Math.Min(1.0, 1600.0 / b);
                int ub = Math.Max(1, (int)(b * ned));
                int uh = Math.Max(1, (int)(h * ned));
                using var strom = new InMemoryRandomAccessStream();
                var egenskaper = new BitmapPropertySet { { "ImageQuality", new BitmapTypedValue(0.75, Windows.Foundation.PropertyType.Single) } };
                BitmapEncoder koder = await BitmapEncoder.CreateAsync(BitmapEncoder.JpegEncoderId, strom, egenskaper);
                koder.SetPixelData(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Ignore, (uint)b, (uint)h, 96, 96, piksler.ToArray());
                koder.BitmapTransform.ScaledWidth = (uint)ub;
                koder.BitmapTransform.ScaledHeight = (uint)uh;
                koder.BitmapTransform.InterpolationMode = BitmapInterpolationMode.Fant;
                await koder.FlushAsync();

                var jpeg = new byte[strom.Size];
                strom.Seek(0);
                await strom.ReadAsync(jpeg.AsBuffer(), (uint)strom.Size, InputStreamOptions.None);

                // Vinduspiksler → bildepiksler: rtb er i vinduets piksler (rasteriseringsskala), så ned-skaleringen er alt
                return new Bilde(jpeg, ub, uh, ned * b / Math.Max(1, KlientBredde(vindu) ?? b));
            }
            catch (Exception feil)
            {
                Logg.Feil("Skjermbilde til Claude-knappen", feil);
                return null;
            }
        }

        private static int? KlientBredde(Window vindu)
        {
            try
            {
                IntPtr hwnd = WinRT.Interop.WindowNative.GetWindowHandle(vindu);
                return GetClientRect(hwnd, out Firkant f) ? f.Hoyre - f.Venstre : null;
            }
            catch
            {
                return null;
            }
        }

        /// <summary>
        /// Knapper, felt og tekster under punktet (vindus-piksler), innerst først – f.eks.
        /// «Button "Svar alle" (SvarAlleKnapp) i Leser». Tom tekst når ingenting kjennes igjen.
        /// </summary>
        public static string Under(Window vindu, int x, int y)
        {
            try
            {
                if (vindu.Content is not UIElement rot || rot.XamlRoot == null)
                {
                    return "";
                }
                double skala = rot.XamlRoot.RasterizationScale;
                var punkt = new Windows.Foundation.Point(x / skala, y / skala);
                var deler = new List<string>();
                foreach (UIElement e in VisualTreeHelper.FindElementsInHostCoordinates(punkt, rot))
                {
                    string beskrivelse = Beskriv(e);
                    if (beskrivelse.Length > 0 && !deler.Contains(beskrivelse))
                    {
                        deler.Add(beskrivelse);
                    }
                    if (deler.Count >= 4)
                    {
                        break;
                    }
                }
                return string.Join(" i ", deler);
            }
            catch
            {
                return "";
            }
        }

        private static string Beskriv(UIElement e)
        {
            string navn = e is FrameworkElement f ? f.Name : "";
            string auto = AutomationProperties.GetName(e) ?? "";
            string tekst = e switch
            {
                TextBlock t => t.Text,
                TextBox t => "tekstfelt " + t.Header,
                ContentControl c when c.Content is string s => s,
                _ => "",
            };
            string type = e.GetType().Name;
            string synlig = (auto.Length > 0 ? auto : tekst).Trim();
            if (synlig.Length > 80)
            {
                synlig = synlig[..80];
            }
            if (synlig.Length == 0 && navn.Length == 0)
            {
                return "";
            }
            return type + (synlig.Length > 0 ? " «" + synlig + "»" : "") + (navn.Length > 0 ? " (" + navn + ")" : "");
        }
    }
}
