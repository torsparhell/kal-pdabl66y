using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// VIP-avsendere (som Brev på iPhone og Mac 20.12.2026): avsendere du velger. De får en gul stjerne foran navnet
    /// i lista og en egen postkasse «VIP». Lista ligger på PC-en (innstillinger.json) og er felles med iPhone, Mac og
    /// varslene gjennom serveren (brev_vip_demp_synk). Brukes bare fra vindustråden.
    /// </summary>
    public static class VipListe
    {
        private static HashSet<string>? _sett;

        private static HashSet<string> Sett =>
            _sett ??= new HashSet<string>(Innstillinger.Felles.Vip ?? new List<string>(), StringComparer.OrdinalIgnoreCase);

        public static int Antall => Sett.Count;

        public static bool Er(string? adresse) => !string.IsNullOrWhiteSpace(adresse) && Sett.Contains(adresse.Trim());

        /// <summary>Legger avsenderen til eller tar den bort. Gir true når den er VIP etterpå.</summary>
        public static bool Bytt(string adresse)
        {
            string a = adresse.Trim().ToLowerInvariant();
            if (a.Length == 0)
            {
                return false;
            }
            bool naa = !Sett.Remove(a);
            if (naa)
            {
                Sett.Add(a);
            }
            (Innstillinger.Felles.VipKo ??= new List<VipEndring>()).Add(new VipEndring(a, naa));
            Lagre();
            _ = SynkAsync(tving: true);
            return naa;
        }

        private static void Lagre()
        {
            Innstillinger.Felles.Vip = Sett.OrderBy(x => x, StringComparer.Ordinal).ToList();
            Innstillinger.Felles.Lagre();
        }

        /// <summary>Lista er endret på en annen enhet: stjernene, postkassen VIP og menyen må vises på nytt.</summary>
        public static event EventHandler? Endret;

        private static bool _synker;
        private static DateTime _sist = DateTime.MinValue;

        /// <summary>
        /// Sender det som er endret her, og henter det som gjelder (høyst hvert femte minutt uten <paramref name="tving"/>).
        /// Uten nett eller innlogging blir endringene liggende i køen til neste gang.
        /// </summary>
        public static async Task SynkAsync(bool tving = false)
        {
            if (_synker || !Kontohenting.ErInnlogget || (!tving && DateTime.UtcNow - _sist < TimeSpan.FromMinutes(5)))
            {
                return;
            }
            _synker = true;
            try
            {
                Innstillinger innst = Innstillinger.Felles;
                List<VipEndring> ko = innst.VipKo ??= new List<VipEndring>();
                if (!innst.VipSynket)
                {
                    // Første gang: det som alt er valgt på PC-en, skal også til de andre enhetene
                    ko.InsertRange(0, (innst.Vip ?? new List<string>()).Where(v => !ko.Any(e => e.Adresse == v)).Select(v => new VipEndring(v, true)));
                    innst.VipSynket = true;
                    innst.Lagre();
                }
                do
                {
                    int sendes = ko.Count;
                    string svar = await Kontohenting.Synk.RpcAsync("brev_vip_demp_synk", VipSynk.Argumenter(ko.Take(sendes)));
                    IReadOnlyList<string>? server = VipSynk.Les(svar);
                    if (server == null)
                    {
                        Logg.Info("VIP-synk: uventet svar fra serveren.");
                        return;
                    }
                    ko.RemoveRange(0, sendes);
                    _sist = DateTime.UtcNow;
                    if (ko.Count == 0 && !Sett.SetEquals(server)) // Endret mens kallet gikk: én runde til før svaret gjelder
                    {
                        Sett.Clear();
                        Sett.UnionWith(server);
                        Lagre();
                        Endret?.Invoke(null, EventArgs.Empty);
                    }
                    else
                    {
                        innst.Lagre();
                    }
                }
                while (ko.Count > 0);
            }
            catch (Exception feil)
            {
                Logg.Feil("VIP-synk", feil); // Stille: køen prøves igjen ved neste henting
            }
            finally
            {
                _synker = false;
            }
        }
    }
}
