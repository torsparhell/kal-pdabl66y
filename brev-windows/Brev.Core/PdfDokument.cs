using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

namespace Brev.Core;

/// <summary>Hvorfor en PDF ikke kan vises.</summary>
public enum PdfFeil
{
    /// <summary>Fila er ikke en PDF, eller den er ødelagt.</summary>
    Odelagt,
    /// <summary>PDF-en er låst med passord (eller passordet var feil).</summary>
    Passord,
    /// <summary>PDF-en bruker en sperre eller kryptering som ikke støttes.</summary>
    Sperret,
}

public sealed class PdfUnntak : Exception
{
    public PdfUnntak(PdfFeil type) : base("PDF-en kan ikke åpnes: " + type) => Type = type;

    public PdfFeil Type { get; }
}

/// <summary>Et rektangel på siden i punkter (1/72 tomme), målt fra øverste venstre hjørne slik siden vises.</summary>
public readonly record struct PdfFlate(double X, double Y, double Bredde, double Hoyde);

/// <summary>Et søketreff: siden (fra 0) og tegnene på den.</summary>
public readonly record struct PdfTreff(int Side, int Start, int Antall);

/// <summary>
/// En PDF lest med PDFium (Googles PDF-motor, uten JavaScript). Tegner sider som bilder, finner og kopierer tekst.
/// PDF-er er upålitelige: skript, lenker, handlinger og innebygde filer brukes aldri herfra.
/// PDFium tåler bare ett kall om gangen, så alt går gjennom én felles lås. Kan kalles fra hvilken tråd som helst.
/// </summary>
public sealed class PdfDokument : IDisposable
{
    private const string Bibliotek = "pdfium";
    private static readonly object Laas = new();
    private static bool _startet;

    /// <summary>Så mange sider holdes åpne samtidig.</summary>
    private const int MaksApne = 8;

    private readonly List<ApenSide> _apne = new();
    private IntPtr _dokument;
    private IntPtr _data;

    private sealed record ApenSide(int Nr, IntPtr Side, IntPtr Tekst);

    private PdfDokument(IntPtr dokument, IntPtr data)
    {
        _dokument = dokument;
        _data = data;
        var antall = FPDF_GetPageCount(dokument);
        var maal = new (double, double)[Math.Max(0, antall)];
        for (var i = 0; i < maal.Length; i++)
        {
            var ok = FPDF_GetPageSizeByIndexF(dokument, i, out var s) != 0 && s.Bredde > 1 && s.Hoyde > 1;
            maal[i] = ok ? (s.Bredde, s.Hoyde) : (595, 842);
        }
        Maal = maal;
    }

    /// <summary>Bredden og høyden på hver side, i punkter.</summary>
    public IReadOnlyList<(double Bredde, double Hoyde)> Maal { get; }

    public int AntallSider => Maal.Count;

    /// <summary>Begynner fila som en PDF? (Noen få byte søppel foran er lov.)</summary>
    public static bool ErPdf(ReadOnlySpan<byte> data) =>
        data[..Math.Min(data.Length, 1024)].IndexOf("%PDF-"u8) >= 0;

    /// <summary>Åpner PDF-en. Kaster <see cref="PdfUnntak"/> når den er ødelagt eller låst.</summary>
    public static PdfDokument Aapne(byte[] data, string? passord = null)
    {
        ArgumentNullException.ThrowIfNull(data);
        if (data.Length == 0) throw new PdfUnntak(PdfFeil.Odelagt);
        lock (Laas)
        {
            if (!_startet)
            {
                FPDF_InitLibrary();
                _startet = true;
            }
            var minne = Marshal.AllocHGlobal(data.Length); // PDFium leser herfra så lenge dokumentet er åpent
            Marshal.Copy(data, 0, minne, data.Length);
            var dokument = FPDF_LoadMemDocument64(minne, (nuint)data.Length, passord == null ? null : Encoding.UTF8.GetBytes(passord + "\0"));
            if (dokument != IntPtr.Zero)
            {
                var apnet = new PdfDokument(dokument, minne);
                if (apnet.AntallSider > 0) return apnet;
                apnet.Dispose();
                throw new PdfUnntak(PdfFeil.Odelagt);
            }
            var feil = FPDF_GetLastError();
            Marshal.FreeHGlobal(minne);
            throw new PdfUnntak(feil switch { 4 => PdfFeil.Passord, 5 => PdfFeil.Sperret, _ => PdfFeil.Odelagt });
        }
    }

    /// <summary>Siden som bilde på hvit bakgrunn (BGRA, 4 byte per punkt), eller null når den ikke kan tegnes.</summary>
    public byte[]? Tegn(int side, int bredde, int hoyde)
    {
        if (bredde <= 0 || hoyde <= 0) return null;
        lock (Laas)
        {
            if (Finn(side) is not ApenSide s) return null;
            var piksler = new byte[checked(bredde * hoyde * 4)];
            var feste = GCHandle.Alloc(piksler, GCHandleType.Pinned);
            try
            {
                var bilde = FPDFBitmap_CreateEx(bredde, hoyde, 4, feste.AddrOfPinnedObject(), bredde * 4);
                if (bilde == IntPtr.Zero) return null;
                FPDFBitmap_FillRect(bilde, 0, 0, bredde, hoyde, 0xFFFFFFFF);
                FPDF_RenderPageBitmap(bilde, s.Side, 0, 0, bredde, hoyde, 0, MedMerknader);
                FPDFBitmap_Destroy(bilde);
            }
            finally
            {
                feste.Free();
            }
            return piksler;
        }
    }

