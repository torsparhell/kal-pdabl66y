namespace Almanakk.Core;

/// <summary>Feilen i banneret øverst. Aldri en popup.</summary>
public sealed record Bannerfeil(string Tekst, string Tjeneste, string? Kode)
{
    /// <summary>«Google Kalender · feilkode HTTP 500».</summary>
    public string Overskrift => Kode == null ? Tjeneste : $"{Tjeneste} · feilkode {Kode}";
}

public sealed record SkjultHendelse(string Tittel, string Nokkel);
public sealed record SlettetHendelse(string Tittel, Guid OpId, Liste<Hendelse> Fjernet);
public sealed record FlyttetHendelse(string HendelseId, string KalenderNokkel, string Tittel, DateTimeOffset Fra, DateTimeOffset FraSlutt, DateTimeOffset Til);

/// <summary>Bobla nederst med «Angre».</summary>
public sealed record Angreboble(string Tekst, Action Angre);

/// <summary>Banneret og angrebobla. Skjermen tegner <see cref="Feil"/> og <see cref="Boble"/> når <see cref="Endret"/> kommer.</summary>
public sealed class Meldinger
{
    private Bannerfeil? _feil;
    private Angreboble? _boble;
    public event Action? Endret;

    /// <summary>En ny feil sier alltid fra, også når teksten er den samme som sist: Tor kan ha lukket banneret imens.</summary>
    public Bannerfeil? Feil { get => _feil; internal set { if (ReferenceEquals(_feil, value)) return; _feil = value; Endret?.Invoke(); } }
    public Angreboble? Boble { get => _boble; internal set { if (ReferenceEquals(_boble, value)) return; _boble = value; Endret?.Invoke(); } }

    /// <summary>Krysset i banneret.</summary>
    public void Lukk() => Feil = null;
}
