using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;

namespace Budsjett.Core.Pc;

/// <summary>
/// Samme passkey som iPhone og Mac (<c>PCBudsjett.swift</c>), hentet gjennom Windows sitt eget vindu (webauthn.dll):
/// Tor skanner QR-koden med iPhone, og passkeyen gir en hemmelighet (PRF) som åpner budsjettet. Windows gjør den samme
/// omregningen av saltet som Apple (SHA-256 av «WebAuthn PRF», 0 og saltet), så hemmeligheten blir lik.
///
/// Strukturene følger webauthn.h fra Microsoft. Det eneste Windows-avhengige i motoren; ligger her så oppsettet av
/// strukturene kan prøves uten skjerm.
/// </summary>
public sealed class PasskeyNokkel : IPcNokkel
{
    /// <summary>Må være lik <c>Supabase.passkeySted</c> og saltet i PCBudsjett.swift. Endres de, blir hemmeligheten en annen.</summary>
    public const string Sted = "torsparhell.github.io";
    public const string Salt = "budsjett-lokal/v1";

    /// <summary>Første utgave av Windows-grensesnittet som kan bruke en telefon (hybrid) og ta imot saltet.</summary>
    public const uint MinsteApi = 6;

    private const uint Krevd = 1;               // brukeren skal bekreftes på telefonen; uten det blir hemmeligheten en annen
    private const uint Telefon = 2;             // WEBAUTHN_AUTHENTICATOR_ATTACHMENT_CROSS_PLATFORM: ikke PIN på denne PC-en
    private const uint Hybrid = 0x20;           // WEBAUTHN_CTAP_TRANSPORT_HYBRID

    private readonly Func<IntPtr> _vindu;
    private readonly PcKlient _pc;

    public PasskeyNokkel(Func<IntPtr> vindu, PcKlient pc)
    {
        _vindu = vindu;
        _pc = pc;
    }

    public void Avvist()
    {
        _pc.Valg.Passkey = null;   // feil passkey valgt: la Tor velge på nytt
        _pc.LagreValg();
    }

    public async Task<byte[]> HentAsync(CancellationToken avbryt = default)
    {
        var vindu = _vindu();      // leses på skjermens tråd
        var id = _pc.Valg.Passkey is { Length: > 0 } t ? Convert.FromBase64String(t) : null;
        var (brukt, hemmelighet) = await Task.Run(() => Spor(vindu, id, avbryt), CancellationToken.None).ConfigureAwait(false);
        if (id == null)
        {
            _pc.Valg.Passkey = Convert.ToBase64String(brukt);
            _pc.LagreValg();
        }
        return hemmelighet;
    }

    /// <summary>«Windows 10.0.19045 · webauthn 7», til feilmeldingene.</summary>
    public static string Utgave(uint api) => $"Windows {Environment.OSVersion.Version.ToString(3)} · webauthn {api}";

    internal static byte[] Klientdata(byte[] utfordring)
    {
        var b64 = Convert.ToBase64String(utfordring).TrimEnd('=').Replace('+', '-').Replace('/', '_');
        return Encoding.UTF8.GetBytes($"{{\"type\":\"webauthn.get\",\"challenge\":\"{b64}\",\"origin\":\"https://{Sted}\",\"crossOrigin\":false}}");
    }