    /// <summary>Tegner siden rett på en Windows-enhet (skriveren). <paramref name="snu"/>: 90 grader med klokka. Bare på Windows.</summary>
    public void SkrivTil(IntPtr hdc, int side, int x, int y, int bredde, int hoyde, bool snu)
    {
        lock (Laas)
        {
            if (Finn(side) is ApenSide s) FPDF_RenderPage(hdc, s.Side, x, y, bredde, hoyde, snu ? 1 : 0, MedMerknader | ForUtskrift);
        }
    }

    public int AntallTegn(int side)
    {
        lock (Laas) return Finn(side) is ApenSide s ? Math.Max(0, FPDFText_CountChars(s.Tekst)) : 0;
    }

    /// <summary>Tegnet ved punktet (målt fra øverste venstre hjørne), eller -1 når det ikke er tekst der.</summary>
    public int TegnVed(int side, double x, double y, double slingring = 6)
    {
        lock (Laas)
        {
            if (Finn(side) is not ApenSide s) return -1;
            var (b, h) = Oppslag(side);
            if (FPDF_DeviceToPage(s.Side, 0, 0, b, h, 0, (int)Math.Round(x * Finhet), (int)Math.Round(y * Finhet), out var px, out var py) == 0) return -1;
            var nr = FPDFText_GetCharIndexAtPos(s.Tekst, px, py, slingring, slingring);
            return nr < 0 ? -1 : nr;
        }
    }

    public string Tekst(int side, int start, int antall)
    {
        if (antall <= 0 || start < 0) return "";
        lock (Laas)
        {
            if (Finn(side) is not ApenSide s) return "";
            antall = Math.Min(antall, FPDFText_CountChars(s.Tekst) - start);
            if (antall <= 0) return "";
            var ut = new ushort[antall + 1];
            var lest = FPDFText_GetText(s.Tekst, start, antall, ut);
            var tegn = new StringBuilder(antall);
            for (var i = 0; i < lest - 1 && i < ut.Length; i++)
            {
                var c = (char)ut[i];
                if (c is not ('\0' or '\uFFFE' or '\u0002')) tegn.Append(c); // myk bindestrek ved linjeskift
            }
            return tegn.ToString();
        }
    }

    /// <summary>Hvor tegnene står på siden: ett rektangel per linje.</summary>
    public IReadOnlyList<PdfFlate> Flater(int side, int start, int antall)
    {
        if (antall <= 0 || start < 0) return Array.Empty<PdfFlate>();
        lock (Laas)
        {
            if (Finn(side) is not ApenSide s) return Array.Empty<PdfFlate>();
            var (b, h) = Oppslag(side);
            var ut = new List<PdfFlate>();
            var n = FPDFText_CountRects(s.Tekst, start, antall);
            for (var i = 0; i < n; i++)
            {
                if (FPDFText_GetRect(s.Tekst, i, out var v, out var o, out var hoyre, out var u) == 0) continue;
                FPDF_PageToDevice(s.Side, 0, 0, b, h, 0, v, o, out var x1, out var y1);
                FPDF_PageToDevice(s.Side, 0, 0, b, h, 0, hoyre, u, out var x2, out var y2);
                ut.Add(new PdfFlate(Math.Min(x1, x2) / (double)Finhet, Math.Min(y1, y2) / (double)Finhet,
                    Math.Abs(x2 - x1) / (double)Finhet, Math.Abs(y2 - y1) / (double)Finhet));
            }
            return ut;
        }
    }

    /// <summary>
    /// Treffene på én side. Store og små bokstaver er like, og mellomrom i søket passer også til linjeskift. Letes her og
    /// ikke med PDFiums eget søk: på Windows skiller det mellom «Å» og «å».
    /// </summary>
    public IReadOnlyList<PdfTreff> Sok(int side, string sokt)
    {
        var ord = (sokt ?? "").Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
        if (ord.Length == 0) return Array.Empty<PdfTreff>();
        string tekst;
        lock (Laas)
        {
            if (Finn(side) is not ApenSide s) return Array.Empty<PdfTreff>();
            // Ett tegn her per tegn i PDFium, så plassene stemmer
            tekst = string.Create(Math.Max(0, FPDFText_CountChars(s.Tekst)), s.Tekst, (ut, t) =>
            {
                for (var i = 0; i < ut.Length; i++)
                {
                    var c = FPDFText_GetUnicode(t, i);
                    ut[i] = c is 0 or > char.MaxValue ? '\uFFFD' : (char)c;
                }
            });
        }
        return Regex.Matches(tekst, string.Join(@"\s+", ord.Select(Regex.Escape)), RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)
            .Take(5000).Select(m => new PdfTreff(side, m.Index, m.Length)).ToList();
    }

