using System.Net.Http;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Almanakk.Core;

public enum Endringsfelt { Tittel, Sted, Tid, Notat }

/// <param name="Valgt">Tas med når Tor trykker «Oppdater».</param>
public sealed record Hendelsesendring(Endringsfelt Felt, string Gammel, string Ny, DateTimeOffset? NyStart, DateTimeOffset? NySlutt, bool Valgt)
{
    public string Navn => Felt.ToString();
    /// <summary>Den gamle teksten strykes over. Notatet legges til, så der er den null.</summary>
    public string? Overstroket => Gammel == "" || Felt == Endringsfelt.Notat ? null : Gammel;
    public string Vist => Felt == Endringsfelt.Notat ? "+ " + Ny : Ny;
}

/// <summary>Ny info om en hendelse, funnet i en e-post av Brev.</summary>
public sealed record Endringsforslag(string Nokkel, string HendelseId, string KalenderId, Liste<Hendelsesendring> Endringer, string Emne, string Fra, string? ItemId, string? MessageId)
{
    public string Overskrift => $"Ny info i e-post fra {(Fra == "" ? "noen" : Fra)}";
    public string Undertekst => $"«{Emne}» · " + string.Join(", ", Endringer.Select(e => e.Navn.ToLowerInvariant()));
    public string? Epostlenke => string.IsNullOrEmpty(ItemId) && string.IsNullOrEmpty(MessageId) ? null
        : $"brev://epost?id={Uri.EscapeDataString(ItemId ?? "")}&mid={Uri.EscapeDataString(MessageId ?? "")}";

    public Endringsforslag Veksle(Endringsfelt f) => this with { Endringer = Endringer.Select(e => e.Felt == f ? e with { Valgt = !e.Valgt } : e).TilListe() };
}

public sealed partial class Kalenderlager
{
    /// <summary>Skriver de valgte linjene inn i hendelsen, uten å sende noe til deltakerne. Gir navnet på kalenderen.</summary>
    public async Task<string> OppdaterMedAsync(Hendelse h, IEnumerable<Hendelsesendring> endringer)
    {
        h = Hendelse(h.Id) ?? h;
        if (Kalender(h.KalenderNokkel) is not { } k) throw new GoogleFeil(GoogleFeiltype.Server, "Fant ikke kalenderen.");
        if (!KanEndres(h)) throw new GoogleFeil(GoogleFeiltype.Server, $"«{k.Navn}» kan ikke endres herfra.");
        var u = Utkast.Rediger(h);
        var felt = new JsonObject();
        foreach (var e in endringer.Where(e => e.Valgt))
            switch (e.Felt)
            {
                case Endringsfelt.Tittel: felt["summary"] = e.Ny; break;
                case Endringsfelt.Sted: felt["location"] = e.Ny; break;
                case Endringsfelt.Notat: felt["description"] = u.Notat.Trim() is { Length: > 0 } n ? n + "\n\n" + e.Ny : e.Ny; break;
                case Endringsfelt.Tid when e.NyStart is { } s && !h.HeleDagen:
                    // Klokkeslettet fra e-posten på dagen hendelsen har nå, med samme varighet
                    var kl = Tid.Lokal(s);
                    u.Start = Tid.Kl(h.Start, kl.Hour, kl.Minute);
                    u.Slutt = u.Start + TimeSpan.FromTicks(Math.Max((h.Slutt - h.Start).Ticks, TimeSpan.FromMinutes(15).Ticks));
                    var alle = GoogleKalender.Felt(u);
                    felt["start"] = alle["start"]!.DeepClone();
                    felt["end"] = alle["end"]!.DeepClone();
                    break;
            }
        if (felt.Count == 0) return k.Navn;
        SettLagret(await _google.EndreAsync(k, h.HendelseId, felt, false));
        Bygg();
        return k.Navn;
    }
}

/// <summary>Forslagene som vises i hendelsen, og svarene på dem (tabellen kalender_endringsforslag).</summary>
public sealed class Endringsliste(ISupabase server, Kalenderlager lager)
{
    private readonly Dictionary<string, IReadOnlyList<Endringsforslag>> _per = [];
    private readonly Dictionary<string, Task> _sendes = [];
    public event Action? Endret;

    public IReadOnlyList<Endringsforslag> For(Hendelse h) => lager.KanEndres(h) ? _per.GetValueOrDefault(h.HendelseId) ?? [] : [];

