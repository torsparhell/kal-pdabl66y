using System;
using System.IO;
using System.Runtime.InteropServices;

namespace Brev.Win.Services
{
    /// <summary>
    /// Brev i systemkurven (Tor 19.12.2026): X på hovedvinduet skjuler Brev i stedet for å avslutte, og ikonet
    /// står nede til høyre på oppgavelinja. Venstreklikk henter fram vinduet; høyreklikk gir «Åpne Brev» og
    /// «Avslutt Brev». Bare «Avslutt Brev» (og oppgraderingsknappen) avslutter Brev helt.
    ///
    /// Ren Win32 (Shell_NotifyIcon) uten ekstra pakker. Meldingene fra ikonet tas imot ved å koble seg på
    /// hovedvinduets egen vindusprosedyre (SetWindowSubclass), som virker også når vinduet er skjult.
    /// </summary>
    internal static class Systemkurv
    {
        private const uint IkonId = 1;
        private const uint WM_APP_KURV = 0x8000 + 41; // WM_APP + 41
        private const uint WM_LBUTTONUP = 0x0202;
        private const uint WM_LBUTTONDBLCLK = 0x0203;
        private const uint WM_RBUTTONUP = 0x0205;
        private const uint WM_QUERYENDSESSION = 0x0011;
        private const uint WM_ENDSESSION = 0x0016;
        private const uint WM_NULL = 0x0000;

        private const uint NIM_ADD = 0, NIM_DELETE = 2;
        private const uint NIF_MESSAGE = 0x1, NIF_ICON = 0x2, NIF_TIP = 0x4;

        private const uint MF_STRING = 0x0, MF_SEPARATOR = 0x800, MF_DEFAULT = 0x1000;
        private const uint TPM_RETURNCMD = 0x0100, TPM_RIGHTBUTTON = 0x0002, TPM_BOTTOMALIGN = 0x0020;
        private const uint ValgApne = 1, ValgAvslutt = 2;

        private static IntPtr _hwnd;
        private static IntPtr _ikon;
        private static uint _taskbarCreated;
        private static SubclassProc? _proc; // holdes i live så den ikke ryddes bort
        private static Action? _visVinduet;
        private static Action? _avslutt;

        /// <summary>Sann når Brev skal avslutte helt (Avslutt Brev, oppgradering, Windows logger av).</summary>
        public static bool Avslutter { get; set; }

        /// <summary>Sann fra Windows spør om å få logge av til svaret kommer (WM_ENDSESSION).</summary>
        private static bool _avlogging;

        /// <summary>Legger ikonet i systemkurven. Kalles én gang når hovedvinduet er laget.</summary>
        public static void Start(IntPtr hwnd, Action visVinduet, Action avslutt)
        {
            _hwnd = hwnd;
            _visVinduet = visVinduet;
            _avslutt = avslutt;
            try
            {
                _taskbarCreated = RegisterWindowMessage("TaskbarCreated");
                _proc = Vindusprosedyre;
                SetWindowSubclass(hwnd, _proc, (UIntPtr)41, UIntPtr.Zero);

                string fil = Path.Combine(AppContext.BaseDirectory, "Assets", "Brev.ico");
                const uint IMAGE_ICON = 1, LR_LOADFROMFILE = 0x10;
                int storrelse = GetSystemMetrics(49); // SM_CXSMICON
                _ikon = File.Exists(fil)
                    ? LoadImage(IntPtr.Zero, fil, IMAGE_ICON, storrelse, storrelse, LR_LOADFROMFILE)
                    : IntPtr.Zero;

                LeggTilIkon();
            }
            catch (Exception feil)
            {
                // Uten ikon i kurven må X avslutte som før, ellers kommer Tor ikke tilbake til vinduet.
                Avslutter = true;
                Logg.Feil("Ikonet i systemkurven", feil);
            }
        }

