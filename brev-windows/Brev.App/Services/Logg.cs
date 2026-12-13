using System;
using System.Globalization;
using System.IO;
using System.Text;

namespace Brev.Win.Services
{
    /// <summary>
    /// Enkel tekstlogg under %LOCALAPPDATA%\Brev\logg\ – én fil per dag (brev-ÅÅÅÅ-MM-DD.log),
    /// filer eldre enn 14 dager slettes. Feil vises aldri som bokser på skjermen; de havner her
    /// (og i feilbanneret øverst, Views/Feilbanner, når Tor må vite om dem), så de kan finnes igjen
    /// senere. Feilene i banneret sendes også til Supabase (Services/Feillogg). Loggen feiler aldri selv.
    /// </summary>
    public static class Logg
    {
        private const int DagerSomBeholdes = 14;
        private const long MaksBytesPerFil = 2 * 1024 * 1024;

        private static readonly object Laas = new object();
        private static bool _ryddet;

        /// <summary>Mappa loggene ligger i.</summary>
        public static string Mappe { get; } = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Brev", "logg");

        public static void Info(string melding) => Skriv("INFO", melding);

        public static void Feil(string hva, Exception feil) =>
            Skriv("FEIL", hva + ": " + feil.GetType().Name + ": " + feil.Message);

        /// <summary>Uventet feil (krasj): hele feilen med stakk, så den kan sendes til Claude.</summary>
        public static void Uventet(string hva, Exception feil) =>
            Skriv("KRASJ", hva + ": " + feil.ToString().Replace("\r\n", " | ").Replace("\n", " | "));

        /// <summary>
        /// En feil som vises i feilbanneret: tjenesten, koden, meldingen Tor så og (når den finnes) hele feilen
        /// med stakk – så Claude kan finne den igjen i loggen.
        /// </summary>
        public static void Banner(string tjeneste, string kode, string melding, Exception? feil) =>
            Skriv("FEIL", "[" + tjeneste + "] " + kode + ": " + melding
                + (feil == null ? "" : " | " + feil.ToString().Replace("\r\n", " | ").Replace("\n", " | ")));

        private static void Skriv(string nivaa, string melding)
        {
            try
            {
                lock (Laas)
                {
                    DateTime naa = DateTime.Now;
                    Directory.CreateDirectory(Mappe);
                    if (!_ryddet)
                    {
                        _ryddet = true;
                        SlettGamle(naa);
                    }

                    string fil = Path.Combine(Mappe, "brev-" + naa.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) + ".log");
                    var info = new FileInfo(fil);
                    if (info.Exists && info.Length > MaksBytesPerFil)
                    {
                        return; // Noe går i løkke – ikke fyll disken.
                    }

                    string linje = naa.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture)
                        + " " + nivaa + " " + melding.Replace("\r", " ").Replace("\n", " ") + Environment.NewLine;
                    File.AppendAllText(fil, linje, Encoding.UTF8);
                }
            }
            catch
            {
                // Loggen skal aldri gjøre vondt verre.
            }
        }

        private static void SlettGamle(DateTime naa)
        {
            try
            {
                foreach (string fil in Directory.GetFiles(Mappe, "brev-*.log"))
                {
                    if (File.GetLastWriteTime(fil) < naa.AddDays(-DagerSomBeholdes))
                    {
                        File.Delete(fil);
                    }
                }
            }
            catch
            {
                // Rydding er ikke viktig.
            }
        }
    }
}