    private static (byte[] Id, byte[] Hemmelighet) Spor(IntPtr vindu, byte[]? id, CancellationToken avbryt)
    {
        uint api;
        try { api = WebAuthNGetApiVersionNumber(); }
        catch (Exception e) when (e is DllNotFoundException or EntryPointNotFoundException)
        {
            throw new PcFeil("Denne Windows-utgaven kan ikke bruke passkey. Bruk reservekoden.", Utgave(0), indre: e);
        }
        if (api < MinsteApi) throw new PcFeil("Denne Windows-utgaven kan ikke bruke passkey på telefonen. Bruk reservekoden.", Utgave(api));

        using var m = new Minne();
        var klientdata = Klientdata(RandomNumberGenerator.GetBytes(32));
        var cd = new KlientData { Versjon = 1, Lengde = (uint)klientdata.Length, Data = m.Byte(klientdata), Hash = m.Tekst("SHA-256") };

        var salt = Encoding.UTF8.GetBytes(Salt);
        var verdier = new Saltverdier { Felles = m.Struktur(new Saltpar { LengdeEn = (uint)salt.Length, En = m.Byte(salt) }) };

        var avbrytId = Guid.Empty;
        var kanAvbrytes = WebAuthNGetCancellationId(out avbrytId) == 0;
        var valg = new Hentevalg
        {
            Versjon = api >= 8 ? 8u : api >= 7 ? 7u : 6u,
            Frist = 120_000,
            Tilknytning = Telefon,
            Bekreftelse = Krevd,
            Salt = m.Struktur(verdier),
            AvbrytId = kanAvbrytes ? m.Struktur(avbrytId) : IntPtr.Zero,
        };
        if (id != null)
        {
            var en = m.Struktur(new Passkey { Versjon = 1, Lengde = (uint)id.Length, Id = m.Byte(id), Type = m.Tekst("public-key"), Transport = Hybrid });
            valg.Tillatt = m.Struktur(new Passkeyliste { Antall = 1, Rader = m.Pekere(en) });
        }
        if (api >= 8)
        {
            valg.AntallHint = 1;
            valg.Hint = m.Pekere(m.Tekst("hybrid"));
        }

        using var stopp = avbryt.Register(() => { if (kanAvbrytes) WebAuthNCancelCurrentOperation(in avbrytId); });
        avbryt.ThrowIfCancellationRequested();
        var hr = WebAuthNAuthenticatorGetAssertion(vindu, Sted, in cd, in valg, out var peker);
        if (hr != 0)
        {
            // NTE_USER_CANCELLED og ERROR_CANCELLED: Tor lukket vinduet
            if (avbryt.IsCancellationRequested || hr == unchecked((int)0x80090036) || hr == unchecked((int)0x800704C7))
                throw new OperationCanceledException(avbryt);
            var navn = Marshal.PtrToStringUni(WebAuthNGetErrorName(hr)) ?? "ukjent";
            throw new PcFeil("Passkeyen kunne ikke brukes. Prøv igjen, eller bruk reservekoden.", $"{navn} 0x{hr:X8} · {Utgave(api)}");
        }
        try
        {
            var svar = Marshal.PtrToStructure<Svaret>(peker);
            var prf = svar.Versjon >= 3 && svar.Hemmelighet != IntPtr.Zero ? Marshal.PtrToStructure<Saltpar>(svar.Hemmelighet) : default;
            if (prf.LengdeEn != 32 || prf.En == IntPtr.Zero)
                throw new PcFeil("Windows fikk ingen nøkkel fra passkeyen (PRF). Bruk reservekoden.", "PRF mangler · " + Utgave(api));
            var hemmelighet = new byte[32];
            Marshal.Copy(prf.En, hemmelighet, 0, 32);
            Marshal.Copy(new byte[32], 0, prf.En, 32);
            var brukt = new byte[svar.Brukt.Lengde];
            Marshal.Copy(svar.Brukt.Id, brukt, 0, brukt.Length);
            return (brukt, hemmelighet);
        }
        finally { WebAuthNFreeAssertion(peker); }
    }

    /// <summary>Minnet Windows leser fra mens spørsmålet står.</summary>
    private sealed class Minne : IDisposable
    {
        private readonly List<IntPtr> _alt = new();
        private IntPtr Ta(int lengde) { var p = Marshal.AllocHGlobal(lengde); _alt.Add(p); return p; }
        public IntPtr Byte(byte[] b) { var p = Ta(b.Length); Marshal.Copy(b, 0, p, b.Length); return p; }
        public IntPtr Tekst(string t) { var p = Marshal.StringToHGlobalUni(t); _alt.Add(p); return p; }
        public IntPtr Struktur<T>(T verdi) where T : struct { var p = Ta(Marshal.SizeOf<T>()); Marshal.StructureToPtr(verdi, p, false); return p; }
        public IntPtr Pekere(params IntPtr[] pekere) { var p = Ta(pekere.Length * IntPtr.Size); Marshal.Copy(pekere, 0, p, pekere.Length); return p; }
        public void Dispose() { foreach (var p in _alt) Marshal.FreeHGlobal(p); _alt.Clear(); }
    }