        /// <summary>Tar ikonet bort (når Brev avslutter), så det ikke blir stående igjen.</summary>
        public static void Stopp()
        {
            if (_hwnd == IntPtr.Zero)
            {
                return;
            }
            try
            {
                NOTIFYICONDATA data = NyData();
                Shell_NotifyIcon(NIM_DELETE, ref data);
                if (_proc != null)
                {
                    RemoveWindowSubclass(_hwnd, _proc, (UIntPtr)41);
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Fjerne ikonet i systemkurven", feil);
            }
            _hwnd = IntPtr.Zero;
        }

        private static void LeggTilIkon()
        {
            NOTIFYICONDATA data = NyData();
            data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
            data.uCallbackMessage = WM_APP_KURV;
            data.hIcon = _ikon;
            data.szTip = "Brev";
            if (!Shell_NotifyIcon(NIM_ADD, ref data))
            {
                throw new InvalidOperationException("Windows la ikke Brev-ikonet i systemkurven.");
            }
        }

        private static NOTIFYICONDATA NyData() => new NOTIFYICONDATA
        {
            cbSize = (uint)Marshal.SizeOf<NOTIFYICONDATA>(),
            hWnd = _hwnd,
            uID = IkonId,
            szTip = string.Empty,
            szInfo = string.Empty,
            szInfoTitle = string.Empty,
        };

        private static IntPtr Vindusprosedyre(IntPtr hwnd, uint melding, IntPtr wParam, IntPtr lParam, UIntPtr id, UIntPtr data)
        {
            try
            {
                if (melding == WM_APP_KURV)
                {
                    uint hendelse = (uint)(lParam.ToInt64() & 0xFFFF);
                    if (hendelse == WM_LBUTTONUP || hendelse == WM_LBUTTONDBLCLK)
                    {
                        _visVinduet?.Invoke();
                    }
                    else if (hendelse == WM_RBUTTONUP)
                    {
                        VisMeny(hwnd);
                    }
                    return IntPtr.Zero;
                }
                if (melding == WM_QUERYENDSESSION)
                {
                    // Windows logger av: send det som står med «Sender · Angre» med en gang (gjennomgang 21.12.2026)
                    try
                    {
                        Utsending.SendAlleNaa();
                    }
                    catch (Exception feil)
                    {
                        Logg.Feil("Sende før avlogging", feil);
                    }
                    // Windows logger av eller slås av: da skal X-en ikke holde Brev igjen.
                    if (!Avslutter)
                    {
                        Avslutter = true;
                        _avlogging = true;
                    }
                }
                else if (melding == WM_ENDSESSION)
                {
                    // wParam = 0: avloggingen ble avbrutt (en annen app sa nei). Da skal X skjule Brev igjen –
                    // men bare hvis det var avloggingen som satte merket, ikke «Avslutt Brev» eller oppgradering.
                    if (wParam == IntPtr.Zero && _avlogging)
                    {
                        Avslutter = false;
                    }
                    _avlogging = false;
                }
                else if (_taskbarCreated != 0 && melding == _taskbarCreated)
                {
                    // Utforsker startet på nytt: legg ikonet inn igjen.
                    LeggTilIkon();
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Systemkurven", feil);
            }
            return DefSubclassProc(hwnd, melding, wParam, lParam);
        }

        private static void VisMeny(IntPtr hwnd)
        {
            IntPtr meny = CreatePopupMenu();
            try
            {
                AppendMenu(meny, MF_STRING | MF_DEFAULT, ValgApne, "Åpne Brev");
                AppendMenu(meny, MF_SEPARATOR, 0, null);
                AppendMenu(meny, MF_STRING, ValgAvslutt, "Avslutt Brev");

                GetCursorPos(out PUNKT punkt);
                // Uten dette lukkes ikke menyen når du klikker et annet sted (kjent Windows-oppførsel).
                SetForegroundWindow(hwnd);
                uint valg = TrackPopupMenu(meny, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_BOTTOMALIGN,
                    punkt.X, punkt.Y, 0, hwnd, IntPtr.Zero);
                PostMessage(hwnd, WM_NULL, IntPtr.Zero, IntPtr.Zero);

                if (valg == ValgApne)
                {
                    _visVinduet?.Invoke();
                }
                else if (valg == ValgAvslutt)
                {
                    Avslutter = true;
                    _avslutt?.Invoke();
                }
            }
            finally
            {
                DestroyMenu(meny);
            }
        }

        // --- Win32 ---

        private delegate IntPtr SubclassProc(IntPtr hWnd, uint uMsg, IntPtr wParam, IntPtr lParam, UIntPtr uIdSubclass, UIntPtr dwRefData);

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct NOTIFYICONDATA
        {
            public uint cbSize;
            public IntPtr hWnd;
            public uint uID;
            public uint uFlags;
            public uint uCallbackMessage;
            public IntPtr hIcon;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string szTip;
            public uint dwState;
            public uint dwStateMask;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string szInfo;
            public uint uVersion;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string szInfoTitle;
            public uint dwInfoFlags;
            public Guid guidItem;
            public IntPtr hBalloonIcon;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct PUNKT
        {
            public int X;
            public int Y;
        }

        [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
        private static extern bool Shell_NotifyIcon(uint dwMessage, ref NOTIFYICONDATA lpData);

        [DllImport("comctl32.dll")]
        private static extern bool SetWindowSubclass(IntPtr hWnd, SubclassProc pfnSubclass, UIntPtr uIdSubclass, UIntPtr dwRefData);

        [DllImport("comctl32.dll")]
        private static extern bool RemoveWindowSubclass(IntPtr hWnd, SubclassProc pfnSubclass, UIntPtr uIdSubclass);

        [DllImport("comctl32.dll")]
        private static extern IntPtr DefSubclassProc(IntPtr hWnd, uint uMsg, IntPtr wParam, IntPtr lParam);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern uint RegisterWindowMessage(string lpString);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern IntPtr LoadImage(IntPtr hInst, string name, uint type, int cx, int cy, uint fuLoad);

        [DllImport("user32.dll")]
        private static extern int GetSystemMetrics(int nIndex);

        [DllImport("user32.dll")]
        private static extern IntPtr CreatePopupMenu();

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern bool AppendMenu(IntPtr hMenu, uint uFlags, uint uIDNewItem, string? lpNewItem);

        [DllImport("user32.dll")]
        private static extern bool DestroyMenu(IntPtr hMenu);

        [DllImport("user32.dll")]
        private static extern uint TrackPopupMenu(IntPtr hMenu, uint uFlags, int x, int y, int nReserved, IntPtr hWnd, IntPtr prcRect);

        [DllImport("user32.dll")]
        private static extern bool GetCursorPos(out PUNKT lpPoint);

        [DllImport("user32.dll")]
        private static extern bool SetForegroundWindow(IntPtr hWnd);

        [DllImport("user32.dll")]
        private static extern bool PostMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
    }
}