    public async Task HentAsync(Hendelse h)
    {
        if (!server.ErInnlogget) return;
        try
        {
            var svar = Js.Les(await server.SendAsync(HttpMethod.Get, "rest/v1/kalender_endringsforslag?select=*&status=eq.ny&event_id=eq." + Uri.EscapeDataString(h.HendelseId) + "&order=opprettet.desc"));
            Sett(h.HendelseId, svar.Rader().Select(Les).OfType<Endringsforslag>().ToList());
        }
        catch (SupabaseFeil) { /* forslagene er ekstra; de kommer neste gang */ }
    }

    private void Sett(string id, IReadOnlyList<Endringsforslag> liste)
    {
        if ((_per.GetValueOrDefault(id) ?? []).SequenceEqual(liste)) return;
        _per[id] = liste;
        Endret?.Invoke();
    }

    public void Fjern(Endringsforslag f) => Sett(f.HendelseId, (_per.GetValueOrDefault(f.HendelseId) ?? []).Where(x => x.Nokkel != f.Nokkel).ToList());

    internal static Endringsforslag? Les(JsonNode? r)
    {
        if (r.Str("nokkel") is not { } nokkel || r.Str("event_id") is not { } id) return null;
        var endringer = r.Rader("endringer").Select(e => e.Str("ny") is { } ny && (Endringsfelt?)(e.Str("felt") switch
            { "tittel" => Endringsfelt.Tittel, "sted" => Endringsfelt.Sted, "tid" => Endringsfelt.Tid, "notat" => Endringsfelt.Notat, _ => null }) is { } felt
                ? new Hendelsesendring(felt, e.Str("gammel") ?? "", ny, e.Tid("nyStart"), e.Tid("nySlutt"), e.Bool("valgt") ?? true) : null).OfType<Hendelsesendring>().TilListe();
        return endringer.Count == 0 ? null : new(nokkel, id, r.Str("kalender_id") ?? "", endringer, r.Str("emne") ?? "", r.Str("fra") ?? "", r.Str("item_id"), r.Str("message_id"));
    }

    /// <summary>«Oppdater». Gir teksten som vises før kortet lukkes, eller null når det ikke gikk (da står feilen i banneret).</summary>
    public async Task<string?> OppdaterAsync(Hendelse h, Endringsforslag f)
    {
        string navn;
        try { navn = await lager.OppdaterMedAsync(h, f.Endringer); }
        catch (GoogleFeil e)
        {
            lager.MeldFeil("Endringen kom ikke i kalenderen: " + Kalenderlager.Beskriv(e), e, sted: "endringsforslag");
            return null;
        }
        await SvarAsync(f, "oppdatert");
        return $"Oppdatert i «{navn}»";
    }

    /// <summary>Vises i kortet når ingen linjer er valgt.</summary>
    public const string VelgMinst = "Velg minst én linje, eller trykk Ikke nå.";
    public static bool KanOppdatere(Endringsforslag f) => f.Endringer.Any(e => e.Valgt);

    /// <summary>«Ikke nå» og «Sett». Kortet viser «Kvittert ut» med Angre i fem sekunder etter «Sett».</summary>
    public Task AvvisAsync(Endringsforslag f) => SvarAsync(f, "avvist");
    public Task AngreAsync(Endringsforslag f) => SvarAsync(f, "ny");

    private Task SvarAsync(Endringsforslag f, string status)
    {
        // Etter hverandre per forslag, ellers kan «avvist» komme fram etter «ny»
        var forrige = _sendes.GetValueOrDefault(f.Nokkel) ?? Task.CompletedTask;
        return _sendes[f.Nokkel] = Send();
        async Task Send()
        {
            await forrige;
            try
            {
                await server.SendAsync(HttpMethod.Patch, "rest/v1/kalender_endringsforslag?nokkel=eq." + Uri.EscapeDataString(f.Nokkel),
                    new JsonObject { ["status"] = status, ["endret"] = Js.Iso(DateTimeOffset.UtcNow) }.ToJsonString(Js.Valg), new Dictionary<string, string> { ["Prefer"] = "return=minimal" });
            }
            catch (SupabaseFeil e)
            {
                lager.MeldFeil(status == "ny" ? "Angringen ble ikke lagret, så forslaget blir borte neste gang." : "Svaret på endringsforslaget ble ikke lagret, så forslaget kan komme tilbake.",
                    e, "Supabase", "endringsforslag-svar");
            }
        }
    }
}
