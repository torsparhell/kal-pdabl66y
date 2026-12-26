using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;

namespace Brev.Win.Services
{
    /// <summary>
    /// Vern mot farlige vedlegg (gjennomgang 21.12.2026, Tor valgte skisse 4 A): programfiler og skript
    /// (.exe, .bat, .js, .lnk, .hta …) åpnes ALDRI fra Brev – kortet viser «Vis i mappe» i stedet, og fila
    /// åpnes bare i Utforsker med markering. Alle vedlegg Brev lagrer, får Windows' «fra Internett»-merke
    /// (Zone.Identifier, sone 3), så Windows og Office spør eller åpner i beskyttet visning slik de gjør for
    /// nedlastinger fra nettleseren.
    /// </summary>
    public static class Vedleggsvern
    {
        // Filtyper Windows kjører eller tolker som program/snarvei/skript, ikke som dokument
        private static readonly HashSet<string> Farlige = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            ".exe", ".com", ".scr", ".pif", ".bat", ".cmd", ".msi", ".msix", ".msixbundle", ".appx", ".appxbundle",
            ".appinstaller", ".msp", ".mst", ".cpl", ".dll", ".ocx", ".sys", ".drv",
            ".js", ".jse", ".vbs", ".vbe", ".wsf", ".wsh", ".wsc", ".ps1", ".psm1", ".psd1", ".ps1xml", ".psc1",
            ".hta", ".lnk", ".url", ".scf", ".inf", ".reg", ".jar", ".application", ".gadget", ".settingcontent-ms",
            ".library-ms", ".search-ms", ".iso", ".img", ".vhd", ".vhdx", ".chm", ".hlp", ".xll", ".xlam", ".ppam",
            ".diagcab", ".msc", ".rdp", ".py", ".pyw", ".sh",
        };

        /// <summary>Er dette en programfil, et skript eller en snarvei som aldri skal åpnes fra Brev?</summary>
        public static bool ErFarlig(string? filnavn)
        {
            string navn = (filnavn ?? "").Trim().TrimEnd('.', ' ');
            return Farlige.Contains(Path.GetExtension(navn));
        }

        /// <summary>
        /// Setter Windows' «fra Internett»-merke på fila. Feiler stille (FAT32, nettverksdisk o.l.) –
        /// vernet mot programfiler står uansett.
        /// </summary>
        public static void MerkFraInternett(string sti)
        {
            try
            {
                File.WriteAllText(sti + ":Zone.Identifier", "[ZoneTransfer]\r\nZoneId=3\r\n");
            }
            catch (Exception feil)
            {
                Logg.Feil("Zone.Identifier på vedlegg", feil);
            }
        }

        /// <summary>Åpner Utforsker med fila markert. Kjører aldri selve fila.</summary>
        public static void VisIMappe(string sti)
        {
            Process.Start(new ProcessStartInfo("explorer.exe", "/select,\"" + sti + "\"") { UseShellExecute = false });
        }

        /// <summary>
        /// Åpner et vedlegg trygt: programfiler vises bare i mappa, PDF-er i Brevs eget vindu, alt annet åpnes med programmet Windows
        /// bruker for filtypen. Returnerer true når fila bare ble vist i mappa.
        /// </summary>
        public static bool AapneTrygt(string sti)
        {
            if (ErFarlig(sti))
            {
                VisIMappe(sti);
                return true;
            }
            // PDF-er åpnes i Brevs eget vindu, aldri i nettleseren (Tor 26.12.2026)
            if (Views.PdfVindu.ErPdf(sti, null))
            {
                Views.PdfVindu.Aapne(Path.GetFileName(sti), File.ReadAllBytes(sti));
                return false;
            }
            Process.Start(new ProcessStartInfo(sti) { UseShellExecute = true });
            return false;
        }
    }
}
