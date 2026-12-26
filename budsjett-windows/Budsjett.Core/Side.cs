using System.ComponentModel;

namespace Budsjett.Core;

/// <summary>
/// Grunnlaget for sidene. Siden henter på nytt når noe er endret, til den kastes (<see cref="Dispose"/> når den lukkes).
/// </summary>
public abstract class Side : Observerbar, IDisposable
{
    protected Side(Lager lager)
    {
        Lager = lager;
        lager.PropertyChanged += LagerEndret;
        lager.TransaksjonerEndret += Endret;
        lager.SkjultEndret += Skjult;
    }

    public Lager Lager { get; }

    private bool _laster;
    public bool Laster { get => _laster; protected set => Sett(ref _laster, value); }

    private bool _feilet;
    /// <summary>Ingenting er hentet, og siste forsøk feilet: vis «Prøv igjen» i stedet for et hjul som aldri stopper.</summary>
    public bool HentingFeilet { get => _feilet; protected set => Sett(ref _feilet, value); }

    public abstract Task LastAsync();

    /// <summary>Kjører hentingen med <see cref="Laster"/> og <see cref="HentingFeilet"/> satt. Feil vises i banneret.</summary>
    protected async Task HentAsync(Func<Task> f)
    {
        Laster = true;
        _igang++;
        try
        {
            await f();
            HentingFeilet = false;
        }
        catch (OperationCanceledException) { }
        catch (Exception e)
        {
            HentingFeilet = true;
            Lager.Vis(e, LastAsync, fraHenting: true);
        }
        finally { Laster = --_igang > 0; }
    }
    private int _igang;

    protected virtual void VedEndring() => Lager.Start(LastAsync);
    protected virtual void VedSkjult() { }
    protected virtual void VedLager(string navn) { }

    private void LagerEndret(object? s, PropertyChangedEventArgs e) => VedLager(e.PropertyName ?? "");
    private void Endret(object? s, EventArgs e) => VedEndring();
    private void Skjult(object? s, EventArgs e) => VedSkjult();

    public virtual void Dispose()
    {
        Lager.PropertyChanged -= LagerEndret;
        Lager.TransaksjonerEndret -= Endret;
        Lager.SkjultEndret -= Skjult;
        GC.SuppressFinalize(this);
    }
}

/// <summary>Et valg i en kategoriliste. Nøkkelen er kategoriens id, «o:» og kontoens id for en overføring, eller tom for ingen.</summary>
public sealed record Kategorivalg(string Nokkel, string Navn, string? Gruppe = null)
{
    private const string Overforing = "o:";
    public static string OverforingTil(string konto) => Overforing + konto;
    internal static string? Konto(string nokkel) => nokkel.StartsWith(Overforing, StringComparison.Ordinal) ? nokkel[Overforing.Length..] : null;
    internal static string? Kategori(string nokkel) => nokkel.Length == 0 || Konto(nokkel) != null ? null : nokkel;

    /// <summary>Alle kategoriene Tor kan velge, med gruppenavn som overskrift.</summary>
    internal static List<Kategorivalg> Liste(Lager lager, string? ingen = null, bool inntekt = true)
    {
        var ut = new List<Kategorivalg>();
        if (ingen != null) ut.Add(new("", ingen));
        if (inntekt && lager.InntektKategori is { } i) ut.Add(new(i.Id, Lager.InntektNavn));
        ut.AddRange(lager.Valgbare.SelectMany(g => g.Kategorier.Select(k => new Kategorivalg(k.Id, k.Navn, g.Gruppe.Navn))));
        return ut;
    }
}
