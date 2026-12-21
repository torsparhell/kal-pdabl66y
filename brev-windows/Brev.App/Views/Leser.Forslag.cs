using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Xaml.Controls;

namespace Brev.Win.Views
{
    /// <summary>
    /// Blå ✦ «Claude har forslag» (som Brev iPhone/Mac): Claude har foreslått et gjøremål for e-posten (brev_forslag).
    /// ✦-knappen i leseren blir blå, og menyen har «Legg til i Gjøreliste» og «Avvis forslaget». Lagt til: knappen
    /// blir grønn som for andre gjøremål, med Angre i bobla.
    /// </summary>
    public sealed partial class Leser
    {
        /// <summary>Forslaget Claude har til e-posten (felt som i gjøremål: t = tittel, w = beskrivelse, p, c, d).</summary>
        private sealed record Gjoremalforslag(string Id, string MessageId, string Tittel, string? Beskrivelse, JsonObject Felt);

        private Gjoremalforslag? _forslag;

        private async Task HentForslagAsync(EpostRad rad, int versjon)
        {
            _forslag = null;
            try
            {
                var ider = new JsonArray();
                foreach (string id in SamtaleIder().Distinct())
                {
                    ider.Add(id);
                }
                if (ider.Count == 0)
                {
                    return;
                }
                string svar = await Kontohenting.Synk.RpcAsync("brev_forslag", new JsonObject { ["p_token"] = null, ["p_mids"] = ider });
                if (versjon != _versjon || !ReferenceEquals(rad, _apen))
                {
                    return;
                }
                using JsonDocument json = JsonDocument.Parse(svar);
                if (json.RootElement.ValueKind != JsonValueKind.Array)
                {
                    return;
                }
                foreach (JsonElement e in json.RootElement.EnumerateArray())
                {
                    if (e.ValueKind != JsonValueKind.Object || !e.TryGetProperty("forslag", out JsonElement f) || f.ValueKind != JsonValueKind.Object)
                    {
                        continue;
                    }
                    string id = e.TryGetProperty("id", out JsonElement i) && i.ValueKind == JsonValueKind.String ? i.GetString() ?? "" : "";
                    string mid = e.TryGetProperty("message_id", out JsonElement m) && m.ValueKind == JsonValueKind.String ? m.GetString() ?? "" : "";
                    string tittel = f.TryGetProperty("t", out JsonElement t) && t.ValueKind == JsonValueKind.String ? (t.GetString() ?? "").Trim() : "";
                    string? beskrivelse = f.TryGetProperty("w", out JsonElement w) && w.ValueKind == JsonValueKind.String ? w.GetString() : null;
                    if (id.Length == 0 || tittel.Length == 0 || JsonNode.Parse(f.GetRawText()) is not JsonObject felt)
                    {
                        continue;
                    }
                    _forslag = new Gjoremalforslag(id, mid, tittel, beskrivelse, felt);
                    break;
                }
                OppdaterGjoremalKnapp();
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente forslag fra Claude", feil); // Stille: ✦ virker som før uten
            }
        }

        /// <summary>Menyen på ✦ når Claude har et forslag og e-posten ikke har noe gjøremål ennå.</summary>
        private void FyllForslagMeny(EpostRad rad, Gjoremalforslag forslag)
        {
            GjoremalMeny.Items.Add(new MenuFlyoutItem
            {
                Text = "Claude foreslår: " + forslag.Tittel,
                IsEnabled = false,
                Icon = new FontIcon { Glyph = "\uE734" },
            });
            GjoremalMeny.Items.Add(new MenuFlyoutSeparator());
            GjoremalMeny.Items.Add(Menypunkt("Legg til i Gjøreliste", "\uE710", "", () => _ = LeggTilForslagAsync(rad, forslag)));
            GjoremalMeny.Items.Add(Menypunkt("Avvis forslaget", "\uE711", "", () => AvvisForslag(forslag)));
            GjoremalMeny.Items.Add(new MenuFlyoutSeparator());
            GjoremalMeny.Items.Add(Menypunkt("Lag eget gjøremål", "\uE73E", "", () => Be(LeserHandling.LagGjoremal, rad)));
        }

