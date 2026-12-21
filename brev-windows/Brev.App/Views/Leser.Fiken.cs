using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Brev.Win.Views
{
    /// <summary>
    /// Fiken i leseren (som Brev på iPhone og Mac 21.12.2026): Claude Haiku avgjør om e-posten er et bilag
    /// (Edge-funksjonen brev-fiken-sjekk; svaret ligger i brev_fiken_vurdering og deles med iPhone og Mac). Da står
    /// kortet «Send til Fiken» over e-posten. Regninger for Lillebu eller Granholtet får i tillegg «Til Lillebu» /
    /// «Til Granholtet», som sender bilaget til hyttekomiteen (mottakeren fra brev_ehf_oppsett).
    /// Sendingen er en vanlig e-post med vedleggene, med «Sender · Angre» i bobla. Mens Haiku leser, vises ingenting.
    /// «Betal i Fiken» er ikke med på Windows: på iPhone og Mac er det hele føringssiden fra Regnskap-appen.
    /// </summary>
    public sealed partial class Leser
    {
        private sealed record Fikensvar(bool TilFiken, string? Type, bool Sikker, string? Hytte, bool VidereTilHytte, string? Grunn);

        private sealed record Hyttemottaker(string Hytte, string Navn, string Mottaker, string? MottakerNavn);

        /// <summary>Svarene fra Haiku per e-post (null = spurt, men ikke noe bilag), så hver e-post spørres én gang mens Brev er åpen.</summary>
        private static readonly Dictionary<string, Fikensvar?> Fikensvarene = new Dictionary<string, Fikensvar?>(StringComparer.Ordinal);

        /// <summary>Bilag som er sendt herfra eller står som sendt i databasen: nøkkel → hvor («Fiken», «Lillebu» …).</summary>
        private static readonly Dictionary<string, string> FikenSendt = new Dictionary<string, string>(StringComparer.Ordinal);

        private static List<Hyttemottaker>? _hytter;

        private static readonly string[] Bilagsord =
        {
            "faktura", "invoice", "kvittering", "kvitering", "utlegg", "refusjon", "regning", "purring", "betalingspåminnelse",
            "kontonr", "kontonummer", "tilbakebetal", "receipt", "reiseregning", "kreditnota",
        };

        private static bool ErBilagsfil(AttachmentInfo vedlegg)
        {
            string type = (vedlegg.ContentType ?? "").ToLowerInvariant();
            string navn = (vedlegg.Name ?? "").ToLowerInvariant();
            return type.Contains("pdf") || type.StartsWith("image/", StringComparison.Ordinal) || type.Contains("xml")
                || navn.EndsWith(".pdf") || navn.EndsWith(".xml");
        }

        private void ByggFiken(EpostRad rad, Account konto, MessageBody innhold, int versjon)
        {
            MessageSummary epost = rad.Epost;
            if (!Kontohenting.ErInnlogget || SpecialFolders.IsSpamName(epost.Folder) || !innhold.Attachments.Any(ErBilagsfil))
            {
                return;
            }
            // Verdt et KI-kall? Foreningens konto med bilagsfil, ellers bare når teksten snakker om faktura, kvittering o.l.
            string tekst = RenTekst(innhold, 4000);
            bool forening = konto.Email.EndsWith("@oslo.lokmann.no", StringComparison.OrdinalIgnoreCase);
            string sok = (epost.Subject + " " + tekst).ToLowerInvariant();
            if (!forening && !Bilagsord.Any(o => sok.Contains(o, StringComparison.Ordinal)))
            {
                return;
            }
            // Sendt av deg selv til andre: ikke et bilag du har fått
            if (Epost.Alle.Any(k => string.Equals(k.Email, epost.FromAddress, StringComparison.OrdinalIgnoreCase)))
            {
                return;
            }
            var plass = new StackPanel();
            Tillegg.Children.Add(plass);
            _ = HentFikenAsync(rad, konto, innhold, tekst, plass, versjon);
        }

        private async Task HentFikenAsync(EpostRad rad, Account konto, MessageBody innhold, string tekst, StackPanel plass, int versjon)
        {
            MessageSummary epost = rad.Epost;
            string nokkel = Epostnokkel(epost);
            if (!Fikensvarene.TryGetValue(nokkel, out Fikensvar? svar))
            {
                try
                {
                    var inn = new JsonObject
                    {
                        ["nokkel"] = nokkel,
                        ["message_id"] = epost.MessageId ?? "",
                        ["konto"] = konto.Email,
                        ["fra"] = epost.FromDisplay + " <" + epost.FromAddress + ">",
                        ["til"] = string.Join(", ", epost.To.Select(a => a.Address)),
                        ["emne"] = epost.Subject,
                        ["filnavn"] = string.Join(", ", innhold.Attachments.Select(a => a.Name)),
                        ["tekst"] = tekst,
                    };
                    using JsonDocument json = JsonDocument.Parse(await Kontohenting.Synk.FunksjonAsync("brev-fiken-sjekk", inn));
                    JsonElement rot = json.RootElement;
                    static bool Sann(JsonElement e, string navn) => e.TryGetProperty(navn, out JsonElement v) && v.ValueKind == JsonValueKind.True;
                    static string? Tekst(JsonElement e, string navn) =>
                        e.TryGetProperty(navn, out JsonElement v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
                    string? hytteNavn = Tekst(rot, "hytte");
                    svar = new Fikensvar(Sann(rot, "til_fiken"), Tekst(rot, "type"),
                        !(rot.TryGetProperty("sikker", out JsonElement sikker) && sikker.ValueKind == JsonValueKind.False),
                        string.IsNullOrWhiteSpace(hytteNavn) || hytteNavn == "ingen" ? null : hytteNavn, Sann(rot, "videre_til_hytte"), Tekst(rot, "grunn"));
                    Fikensvarene[nokkel] = svar;
                    if (svar.Hytte != null && svar.VidereTilHytte)
                    {
                        Hyttemerker.Sett(nokkel, svar.Hytte); // merket «Til Lillebu» på raden i lista
                    }
                }
                catch (Exception feil)
                {
                    // Stille (som iPhone/Mac: «svarer ikke Haiku …»): ingen knapp nå, neste åpning spør igjen. Står i app_feil.
                    Logg.Feil("Fiken-sjekken", feil);
                    Feillogg.Send("Fiken-sjekk", "Haiku-sjekken for Fiken feilet: " + Feiltekst.Norsk(feil),
                        new Dictionary<string, string> { ["tjeneste"] = "Claude (Fiken-sjekk)", ["kode"] = Feilbanner.Kode(feil), ["feil"] = feil.ToString() });
                    return;
                }
            }
            if (svar == null || versjon != _versjon)
            {
                return;
            }
            bool tilHytte = svar.Hytte != null && (svar.VidereTilHytte || !svar.Sikker);
            bool tilFiken = svar.TilFiken || (!svar.Sikker && svar.Hytte != null);
            if (!tilFiken && !tilHytte)
            {
                return;
            }

            // Står den som sendt i databasen (fra iPhone, Mac eller denne PC-en)?
            if (!FikenSendt.ContainsKey(nokkel))
            {
                try
                {
                    string sendt = (await Kontohenting.Synk.RpcAsync("brev_fiken_sendt_sjekk", new JsonObject { ["p_nokkel"] = nokkel })).Trim();
                    if (sendt.Length > 0 && sendt != "null")
                    {
                        FikenSendt[nokkel] = "Fiken";
                    }
                }
                catch (Exception feil)
                {
                    Logg.Feil("Sjekke om bilaget er sendt til Fiken", feil);
                }
                if (versjon != _versjon)
                {
                    return;
                }
            }
            Hyttemottaker? hytte = null;
            if (tilHytte)
            {
                hytte = (await HytterAsync()).FirstOrDefault(h => string.Equals(h.Hytte, svar.Hytte, StringComparison.OrdinalIgnoreCase));
                if (versjon != _versjon)
                {
                    return;
                }
            }
            plass.Children.Clear();
            plass.Children.Add(Fikenkort(rad, konto, innhold, svar, nokkel, tilFiken, hytte));
            Animasjon.TonInn(plass);
        }

        private static async Task<List<Hyttemottaker>> HytterAsync()
        {
            if (_hytter != null)
            {
                return _hytter;
            }
            var liste = new List<Hyttemottaker>();
            try
            {
                using JsonDocument json = JsonDocument.Parse(await Kontohenting.Synk.RpcAsync("brev_ehf_oppsett", new JsonObject()));
                if (json.RootElement.ValueKind == JsonValueKind.Object && json.RootElement.TryGetProperty("hytter", out JsonElement hytter)
                    && hytter.ValueKind == JsonValueKind.Array)
                {
                    foreach (JsonElement h in hytter.EnumerateArray())
                    {
                        static string Tekst(JsonElement e, string navn) =>
                            e.TryGetProperty(navn, out JsonElement v) && v.ValueKind == JsonValueKind.String ? v.GetString() ?? "" : "";
                        string mottaker = Tekst(h, "mottaker");
                        if (mottaker.Contains('@'))
                        {
                            liste.Add(new Hyttemottaker(Tekst(h, "hytte"), Tekst(h, "navn"), mottaker, Tekst(h, "mottaker_navn")));
                        }
                    }
                }
                _hytter = liste;
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente hyttekomiteene", feil); // Prøves igjen neste gang
            }
            return liste;
        }

        private UIElement Fikenkort(EpostRad rad, Account konto, MessageBody innhold, Fikensvar svar, string nokkel, bool tilFiken, Hyttemottaker? hytte)
        {
            var flate = new StackPanel { Spacing = 8 };
            var hode = new Grid { ColumnSpacing = 10 };
            hode.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            hode.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            hode.Children.Add(new FontIcon { Glyph = "\uE8C7", FontSize = 18, Foreground = new SolidColorBrush(Farger.Blaa), VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 2, 0, 0) });
            var tekster = new StackPanel { Spacing = 2 };
            string hva = svar.Type switch
            {
                "kvittering_utlegg" or "reiseregning" => "Utlegg med kvitteringer",
                "kontingentfordeling" => "Kontingentfordeling",
                "purring" => "Purring",
                _ => "Bilag",
            };
            tekster.Children.Add(new TextBlock { Text = hva + (svar.Sikker ? "" : " – Claude er usikker"), FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping = TextWrapping.Wrap });
            if (!string.IsNullOrWhiteSpace(svar.Grunn))
            {
                tekster.Children.Add(new TextBlock { Text = svar.Grunn!.Trim(), TextWrapping = TextWrapping.Wrap, Opacity = 0.8, FontSize = 13 });
            }
            Grid.SetColumn(tekster, 1);
            hode.Children.Add(tekster);
            flate.Children.Add(hode);

            var status = new TextBlock { FontSize = 12, TextWrapping = TextWrapping.Wrap, Foreground = new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x34, 0xC7, 0x59)), Visibility = Visibility.Collapsed };
            void VisStatus()
            {
                if (FikenSendt.TryGetValue(nokkel, out string? hvor))
                {
                    status.Text = "Sendt til " + hvor;
                    status.Visibility = Visibility.Visible;
                }
            }

            var knapper = new Flytpanel { Mellomrom = 6, Linjeavstand = 6 };
            if (tilFiken)
            {
                if (string.IsNullOrWhiteSpace(Innstillinger.Felles.FikenAdresse))
                {
                    // Første gang: adressen bilag sendes til i Fiken (lagres med en gang den er skrevet)
                    var adresse = new TextBox { PlaceholderText = "Fikens e-postadresse for bilag", MinWidth = 300 };
                    Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(adresse, "Fikens e-postadresse for bilag");
                    adresse.LostFocus += (_, _) =>
                    {
                        if (Adressebok.Tolk(adresse.Text) is EmailAddress a)
                        {
                            Innstillinger.Felles.FikenAdresse = a.Address;
                            Innstillinger.Felles.Lagre();
                        }
                    };
                    knapper.Children.Add(adresse);
                    Button send = Kortknapp("\uE724", "Send til Fiken", "Lagrer adressen og sender vedleggene til Fiken", blaa: true);
                    send.Click += (_, _) =>
                    {
                        if (Adressebok.Tolk(adresse.Text) is not EmailAddress a)
                        {
                            adresse.Header = "Skriv adressen bilag sendes til i Fiken (står i Fiken under Innboks)";
                            adresse.Focus(FocusState.Programmatic);
                            return;
                        }
                        Innstillinger.Felles.FikenAdresse = a.Address;
                        Innstillinger.Felles.Lagre();
                        _ = SendBilagAsync(send, rad, konto, innhold, nokkel, a.Address, "Fiken", VisStatus);
                    };
                    knapper.Children.Add(send);
                }
                else
                {
                    Button send = Kortknapp("\uE724", "Send til Fiken", "Sender vedleggene til " + Innstillinger.Felles.FikenAdresse, blaa: !FikenSendt.ContainsKey(nokkel));
                    send.Click += (_, _) => _ = SendBilagAsync(send, rad, konto, innhold, nokkel, Innstillinger.Felles.FikenAdresse!, "Fiken", VisStatus);
                    knapper.Children.Add(send);
                }
            }
            if (hytte != null)
            {
                string navn = string.IsNullOrWhiteSpace(hytte.Navn) ? hytte.Hytte : hytte.Navn;
                Button tilHytta = Kortknapp("\uE80F", "Til " + navn, "Sender vedleggene til hyttekomiteen (" + hytte.Mottaker + ")", blaa: !tilFiken);
                tilHytta.Click += (_, _) => _ = SendBilagAsync(tilHytta, rad, konto, innhold, nokkel + "|hytte", hytte.Mottaker, navn, VisStatus);
                knapper.Children.Add(tilHytta);
            }
            flate.Children.Add(knapper);
            flate.Children.Add(status);
            VisStatus();
            return Tilleggskort(flate);
        }

        /// <summary>
        /// Sender vedleggene i e-posten videre som en vanlig e-post (til Fiken eller hyttekomiteen). «Sender · Angre»
        /// står i bobla som ellers. Bilag til Fiken merkes som sendt i databasen når e-posten er levert.
        /// </summary>
        private async Task SendBilagAsync(Button knapp, EpostRad rad, Account konto, MessageBody innhold, string nokkel, string mottaker, string hvor, Action ferdig)
        {
            knapp.IsEnabled = false;
            try
            {
                MessageSummary epost = rad.Epost;
                bool fiken = hvor == "Fiken";
                var kladd = new Kladd
                {
                    KontoId = konto.Id,
                    Type = KladdType.Ny,
                    Til = new List<EmailAddress> { new EmailAddress(fiken ? "Fiken" : hvor, mottaker) },
                    Emne = epost.Subject.Length > 0 ? epost.Subject : "Bilag",
                    Tekst = "Bilag fra e-post.\n\nFra: " + epost.FromDisplay + " <" + epost.FromAddress + ">\nEmne: " + epost.Subject
                        + "\nMottatt: " + Datotekst.Lang(epost.Date),
                    Signatur = "",
                    Hoder = fiken
                        ? new Dictionary<string, string> { ["X-Brev-Fiken"] = "faktura", ["X-Brev-Fiken-Kilde"] = new string(nokkel.Where(c => c < 128 && !char.IsControl(c)).Take(200).ToArray()) }
                        : null,
                    FikenNokkel = fiken ? nokkel : null,
                };
                foreach (AttachmentInfo vedlegg in innhold.Attachments.Where(ErBilagsfil))
                {
                    byte[] data = await Epost.Tjeneste.DownloadAttachmentAsync(konto, epost, vedlegg.PartId);
                    kladd.Vedlegg.Add(await KladdLager.LeggVedAsync(kladd, string.IsNullOrWhiteSpace(vedlegg.Name) ? "Bilag" : vedlegg.Name, data, vedlegg.ContentType));
                }
                if (kladd.Vedlegg.Count == 0)
                {
                    throw new InvalidOperationException("Fant ingen vedlegg å sende.");
                }
                KladdLager.Lagre(kladd);
                Utsending.Send(kladd);
                FikenSendt[nokkel] = hvor;
                ferdig();
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Send til " + hvor, feil, () => SendBilagAsync(knapp, rad, konto, innhold, nokkel, mottaker, hvor, ferdig));
            }
            finally
            {
                knapp.IsEnabled = true;
            }
        }
    }
}
