using System;
using System.Collections.Concurrent;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Runtime.Versioning;
using System.Text;

namespace Felles.Core;

/// <summary>Trygt lager for det som ikke skal ligge i en fil (innloggingen). Verdiene logges aldri.</summary>
public interface IHemmeligheter
{
    /// <summary>Verdien for nøkkelen, eller null når den ikke finnes.</summary>
    string? Hent(string nokkel);
    void Sett(string nokkel, string verdi);
    void Slett(string nokkel);
}

/// <summary>Lager som bare lever i minnet (til tester og prøveappen).</summary>
public sealed class MinneHemmeligheter : IHemmeligheter
{
    private readonly ConcurrentDictionary<string, string> _verdier = new(StringComparer.Ordinal);

    public string? Hent(string nokkel) => _verdier.TryGetValue(nokkel, out var verdi) ? verdi : null;
    public void Sett(string nokkel, string verdi) => _verdier[nokkel] = verdi;
    public void Slett(string nokkel) => _verdier.TryRemove(nokkel, out _);
}

/// <summary>
/// Windows' Legitimasjonsbehandling (Credential Manager) for innlogget bruker, direkte gjennom Win32.
/// Hver hemmelighet heter «&lt;appnavn&gt;/&lt;nøkkel&gt;», så appene aldri deler innlogging med hverandre eller med Brev.
/// </summary>
[SupportedOSPlatform("windows")]
public sealed class WindowsHemmeligheter : IHemmeligheter
{
    private const uint CRED_TYPE_GENERIC = 1;
    private const uint CRED_PERSIST_LOCAL_MACHINE = 2;
    private const int ERROR_NOT_FOUND = 1168;
    private const int MaksBytes = 5 * 512; // CRED_MAX_CREDENTIAL_BLOB_SIZE

    private readonly string _app;
    private readonly Action<string>? _logg;

    /// <param name="app">Appens faste navn uten mellomrom, for eksempel «Gjoremal». Bytt det aldri: da er innloggingen borte.</param>
    public WindowsHemmeligheter(string app, Action<string>? logg = null)
    {
        if (string.IsNullOrWhiteSpace(app) || app.Contains('/'))
            throw new ArgumentException("Appnavnet må være satt og kan ikke inneholde «/».", nameof(app));
        _app = app.Trim();
        _logg = logg;
    }

    internal string Fulltnavn(string nokkel) => _app + "/" + nokkel;

    public string? Hent(string nokkel)
    {
        if (!CredRead(Fulltnavn(nokkel), CRED_TYPE_GENERIC, 0, out IntPtr peker))
        {
            int kode = Marshal.GetLastWin32Error();
            if (kode != ERROR_NOT_FOUND) _logg?.Invoke("Fikk ikke lest fra Legitimasjonsbehandling (feilkode " + kode + ").");
            return null;
        }
        try
        {
            CREDENTIAL cred = Marshal.PtrToStructure<CREDENTIAL>(peker);
            if (cred.CredentialBlob == IntPtr.Zero || cred.CredentialBlobSize == 0) return "";
            var bytes = new byte[cred.CredentialBlobSize];
            Marshal.Copy(cred.CredentialBlob, bytes, 0, bytes.Length);
            return Encoding.UTF8.GetString(bytes);
        }
        finally
        {
            CredFree(peker);
        }
    }

    public void Sett(string nokkel, string verdi)
    {
        byte[] bytes = Encoding.UTF8.GetBytes(verdi ?? "");
        if (bytes.Length > MaksBytes)
            throw new InvalidOperationException("Hemmeligheten er for lang til å lagres i Windows' legitimasjonsbehandling.");

        IntPtr blob = Marshal.AllocHGlobal(Math.Max(bytes.Length, 1));
        try
        {
            Marshal.Copy(bytes, 0, blob, bytes.Length);
            var cred = new CREDENTIAL
            {
                Type = CRED_TYPE_GENERIC,
                TargetName = Fulltnavn(nokkel),
                CredentialBlobSize = (uint)bytes.Length,
                CredentialBlob = blob,
                Persist = CRED_PERSIST_LOCAL_MACHINE,
                UserName = _app,
            };
            if (!CredWrite(ref cred, 0))
                throw new Win32Exception(Marshal.GetLastWin32Error(), "Kunne ikke lagre i Windows' legitimasjonsbehandling.");
        }
        finally
        {
            // Ikke la hemmeligheten ligge igjen i minnet lenger enn nødvendig
            for (int i = 0; i < bytes.Length; i++) Marshal.WriteByte(blob, i, 0);
            Marshal.FreeHGlobal(blob);
        }
    }

    public void Slett(string nokkel)
    {
        if (CredDelete(Fulltnavn(nokkel), CRED_TYPE_GENERIC, 0)) return;
        int kode = Marshal.GetLastWin32Error();
        if (kode != ERROR_NOT_FOUND) _logg?.Invoke("Kunne ikke slette fra Legitimasjonsbehandling (feilkode " + kode + ").");
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct CREDENTIAL
    {
        public uint Flags;
        public uint Type;
        public string TargetName;
        public string? Comment;
        public System.Runtime.InteropServices.ComTypes.FILETIME LastWritten;
        public uint CredentialBlobSize;
        public IntPtr CredentialBlob;
        public uint Persist;
        public uint AttributeCount;
        public IntPtr Attributes;
        public string? TargetAlias;
        public string? UserName;
    }

    [DllImport("advapi32.dll", EntryPoint = "CredReadW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CredRead(string target, uint type, uint reservedFlag, out IntPtr credential);

    [DllImport("advapi32.dll", EntryPoint = "CredWriteW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CredWrite([In] ref CREDENTIAL credential, uint flags);

    [DllImport("advapi32.dll", EntryPoint = "CredDeleteW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CredDelete(string target, uint type, uint flags);

    [DllImport("advapi32.dll", SetLastError = false)]
    private static extern void CredFree(IntPtr buffer);
}
