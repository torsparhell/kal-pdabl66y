using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Threading.Tasks;
using Budsjett.Core;
using Felles.App;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Windows.Storage.Pickers;

namespace Budsjett.Win.Sider
{
    /// <summary>
    /// Kortfakturaen (PDF) leses på PC-programmet (Tor 2.1.2027). Det fordeler selv, erstatter den antatte fordelingen og
    /// oppdaterer gjetningen for neste regning. Vinduet sier hva som skjedde, og bare nye gjetninger skal bekreftes.
    /// </summary>
    internal static class Faktura
    {
        public static async Task VisAsync(Lager lager, XamlRoot rot, Func<Task> etterpaa)
        {
            var innhold = new StackPanel { Spacing = 8, MinWidth = 420 };
            var boks = new ContentDialog
            {
                XamlRoot = rot,
                RequestedTheme = ElementTheme.Dark,
                Title = "Kortfaktura",
                CloseButtonText = "Lukk",
                Content = new ScrollViewer { Content = innhold, MaxHeight = 560 },
            };
            JsonElement status = default, lest = default;
            string? feil = null;
            bool jobber = false;

            async Task KallAsync(string handling, JsonObject? body = null)
            {
                jobber = true;
                Tegn();
                try
                {
                    JsonElement d = (await lager.Api.KallAsync(handling, body)).Data;
                    feil = null;
                    if (handling == "faktura_les")
                    {
                        lest = d;
                    }
                    if (Har(d, "gjetninger"))
                    {
                        status = d;
                    }
                    else if (handling == "faktura_les")
                    {
                        status = (await lager.Api.KallAsync("faktura_status")).Data;
                    }
                    if (handling != "faktura_status")
                    {
                        await etterpaa();
                    }
                }
                catch (Exception e)
                {
                    feil = e.Message;
                }
                jobber = false;
                Tegn();
            }

            async Task VelgAsync()
            {
                var velger = new FileOpenPicker { SuggestedStartLocation = PickerLocationId.Downloads };
                velger.FileTypeFilter.Add(".pdf");
                WinRT.Interop.InitializeWithWindow.Initialize(velger, WinRT.Interop.WindowNative.GetWindowHandle(Appvert.Vindu));
                if (await velger.PickSingleFileAsync() is not { } fil)
                {
                    return;
                }
                try
                {
                    byte[] data = await File.ReadAllBytesAsync(fil.Path);
                    if (data.Length >= 12_000_000)
                    {
                        feil = "Fila er for stor";
                        Tegn();
                        return;
                    }
                    lest = default;
                    await KallAsync("faktura_les", new JsonObject { ["pdf"] = Convert.ToBase64String(data) });
                }
                catch (IOException)
                {
                    feil = "Fila kunne ikke åpnes";
                    Tegn();
                }
            }

            void Rad(string venstre, string hoyre) => innhold.Children.Add(Ui.Kolonner(12, new double[] { -1, 0 }, Ui.Tekst(venstre), Ui.Tall(hoyre)));
            void Topp(string tekst) => innhold.Children.Add(Ui.Overskrift(tekst, 15).Med(t => t.Margin = new Thickness(0, 8, 0, 0)));

            void Tegn()
            {
                innhold.Children.Clear();
                Button velg = Ui.Hovedknapp(jobber ? "PC-en leser" : "Velg PDF", () => lager.Kjor(VelgAsync), "\uE8A5");
                velg.IsEnabled = !jobber;
                innhold.Children.Add(velg);
                if (jobber)
                {
                    innhold.Children.Add(new ProgressBar { IsIndeterminate = true });
                }
                if (feil != null)
                {
                    innhold.Children.Add(Ui.Avsnitt(feil));
                }
                if (lest.ValueKind == JsonValueKind.Object)
                {
                    if (Sann(lest, "ikke_pdf"))
                    {
                        innhold.Children.Add(Ui.Avsnitt("Fila kunne ikke leses som PDF."));
                    }
                    else if (Tall(lest, "lest") == 0)
                    {
                        innhold.Children.Add(Ui.Avsnitt("Fant ingen kjøp i PDF-en. Ingenting er endret."));
                    }
                    else if (Sann(lest, "allerede"))
                    {
                        innhold.Children.Add(Ui.Avsnitt("Denne fakturaen er lest inn før. Ingenting er endret."));
                    }
                    else
                    {
                        bool fort = Sann(lest, "fort");
                        Topp((fort ? "Fordelt nå · " : "Lest · ") + Tall(lest, "lest") + " kjøp");
                        foreach (JsonElement d in Liste(lest, "fordeling"))
                        {
                            Rad(Tekst(d, "kategori"), Kr(Tall(d, "belop"), true));
                        }
                        innhold.Children.Add(Ui.Avsnitt(fort ? "✓ Den gamle gjetningen er erstattet." : "Ikke ført ennå. Fant ingen betaling som passer."));
                        if (fort && Math.Abs(Tall(lest, "sum") - Tall(lest, "betalt")) >= 1)
                        {
                            innhold.Children.Add(Ui.Avsnitt($"Fakturaen viser {Kr(Tall(lest, "sum"), true)}, betalt er {Kr(Tall(lest, "betalt"), true)}. Forskjellen står på egen del."));
                        }
                        if (lest.TryGetProperty("ki_svarte", out JsonElement ki) && ki.ValueKind == JsonValueKind.False)
                        {
                            innhold.Children.Add(Ui.Avsnitt("Lokal KI svarte ikke. Ukjente butikker står på Diverse."));
                        }
                    }
                }
                if (Liste(status, "gjetninger").Count > 0)
                {
                    Topp("Nye gjetninger å bekrefte");
                    List<KategoriInfo> kategorier = lager.Kategorier.Where(k => !k.Skjult && k.Spesial == null).ToList();
                    foreach (JsonElement g in Liste(status, "gjetninger"))
                    {
                        string butikk = Tekst(g, "butikk");
                        var valg = new ComboBox { ItemsSource = kategorier.Select(k => k.Navn).ToList(), Width = 220 };
                        valg.SelectedIndex = kategorier.FindIndex(k => k.Id == Tekst(g, "kategori_id"));
                        Button stemmer = Ui.Knapp("Stemmer", () =>
                        {
                            if (valg.SelectedIndex >= 0)
                            {
                                lager.Kjor(() => KallAsync("faktura_bekreft", new JsonObject { ["butikk"] = butikk, ["kategori_id"] = kategorier[valg.SelectedIndex].Id }));
                            }
                        }, "\uE73E", paa: !jobber);
                        Rad(butikk, Kr(Tall(g, "belop"), true));
                        innhold.Children.Add(Ui.Rad(8, valg, stemmer));
                    }
                }
                if (Liste(status, "venter_paa_betaling").Count > 0)
                {
                    Topp("Venter på betalingen");
                    foreach (JsonElement v in Liste(status, "venter_paa_betaling"))
                    {
                        Rad("Faktura", Kr(Tall(v, "sum"), true));
                    }
                    innhold.Children.Add(Ui.Avsnitt("Føres av seg selv når betalingen kommer fra banken."));
                }
                if (Liste(status, "neste").Count > 0)
                {
                    Topp("Neste regning gjettes slik");
                    foreach (JsonElement n in Liste(status, "neste"))
                    {
                        Rad(Tekst(n, "kategori"), Tall(n, "prosent") + " %");
                    }
                }
            }

            Tegn();
            lager.Kjor(() => KallAsync("faktura_status"));
            await boks.ShowAsync();
        }

        // PC-programmet svarer i kroner, appen viser øre
        private static string Kr(decimal kr, bool presis) => Fmt.Belop((long)Math.Round(kr * 100m), presis);

        private static bool Har(JsonElement d, string felt) => d.ValueKind == JsonValueKind.Object && d.TryGetProperty(felt, out _);

        private static bool Sann(JsonElement d, string felt) => d.ValueKind == JsonValueKind.Object && d.TryGetProperty(felt, out JsonElement v) && v.ValueKind == JsonValueKind.True;

        private static decimal Tall(JsonElement d, string felt) => d.ValueKind == JsonValueKind.Object && d.TryGetProperty(felt, out JsonElement v) && v.ValueKind == JsonValueKind.Number ? v.GetDecimal() : 0;

        private static string Tekst(JsonElement d, string felt) => d.ValueKind == JsonValueKind.Object && d.TryGetProperty(felt, out JsonElement v) ? v.GetString() ?? "" : "";

        private static List<JsonElement> Liste(JsonElement d, string felt) => d.ValueKind == JsonValueKind.Object && d.TryGetProperty(felt, out JsonElement v) && v.ValueKind == JsonValueKind.Array
            ? v.EnumerateArray().ToList() : new List<JsonElement>();
    }
}