    // ---- webauthn.h ----

    [StructLayout(LayoutKind.Sequential)]
    internal struct KlientData { public uint Versjon; public uint Lengde; public IntPtr Data; public IntPtr Hash; }

    [StructLayout(LayoutKind.Sequential)]
    internal struct Liste { public uint Antall; public IntPtr Rader; }

    /// <summary>WEBAUTHN_AUTHENTICATOR_GET_ASSERTION_OPTIONS til og med utgave 8.</summary>
    [StructLayout(LayoutKind.Sequential)]
    internal struct Hentevalg
    {
        public uint Versjon; public uint Frist;
        public Liste Gamle; public Liste Utvidelser;
        public uint Tilknytning; public uint Bekreftelse; public uint Flagg;
        public IntPtr U2fAppId; public IntPtr U2fBrukt;
        public IntPtr AvbrytId;
        public IntPtr Tillatt;
        public uint BlobValg; public uint BlobLengde; public IntPtr Blob;
        public IntPtr Salt;
        public int Privat;
        public IntPtr KobletEnhet;
        public int Autoutfyll;
        public uint JsonLengde; public IntPtr Json;
        public uint AntallHint; public IntPtr Hint;
    }

    [StructLayout(LayoutKind.Sequential)]
    internal struct Saltpar { public uint LengdeEn; public IntPtr En; public uint LengdeTo; public IntPtr To; }

    [StructLayout(LayoutKind.Sequential)]
    internal struct Saltverdier { public IntPtr Felles; public uint Antall; public IntPtr PerPasskey; }

    [StructLayout(LayoutKind.Sequential)]
    internal struct Passkey { public uint Versjon; public uint Lengde; public IntPtr Id; public IntPtr Type; public uint Transport; }

    [StructLayout(LayoutKind.Sequential)]
    internal struct Passkeyliste { public uint Antall; public IntPtr Rader; }

    [StructLayout(LayoutKind.Sequential)]
    internal struct BruktPasskey { public uint Versjon; public uint Lengde; public IntPtr Id; public IntPtr Type; }

    /// <summary>WEBAUTHN_ASSERTION til og med feltet med hemmeligheten (utgave 3).</summary>
    [StructLayout(LayoutKind.Sequential)]
    internal struct Svaret
    {
        public uint Versjon;
        public uint DataLengde; public IntPtr Data;
        public uint SignaturLengde; public IntPtr Signatur;
        public BruktPasskey Brukt;
        public uint BrukerLengde; public IntPtr Bruker;
        public Liste Utvidelser;
        public uint BlobLengde; public IntPtr Blob; public uint BlobStatus;
        public IntPtr Hemmelighet;
    }

    [DllImport("webauthn.dll")]
    private static extern uint WebAuthNGetApiVersionNumber();

    [DllImport("webauthn.dll")]
    private static extern int WebAuthNAuthenticatorGetAssertion(IntPtr vindu, [MarshalAs(UnmanagedType.LPWStr)] string sted,
        in KlientData data, in Hentevalg valg, out IntPtr svar);

    [DllImport("webauthn.dll")]
    private static extern void WebAuthNFreeAssertion(IntPtr svar);

    [DllImport("webauthn.dll")]
    private static extern int WebAuthNGetCancellationId(out Guid id);

    [DllImport("webauthn.dll")]
    private static extern int WebAuthNCancelCurrentOperation(in Guid id);

    [DllImport("webauthn.dll")]
    private static extern IntPtr WebAuthNGetErrorName(int hr);
}
