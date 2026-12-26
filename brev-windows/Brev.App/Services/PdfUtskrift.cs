using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// Skriver ut en PDF med Windows' egen utskriftsdialog, uten nettleser. PDFium tegner rett på skriveren, side for side,
    /// så teksten blir skarp og lange dokumenter ikke fyller minnet.
    /// </summary>
    public static class PdfUtskrift
    {
        /// <summary>
        /// Viser dialogen og skriver ut. Gir antall sider som ble sendt til skriveren, eller null når Tor avbrøt.
        /// Kalles fra vindustråden; selve utskriften går i bakgrunnen.
        /// </summary>
        public static async Task<int?> SkrivUtAsync(PdfDokument pdf, IntPtr vindu, string navn)
        {
            var valg = new PRINTDLG
            {
                lStructSize = (uint)Marshal.SizeOf<PRINTDLG>(),
                hwndOwner = vindu,
                Flags = PD_RETURNDC | PD_NOSELECTION | PD_USEDEVMODECOPIESANDCOLLATE,
                nFromPage = 1,
                nToPage = (ushort)Math.Min(pdf.AntallSider, ushort.MaxValue),
                nMinPage = 1,
                nMaxPage = (ushort)Math.Min(pdf.AntallSider, ushort.MaxValue),
                nCopies = 1,
            };
            bool ja = PrintDlg(ref valg);
            uint feil = ja ? 0 : CommDlgExtendedError();
            Frigjor(valg.hDevMode);
            Frigjor(valg.hDevNames);
            if (!ja)
            {
                return feil == 0 ? null : throw new InvalidOperationException("Utskriftsdialogen kunne ikke åpnes (kode " + feil + ").");
            }
            IntPtr hdc = valg.hDC;
            if (hdc == IntPtr.Zero)
            {
                throw new InvalidOperationException("Skriveren svarte ikke.");
            }
            int fra = 0;
            int til = pdf.AntallSider - 1;
            if ((valg.Flags & PD_PAGENUMS) != 0)
            {
                fra = Math.Clamp(valg.nFromPage - 1, 0, til);
                til = Math.Clamp(valg.nToPage - 1, fra, til);
            }
            try
            {
                await Task.Run(() => Skriv(pdf, hdc, navn, fra, til));
            }
            finally
            {
                DeleteDC(hdc);
            }
            return til - fra + 1;
        }

        private static void Skriv(PdfDokument pdf, IntPtr hdc, string navn, int fra, int til)
        {
            int flateB = GetDeviceCaps(hdc, HORZRES);
            int flateH = GetDeviceCaps(hdc, VERTRES);
            int dpiX = GetDeviceCaps(hdc, LOGPIXELSX);
            int dpiY = GetDeviceCaps(hdc, LOGPIXELSY);
            var jobb = new DOCINFO { cbSize = Marshal.SizeOf<DOCINFO>(), lpszDocName = navn };
            Krev(StartDoc(hdc, ref jobb) > 0);
            try
            {
                for (int side = fra; side <= til; side++)
                {
                    (double b, double h) = pdf.Maal[side];
                    // Liggende side på stående papir (og omvendt) snus, så den fyller arket
                    bool snu = (b > h) != (flateB > flateH) && Math.Abs(b - h) > 1;
                    if (snu)
                    {
                        (b, h) = (h, b);
                    }
                    double bredde = b / 72 * dpiX;
                    double hoyde = h / 72 * dpiY;
                    // Virkelig størrelse når den får plass, ellers krympes siden til det skriveren kan skrive på
                    double skala = Math.Min(1, Math.Min(flateB / bredde, flateH / hoyde));
                    int pb = (int)(bredde * skala);
                    int ph = (int)(hoyde * skala);
                    Krev(StartPage(hdc) > 0);
                    pdf.SkrivTil(hdc, side, (flateB - pb) / 2, (flateH - ph) / 2, pb, ph, snu);
                    Krev(EndPage(hdc) > 0);
                }
                Krev(EndDoc(hdc) > 0);
            }
            catch
            {
                AbortDoc(hdc);
                throw;
            }
        }

        private static void Krev(bool ok)
        {
            if (!ok)
            {
                throw new Win32Exception(Marshal.GetLastWin32Error(), "Skriveren tok ikke imot utskriften.");
            }
        }

        private static void Frigjor(IntPtr minne)
        {
            if (minne != IntPtr.Zero)
            {
                GlobalFree(minne);
            }
        }

        private const uint PD_PAGENUMS = 0x00000002;
        private const uint PD_NOSELECTION = 0x00000004;
        private const uint PD_RETURNDC = 0x00000100;
        private const uint PD_USEDEVMODECOPIESANDCOLLATE = 0x00040000;
        private const int HORZRES = 8;
        private const int VERTRES = 10;
        private const int LOGPIXELSX = 88;
        private const int LOGPIXELSY = 90;

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct PRINTDLG
        {
            public uint lStructSize;
            public IntPtr hwndOwner;
            public IntPtr hDevMode;
            public IntPtr hDevNames;
            public IntPtr hDC;
            public uint Flags;
            public ushort nFromPage;
            public ushort nToPage;
            public ushort nMinPage;
            public ushort nMaxPage;
            public ushort nCopies;
            public IntPtr hInstance;
            public IntPtr lCustData;
            public IntPtr lpfnPrintHook;
            public IntPtr lpfnSetupHook;
            public IntPtr lpPrintTemplateName;
            public IntPtr lpSetupTemplateName;
            public IntPtr hPrintTemplate;
            public IntPtr hSetupTemplate;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct DOCINFO
        {
            public int cbSize;
            [MarshalAs(UnmanagedType.LPWStr)] public string lpszDocName;
            [MarshalAs(UnmanagedType.LPWStr)] public string? lpszOutput;
            [MarshalAs(UnmanagedType.LPWStr)] public string? lpszDatatype;
            public uint fwType;
        }

        [DllImport("comdlg32.dll", EntryPoint = "PrintDlgW", CharSet = CharSet.Unicode, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool PrintDlg(ref PRINTDLG valg);

        [DllImport("comdlg32.dll")]
        private static extern uint CommDlgExtendedError();

        [DllImport("kernel32.dll")]
        private static extern IntPtr GlobalFree(IntPtr minne);

        [DllImport("gdi32.dll")]
        private static extern int GetDeviceCaps(IntPtr hdc, int hva);

        [DllImport("gdi32.dll", EntryPoint = "StartDocW", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern int StartDoc(IntPtr hdc, ref DOCINFO jobb);

        [DllImport("gdi32.dll", SetLastError = true)]
        private static extern int StartPage(IntPtr hdc);

        [DllImport("gdi32.dll", SetLastError = true)]
        private static extern int EndPage(IntPtr hdc);

        [DllImport("gdi32.dll", SetLastError = true)]
        private static extern int EndDoc(IntPtr hdc);

        [DllImport("gdi32.dll")]
        private static extern int AbortDoc(IntPtr hdc);

        [DllImport("gdi32.dll")]
        private static extern bool DeleteDC(IntPtr hdc);
    }
}
