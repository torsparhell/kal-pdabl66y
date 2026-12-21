using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.ApplicationModel.DataTransfer;
using Windows.Storage;
using Windows.Storage.Streams;

namespace Brev.Win.Views
{
    /// <summary>
    /// Bildevisning (som Brev på iPhone og Mac): et bildevedlegg åpnes over hele leseren i stedet for i et annet
    /// program. Øverst til høyre: Lagre (i Bilder-mappa), Kopier og Lukk. Flere bilder i e-posten: piler til
    /// forrige og neste. Klikk på bildet skjuler og viser knappene; Esc lukker.
    /// </summary>
    public sealed partial class Leser
    {
        private Image? _bilde;
        private ScrollViewer? _bildeRulle;
        private TextBlock? _bildeNavn;
        private StackPanel? _bildeKnapper;
        private Button? _bildeForrige;
        private Button? _bildeNeste;
        private ProgressRing? _bildeRing;
        private List<AttachmentInfo> _bilder = new List<AttachmentInfo>();
        private int _bildeNr;
        private int _bildeVersjon;
        private byte[]? _bildeData;
        private EpostRad? _bildeRad;
        private Account? _bildeKonto;

        private static bool ErBilde(AttachmentInfo vedlegg)
        {
            string type = (vedlegg.ContentType ?? "").ToLowerInvariant();
            string navn = (vedlegg.Name ?? "").ToLowerInvariant();
            return type is "image/png" or "image/jpeg" or "image/jpg" or "image/gif" or "image/bmp" or "image/webp"
                || (type.StartsWith("image/", StringComparison.Ordinal) is false && type.Contains("octet-stream")
                    && (navn.EndsWith(".png") || navn.EndsWith(".jpg") || navn.EndsWith(".jpeg") || navn.EndsWith(".gif")));
        }

        /// <summary>Lukker bildevisningen. True når den sto åpen (Esc lukker da bare bildet).</summary>
        public bool LukkBilde()
        {
            if (Bildeflate.Visibility != Visibility.Visible)
            {
                return false;
            }
            _bildeVersjon++;
            Bildeflate.Visibility = Visibility.Collapsed;
            if (_bilde != null)
            {
                _bilde.Source = null;
            }
            _bildeData = null;
            return true;
        }

        private void ByggBildeflate()
        {
            if (_bilde != null)
            {
                return;
            }
            _bilde = new Image { Stretch = Stretch.Uniform };
            _bilde.Tapped += (_, _) =>
            {
                // Ett klikk på bildet skjuler alle knappene, neste viser dem igjen (som iPhone/Mac 15.12.2026)
                bool vis = _bildeKnapper!.Visibility != Visibility.Visible;
                _bildeKnapper.Visibility = vis ? Visibility.Visible : Visibility.Collapsed;
                _bildeNavn!.Visibility = _bildeKnapper.Visibility;
                OppdaterBildepiler(vis);
            };
            _bildeRulle = new ScrollViewer
            {
                ZoomMode = ZoomMode.Enabled,
                MinZoomFactor = 1,
                MaxZoomFactor = 6,
                HorizontalScrollBarVisibility = ScrollBarVisibility.Auto,
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
                Content = _bilde,
            };
            _bildeRulle.SizeChanged += (_, e) =>
            {
                _bilde.MaxWidth = e.NewSize.Width;
                _bilde.MaxHeight = e.NewSize.Height;
            };
            Bildeflate.Children.Add(_bildeRulle);

            _bildeRing = new ProgressRing { IsActive = false, Width = 36, Height = 36, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
            Bildeflate.Children.Add(_bildeRing);

            _bildeKnapper = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                Spacing = 6,
                HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Top,
                Margin = new Thickness(12),
            };
            _bildeKnapper.Children.Add(Bildeknapp("\uE74E", "Lagre", "Lagre bildet i Bilder-mappa", () => _ = LagreBildeAsync()));
            _bildeKnapper.Children.Add(Bildeknapp("\uE8C8", "Kopier", "Kopier bildet, så det kan limes inn et annet sted", () => _ = KopierBildeAsync()));
            _bildeKnapper.Children.Add(Bildeknapp("\uE711", "Lukk", "Lukk bildet (Esc)", () => LukkBilde()));
            Bildeflate.Children.Add(_bildeKnapper);

            _bildeNavn = new TextBlock
            {
                HorizontalAlignment = HorizontalAlignment.Left,
                VerticalAlignment = VerticalAlignment.Top,
                Margin = new Thickness(16, 18, 320, 0),
                TextWrapping = TextWrapping.Wrap,
                Opacity = 0.85,
            };
            Bildeflate.Children.Add(_bildeNavn);

            _bildeForrige = Pil("\uE76B", "Forrige bilde", HorizontalAlignment.Left, -1);
            _bildeNeste = Pil("\uE76C", "Neste bilde", HorizontalAlignment.Right, 1);
            Bildeflate.Children.Add(_bildeForrige);
            Bildeflate.Children.Add(_bildeNeste);
        }

