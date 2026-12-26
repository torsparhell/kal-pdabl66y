namespace Almanakk.Core;

/// <summary>
/// Det Tor holder på å skrive, i tilfelle appen lukkes. Én kladd om gangen, i ett døgn. «Lagre» og «Avbryt» glemmer den.
/// </summary>
/// <param name="oversett">Id-en hendelsen har nå, når den var ny og ikke sendt da kladden ble skrevet.</param>
public sealed class Kladdlager(string mappe, Func<DateTimeOffset>? klokke = null, Func<string, string>? oversett = null)
{
    private sealed record Kladd(string Nokkel, DateTimeOffset Lagret, Utkast? Grunnlag, Utkast Utkast, string Kalender);

    private readonly string _fil = Path.Combine(mappe, "hendelseskladd.json");
    private readonly Func<DateTimeOffset> _naa = klokke ?? (() => DateTimeOffset.Now);

    private string Naa(string nokkel) => nokkel == "ny" ? nokkel : oversett?.Invoke(nokkel) ?? nokkel;
    private static string Nokkel(Utkast u) => u.Eksisterende?.Id ?? "ny";
    /// <summary>Regelen til en serie hentes fra Google etterpå, så den er ikke med i sammenligningen.</summary>
    private static Utkast Kjerne(Utkast u) => u with { Eksisterende = null, GjentakelseHentet = false, Gjentakelse = u.Eksisterende?.Gjentas == true ? null : u.Gjentakelse };
    private static bool Tomt(Utkast u) => u.Tittel.Trim() == "" && u.Sted.Trim() == "" && u.Notat.Trim() == "" && u.Deltakere.Count == 0;

    internal static bool ErEndret(Utkast u, Utkast apnet) => u.Eksisterende != null ? !Kjerne(u).Likt(Kjerne(apnet)) : !Tomt(u);

    /// <summary>Kladden når den passer til det som åpnes. En ny hendelse med innhold (duplikat, kalenderfil) får aldri en gammel kladd.</summary>
    public (Utkast Utkast, string Kalender)? Hent(Utkast apnet)
    {
        if (Js.LesFil<Kladd>(_fil) is not { Utkast: { } k } l || Naa(l.Nokkel) != Naa(Nokkel(apnet)) || _naa() - l.Lagret >= TimeSpan.FromDays(1)) return null;
        if (apnet.Eksisterende == null ? !Tomt(apnet) : !Kjerne(apnet).Likt(l.Grunnlag)) return null;   // hendelsen er endret siden
        bool serie = apnet.Eksisterende?.Gjentas == true;
        return (k with
        {
            Id = apnet.Id, Eksisterende = apnet.Eksisterende, GjentakelseHentet = apnet.GjentakelseHentet, Gjentakelse = serie ? apnet.Gjentakelse : k.Gjentakelse,
        }, l.Kalender);
    }

    public void Lagre(Utkast u, Utkast apnet, string kalender)
    {
        if (!ErEndret(u, apnet)) { Glem(u); return; }
        Js.SkrivFil(_fil, new Kladd(Nokkel(u), _naa(), apnet.Eksisterende == null ? null : Kjerne(apnet), Kjerne(u), kalender));
    }

    /// <summary>Når Tor logger ut.</summary>
    public void Toem() => Js.SlettFil(_fil);

    public void Glem(Utkast u) { if (Js.LesFil<Kladd>(_fil) is { } k && Naa(k.Nokkel) == Naa(Nokkel(u))) Js.SlettFil(_fil); }
}