        private async Task LeggTilForslagAsync(EpostRad rad, Gjoremalforslag forslag)
        {
            try
            {
                MessageSummary e = rad.Epost;
                var oppgave = (JsonObject)forslag.Felt.DeepClone();
                string mid = (forslag.MessageId.Length > 0 ? forslag.MessageId : e.MessageId ?? "").Trim();
                if (mid.Length > 0)
                {
                    // E-posten som kilde, som på iPhone/Mac: da finner ✦-knappen gjøremålet igjen
                    oppgave["src"] = new JsonArray
                    {
                        new JsonObject
                        {
                            ["k"] = "e-post",
                            ["t"] = "«" + (e.Subject.Length > 0 ? e.Subject : forslag.Tittel) + "»",
                            ["mid"] = mid.StartsWith('<') ? mid : "<" + mid + ">",
                            ["who"] = e.FromDisplay,
                            ["at"] = e.Date.ToLocalTime().ToString("d.M 'kl.' HH:mm", System.Globalization.CultureInfo.GetCultureInfo("nb-NO")),
                            ["konto"] = Epost.Finn(e.AccountId)?.Email,
                        },
                    };
                }
                string svar = await Kontohenting.Synk.RpcAsync("brev_lag_oppgave",
                    new JsonObject { ["p_token"] = null, ["p_oppgave"] = oppgave, ["p_forslag_id"] = forslag.Id });
                string? nyId = null;
                using (JsonDocument json = JsonDocument.Parse(svar))
                {
                    if (json.RootElement.ValueKind == JsonValueKind.Object && json.RootElement.TryGetProperty("id", out JsonElement i) && i.ValueKind == JsonValueKind.String)
                    {
                        nyId = i.GetString();
                    }
                }
                _forslag = null;
                Action? angre = null;
                if (nyId is string laget)
                {
                    angre = () => _ = AngreForslagAsync(laget);
                }
                Melding?.Invoke(this, new Varsel("Lagt i Gjøreliste: " + forslag.Tittel, angre, 8));
                OppdaterGjoremal();
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Legg til forslaget", feil, () => LeggTilForslagAsync(rad, forslag));
            }
        }

        private async Task AngreForslagAsync(string id)
        {
            try
            {
                await Kontohenting.Synk.SlettGjoremalAsync(id);
                OppdaterGjoremal();
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Gjøremål: angre", feil, () => AngreForslagAsync(id));
            }
        }

        /// <summary>
        /// «Avvis forslaget»: borte med en gang, med Angre i bobla. Serveren får beskjed først når angrefristen er ute
        /// (7 sekunder), så Angre bare setter forslaget tilbake der det sto.
        /// </summary>
        private void AvvisForslag(Gjoremalforslag forslag)
        {
            if (ReferenceEquals(_forslag, forslag))
            {
                _forslag = null;
                OppdaterGjoremalKnapp();
            }
            bool angret = false;
            Microsoft.UI.Dispatching.DispatcherQueueTimer klokke = DispatcherQueue.CreateTimer();
            klokke.Interval = TimeSpan.FromSeconds(7);
            klokke.IsRepeating = false;
            klokke.Tick += (_, _) =>
            {
                klokke.Stop();
                if (!angret)
                {
                    _ = AvvisPaaServerenAsync(forslag);
                }
            };
            klokke.Start();
            Melding?.Invoke(this, new Varsel("Forslaget er avvist", () =>
            {
                angret = true;
                klokke.Stop();
                // Samme e-post står fortsatt åpen uten gjøremål: forslaget (og den blå ✦) tilbake
                if (_forslag == null && _gjoremal.Count == 0 && SamtaleIder().Contains(forslag.MessageId))
                {
                    _forslag = forslag;
                    OppdaterGjoremalKnapp();
                }
            }, 6));
        }

        private async Task AvvisPaaServerenAsync(Gjoremalforslag forslag)
        {
            try
            {
                await Kontohenting.Synk.RpcAsync("brev_avvis_forslag", new JsonObject { ["p_token"] = null, ["p_id"] = forslag.Id });
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Avvis forslaget", feil, () => AvvisPaaServerenAsync(forslag));
            }
        }
    }
}