        private static Button Bildeknapp(string glyf, string tekst, string hjelp, Action handling)
        {
            var innhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            innhold.Children.Add(new FontIcon { Glyph = glyf, FontSize = 14 });
            innhold.Children.Add(new TextBlock { Text = tekst });
            var knapp = new Button { Content = innhold };
            ToolTipService.SetToolTip(knapp, hjelp);
            knapp.Click += (_, _) => handling();
            return knapp;
        }

        private Button Pil(string glyf, string navn, HorizontalAlignment side, int retning)
        {
            var knapp = new Button
            {
                Width = 44,
                Height = 44,
                Padding = new Thickness(0),
                CornerRadius = new CornerRadius(22),
                HorizontalAlignment = side,
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(12),
                Content = new FontIcon { Glyph = glyf, FontSize = 16 },
            };
            ToolTipService.SetToolTip(knapp, navn);
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(knapp, navn);
            knapp.Click += (_, _) =>
            {
                if (_bildeRad != null && _bildeKonto != null && _bilder.Count > 0)
                {
                    int nr = (_bildeNr + retning + _bilder.Count) % _bilder.Count;
                    _ = VisBildeAsync(_bildeRad, _bildeKonto, _bilder[nr]);
                }
            };
            return knapp;
        }

        private void OppdaterBildepiler(bool vis)
        {
            Visibility piler = vis && _bilder.Count > 1 ? Visibility.Visible : Visibility.Collapsed;
            _bildeForrige!.Visibility = piler;
            _bildeNeste!.Visibility = piler;
        }

        /// <summary>Viser bildevedlegget over hele leseren. Kan det ikke vises som bilde, åpnes det som et vanlig vedlegg.</summary>
        private async Task VisBildeAsync(EpostRad rad, Account konto, AttachmentInfo vedlegg)
        {
            ByggBildeflate();
            int versjon = ++_bildeVersjon;
            _bildeRad = rad;
            _bildeKonto = konto;
            _bilder = (_innholdId == rad.Id && _innhold != null ? _innhold.Attachments : new[] { vedlegg }).Where(ErBilde).ToList();
            _bildeNr = Math.Max(0, _bilder.FindIndex(v => v.PartId == vedlegg.PartId));
            _bildeData = null;
            _bilde!.Source = null;
            string navn = string.IsNullOrWhiteSpace(vedlegg.Name) ? "Bilde" : vedlegg.Name;
            _bildeNavn!.Text = _bilder.Count > 1 ? navn + " · " + (_bildeNr + 1) + " av " + _bilder.Count : navn;
            _bildeKnapper!.Visibility = Visibility.Visible;
            _bildeNavn.Visibility = Visibility.Visible;
            OppdaterBildepiler(true);
            Bildeflate.Visibility = Visibility.Visible;
            _bildeRing!.IsActive = true;
            try
            {
                _bildeRulle!.ChangeView(0, 0, 1, true);
                byte[] data = await Epost.Tjeneste.DownloadAttachmentAsync(konto, rad.Epost, vedlegg.PartId);
                if (versjon != _bildeVersjon)
                {
                    return;
                }
                var kilde = new BitmapImage();
                using (var strom = new InMemoryRandomAccessStream())
                {
                    await strom.WriteAsync(data.AsBuffer());
                    strom.Seek(0);
                    await kilde.SetSourceAsync(strom);
                }
                if (versjon != _bildeVersjon)
                {
                    return;
                }
                _bildeData = data;
                _bilde.Source = kilde;
            }
            catch (Exception feil)
            {
                if (versjon == _bildeVersjon)
                {
                    LukkBilde();
                    Feilbanner.Vis("Vise bildet", feil, () => VisBildeAsync(rad, konto, vedlegg));
                }
            }
            finally
            {
                if (versjon == _bildeVersjon)
                {
                    _bildeRing.IsActive = false;
                }
            }
        }

