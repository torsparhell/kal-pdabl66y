// Slår av museakselerasjonen («Forbedre pekerpresisjon») mens noen strømmer fra PC-en, og setter den tilbake etterpå
// (Tor 22.12.2026). Installeres av installer.ps1, som oversetter fila på PC-en. Les README.md.
//
//   --start  Vibepollo kjører denne når den første klienten kobler til. Starter vakta og avslutter med en gang.
//   --vakt   Står til strømmen er slutt. Innstillingen settes bare i minnet (fWinIni = 0), aldri i registeret:
//            etter omstart eller ny pålogging gjelder alltid Tors egen innstilling.
//   --rydd   Setter tilbake det som er lagret, hvis vakta ble borte uten å gjøre det.
//   --prov   Prøver av/tilbake én gang. Avslutter med 0 når begge deler virket.
//
// At strømmen er slutt, leses av portene: Vibepollo har bilde- og kontrollporten (UDP) åpne bare så lenge minst én
// klient er koblet til. Da spiller det ingen rolle om det sluttet med Avslutt, brudd på nettet eller krasj, eller om
// to klienter er på samtidig.
using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Net.NetworkInformation;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;

static class Musaks {
    const uint SPI_GETMOUSE = 3, SPI_SETMOUSE = 4;

    [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW", SetLastError = true)]
    static extern bool Spi(uint handling, uint param, int[] verdi, uint lagre);
    [DllImport("kernel32.dll")]
    static extern ulong GetTickCount64();

    static readonly string Exe = Assembly.GetExecutingAssembly().Location;
    static readonly string Fil = Path.Combine(Path.GetDirectoryName(Exe), "gammel-innstilling.txt");
    static int port = 47989;

    // [terskel 1, terskel 2, akselerasjon]. Akselerasjon 0 = av
    static int[] Les() {
        var v = new int[3];
        return Spi(SPI_GETMOUSE, 0, v, 0) ? v : null;
    }
    static bool Sett(int[] v) { return Spi(SPI_SETMOUSE, 0, (int[])v.Clone(), 0); }
    static bool ErAv(int[] v) { return v[2] == 0; }

    static bool Strommer() {
        try {
            bool bilde = false, kontroll = false;
            foreach (var e in IPGlobalProperties.GetIPGlobalProperties().GetActiveUdpListeners()) {
                if (e.Port == port + 9) bilde = true;
                if (e.Port == port + 10) kontroll = true;
            }
            return bilde && kontroll;
        } catch (NetworkInformationException) { return false; }
    }

    static long Oppstart() {
        return (long)(DateTime.UtcNow - TimeSpan.FromMilliseconds(GetTickCount64()) - new DateTime(1970, 1, 1)).TotalSeconds;
    }

    // Den gamle innstillingen gjelder bare til neste omstart; etter det har Windows lest Tors egen fra registeret
    static void Lagre(int[] v) {
        try { File.WriteAllText(Fil, string.Format(CultureInfo.InvariantCulture, "{0} {1} {2} {3}", Oppstart(), v[0], v[1], v[2])); }
        catch (Exception) { }
    }
    static int[] Lagret() {
        try {
            var d = File.ReadAllText(Fil).Split(' ');
            if (Math.Abs(long.Parse(d[0], CultureInfo.InvariantCulture) - Oppstart()) > 120) return null;
            return new[] { int.Parse(d[1]), int.Parse(d[2]), int.Parse(d[3]) };
        } catch (Exception) { return null; }
    }
    static void Slett() { try { File.Delete(Fil); } catch (Exception) { } }

    static void Rydd() {
        var gammel = Lagret();
        var na = Les();
        // Er den på, har noen slått den på i mellomtiden. Da gjelder det.
        if (gammel != null && na != null && ErAv(na) && !Sett(gammel)) return;
        Slett();
    }

    static void Vakt() {
        // Portene åpnes like før kommandoen kjøres, men gi det litt tid
        for (int i = 0; !Strommer(); i++) {
            if (i == 20) { Rydd(); return; }
            Thread.Sleep(1000);
        }
        var for_ = Les();
        if (for_ == null) return;
        // Ble en tidligere vakt borte midt i en strøm, står den alt av: da er det den lagrede som er Tors
        var gammel = Lagret();
        if (gammel != null && ErAv(for_)) for_ = gammel;
        if (ErAv(for_)) { Slett(); return; }   // av fra før: ingenting å gjøre, og ingenting å sette tilbake
        Lagre(for_);
        if (!Sett(new int[3])) { Slett(); return; }
        // Tre ganger på rad uten åpne porter = strømmen er slutt (et kort hull ved gjenopptak teller ikke)
        for (int borte = 0; borte < 3; borte = Strommer() ? 0 : borte + 1) Thread.Sleep(2000);
        var na = Les();
        if (na != null && ErAv(na)) Sett(for_);
        var etter = Les();
        if (etter != null && !ErAv(etter)) Slett();
    }

    static int Prov() {
        var for_ = Les();
        if (for_ == null) return 2;
        bool av = Sett(new int[3]) && ErAv(Les());
        bool tilbake = Sett(for_);
        var na = Les();
        return av && tilbake && na[0] == for_[0] && na[1] == for_[1] && na[2] == for_[2] ? 0 : 1;
    }

    static int Main(string[] a) {
        var hva = a.Length > 0 ? a[0] : "";
        int p;
        if (a.Length > 1 && int.TryParse(a[1], out p)) port = p;
        if (hva == "--start") {
            // Vibepollo venter til kommandoen er ferdig, derfor egen prosess for vakta
            Process.Start(new ProcessStartInfo(Exe, "--vakt " + port) { UseShellExecute = false, CreateNoWindow = true });
            return 0;
        }
        if (hva == "--prov") return Prov();
        if (hva != "--vakt" && hva != "--rydd") return 64;
        using (var en = new Mutex(false, @"Local\MoonbumMusaks")) {
            bool min;
            // Er en vakt i gang, tar den seg av det. Vent litt i tilfelle den er på vei ut
            try { min = en.WaitOne(hva == "--vakt" ? 15000 : 0); } catch (AbandonedMutexException) { min = true; }
            if (!min) return 0;
            try { if (hva == "--vakt") Vakt(); else Rydd(); } finally { en.ReleaseMutex(); }
        }
        return 0;
    }
}