    public void Dispose()
    {
        lock (Laas)
        {
            foreach (var s in _apne) Lukk(s);
            _apne.Clear();
            if (_dokument != IntPtr.Zero) FPDF_CloseDocument(_dokument);
            _dokument = IntPtr.Zero;
            if (_data != IntPtr.Zero) Marshal.FreeHGlobal(_data);
            _data = IntPtr.Zero;
        }
    }

    // ---- Åpne sider ----

    // PDFium regner om til hele punkter: siden regnes som 100 ganger så stor, så ingenting rundes av
    private const int Finhet = 100;

    private (int B, int H) Oppslag(int side) =>
        ((int)Math.Round(Maal[side].Bredde * Finhet), (int)Math.Round(Maal[side].Hoyde * Finhet));

    private ApenSide? Finn(int nr)
    {
        if (_dokument == IntPtr.Zero || nr < 0 || nr >= AntallSider) return null;
        var plass = _apne.FindIndex(s => s.Nr == nr);
        if (plass >= 0)
        {
            var funnet = _apne[plass];
            _apne.RemoveAt(plass);
            _apne.Add(funnet);
            return funnet;
        }
        var side = FPDF_LoadPage(_dokument, nr);
        if (side == IntPtr.Zero) return null;
        var ny = new ApenSide(nr, side, FPDFText_LoadPage(side));
        _apne.Add(ny);
        if (_apne.Count > MaksApne)
        {
            Lukk(_apne[0]);
            _apne.RemoveAt(0);
        }
        return ny;
    }

    private static void Lukk(ApenSide s)
    {
        if (s.Tekst != IntPtr.Zero) FPDFText_ClosePage(s.Tekst);
        FPDF_ClosePage(s.Side);
    }

    // ---- PDFium ----

    private const int MedMerknader = 0x01;
    private const int ForUtskrift = 0x800;

    [StructLayout(LayoutKind.Sequential)]
    private struct Storrelse
    {
        public float Bredde;
        public float Hoyde;
    }

    [DllImport(Bibliotek)] private static extern void FPDF_InitLibrary();
    [DllImport(Bibliotek)] private static extern IntPtr FPDF_LoadMemDocument64(IntPtr data, nuint lengde, byte[]? passord);
    [DllImport(Bibliotek)] private static extern uint FPDF_GetLastError();
    [DllImport(Bibliotek)] private static extern void FPDF_CloseDocument(IntPtr dokument);
    [DllImport(Bibliotek)] private static extern int FPDF_GetPageCount(IntPtr dokument);
    [DllImport(Bibliotek)] private static extern int FPDF_GetPageSizeByIndexF(IntPtr dokument, int side, out Storrelse storrelse);
    [DllImport(Bibliotek)] private static extern IntPtr FPDF_LoadPage(IntPtr dokument, int side);
    [DllImport(Bibliotek)] private static extern void FPDF_ClosePage(IntPtr side);
    [DllImport(Bibliotek)] private static extern void FPDF_RenderPageBitmap(IntPtr bilde, IntPtr side, int x, int y, int b, int h, int snu, int flagg);
    [DllImport(Bibliotek)] private static extern void FPDF_RenderPage(IntPtr hdc, IntPtr side, int x, int y, int b, int h, int snu, int flagg);
    [DllImport(Bibliotek)] private static extern int FPDF_DeviceToPage(IntPtr side, int x, int y, int b, int h, int snu, int dx, int dy, out double px, out double py);
    [DllImport(Bibliotek)] private static extern int FPDF_PageToDevice(IntPtr side, int x, int y, int b, int h, int snu, double px, double py, out int dx, out int dy);
    [DllImport(Bibliotek)] private static extern IntPtr FPDFBitmap_CreateEx(int b, int h, int format, IntPtr start, int linje);
    [DllImport(Bibliotek)] private static extern void FPDFBitmap_FillRect(IntPtr bilde, int x, int y, int b, int h, uint farge);
    [DllImport(Bibliotek)] private static extern void FPDFBitmap_Destroy(IntPtr bilde);
    [DllImport(Bibliotek)] private static extern IntPtr FPDFText_LoadPage(IntPtr side);
    [DllImport(Bibliotek)] private static extern void FPDFText_ClosePage(IntPtr tekst);
    [DllImport(Bibliotek)] private static extern int FPDFText_CountChars(IntPtr tekst);
    [DllImport(Bibliotek)] private static extern int FPDFText_GetCharIndexAtPos(IntPtr tekst, double x, double y, double sx, double sy);
    [DllImport(Bibliotek)] private static extern int FPDFText_GetText(IntPtr tekst, int start, int antall, [Out] ushort[] ut);
    [DllImport(Bibliotek)] private static extern uint FPDFText_GetUnicode(IntPtr tekst, int nr);
    [DllImport(Bibliotek)] private static extern int FPDFText_CountRects(IntPtr tekst, int start, int antall);
    [DllImport(Bibliotek)] private static extern int FPDFText_GetRect(IntPtr tekst, int nr, out double v, out double o, out double h, out double u);
}