        private AttachmentInfo? BildeSomVises => _bildeNr >= 0 && _bildeNr < _bilder.Count ? _bilder[_bildeNr] : null;

        private static string BildeFilnavn(AttachmentInfo vedlegg)
        {
            string navn = KladdLager.TryggtFilnavn(string.IsNullOrWhiteSpace(vedlegg.Name) ? "Bilde" : vedlegg.Name);
            if (Path.GetExtension(navn).Length == 0)
            {
                string type = (vedlegg.ContentType ?? "").ToLowerInvariant();
                navn += type.Contains("png") ? ".png" : type.Contains("gif") ? ".gif" : type.Contains("webp") ? ".webp" : ".jpg";
            }
            return navn;
        }

        /// <summary>Lagre: rett i Bilder-mappa, uten dialog. Bobla sier hva fila heter.</summary>
        private async Task LagreBildeAsync()
        {
            if (_bildeData is not byte[] data || BildeSomVises is not AttachmentInfo vedlegg)
            {
                return;
            }
            try
            {
                string mappe = Environment.GetFolderPath(Environment.SpecialFolder.MyPictures);
                if (string.IsNullOrEmpty(mappe))
                {
                    mappe = Appmapper.Nedlastinger;
                }
                string sti = LedigFilnavn(mappe, BildeFilnavn(vedlegg));
                await File.WriteAllBytesAsync(sti, data);
                Vedleggsvern.MerkFraInternett(sti);
                Melding?.Invoke(this, new Varsel("Lagret i Bilder som «" + Path.GetFileName(sti) + "»"));
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Lagre bildet", feil, LagreBildeAsync);
            }
        }

        /// <summary>Kopier: bildet legges på utklippstavla (via en fil i den midlertidige mappa), så det kan limes inn hvor som helst.</summary>
        private async Task KopierBildeAsync()
        {
            if (_bildeData is not byte[] data || BildeSomVises is not AttachmentInfo vedlegg)
            {
                return;
            }
            try
            {
                string mappe = Path.Combine(Path.GetTempPath(), "Brev", "bilde");
                Directory.CreateDirectory(mappe);
                string sti = Path.Combine(mappe, BildeFilnavn(vedlegg));
                await File.WriteAllBytesAsync(sti, data);
                StorageFile fil = await StorageFile.GetFileFromPathAsync(sti);
                var pakke = new DataPackage { RequestedOperation = DataPackageOperation.Copy };
                pakke.SetBitmap(RandomAccessStreamReference.CreateFromFile(fil));
                pakke.SetStorageItems(new IStorageItem[] { fil });
                Clipboard.SetContent(pakke);
                Clipboard.Flush();
                Melding?.Invoke(this, new Varsel("Bildet er kopiert"));
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Kopiere bildet", feil, KopierBildeAsync);
            }
        }
    }
}
