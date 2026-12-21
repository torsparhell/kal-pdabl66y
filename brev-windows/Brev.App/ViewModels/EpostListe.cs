using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using Brev.Core;
using Brev.Win.Services;

namespace Brev.Win.ViewModels
{
    /// <summary>Hva slags postkasse som vises i lista.</summary>
    public enum PostkasseType
    {
        /// <summary>Samlet innboks for alle kontoene.</summary>
        Innboks,
        /// <summary>Innboksen til én konto.</summary>
        KontoInnboks,
        /// <summary>Festede e-poster (flagget) i innboksene.</summary>
        Festet,
        Sendt,
        Kladd,
        Arkiv,
        /// <summary>En vanlig mappe hos én konto.</summary>
        Mappe,
        /// <summary>E-post som venter på å bli sendt (bare på denne PC-en).</summary>
        Utboks,
        /// <summary>Utkastene Claude har laget (som mappen «Fra Claude» på iPhone/Mac).</summary>
        FraClaude,
        /// <summary>Et smart filter over innboksene (MappeSti = filterets id).</summary>
        Filter,
        /// <summary>E-post i innboksene fra VIP-avsendere.</summary>
        Vip,
        /// <summary>E-post i innboksene som er utsatt til senere (se Services/Utsatt).</summary>
        Utsatt,
    }

    /// <summary>Postkassen som er valgt i venstre kolonne.</summary>
    public sealed record Postkasse(PostkasseType Type, string Tittel, Guid? KontoId = null, string? MappeSti = null)
    {
        public static readonly Postkasse SamletInnboks = new Postkasse(PostkasseType.Innboks, "Innboks");

        /// <summary>Spesialmappen hos hver konto, eller null for innboks/festet/mappe.</summary>
        public MailFolderKind? Spesialmappe => Type switch
        {
            PostkasseType.Sendt => MailFolderKind.Sent,
            PostkasseType.Kladd => MailFolderKind.Drafts,
            PostkasseType.FraClaude => MailFolderKind.Drafts,
            PostkasseType.Arkiv => MailFolderKind.Archive,
            _ => null,
        };

        /// <summary>Lista bygger på den samlede innboksen (som hentes hvert 2. minutt).</summary>
        public bool ErFraInnboksen => Type is PostkasseType.Innboks or PostkasseType.KontoInnboks or PostkasseType.Festet or PostkasseType.Filter or PostkasseType.Vip or PostkasseType.Utsatt;
    }

    /// <summary>
    /// E-postene i lista, delt i datogrupper. <see cref="Sett"/> endrer bare det som faktisk er endret
    /// (raden beholdes når e-posten er den samme), så lista ikke hopper eller mister valget når den oppdateres.
    /// </summary>
    public sealed class EpostListe
    {
        public ObservableCollection<Datogruppe> Grupper { get; } = new ObservableCollection<Datogruppe>();

        /// <summary>Alle radene i rekkefølge (ovenfra og ned).</summary>
        public IEnumerable<EpostRad> Rader => Grupper.SelectMany(g => g);

        public int Antall => Grupper.Sum(g => g.Count);

        public EpostRad? Finn(string id) => Rader.FirstOrDefault(r => r.Id == id);

        /// <summary>Raden under (eller over, når det er den siste) – den som velges etter arkivering.</summary>
        public EpostRad? Nabo(EpostRad rad)
        {
            List<EpostRad> alle = Rader.ToList();
            int i = alle.IndexOf(rad);
            if (i < 0)
            {
                return null;
            }
            if (i + 1 < alle.Count)
            {
                return alle[i + 1];
            }
            return i > 0 ? alle[i - 1] : null;
        }

        /// <summary>
        /// Viser disse e-postene (sortert nyeste først). Eksisterende rader gjenbrukes og oppdateres.
        /// </summary>
        public void Sett(IReadOnlyList<MessageSummary> eposter, Func<Guid, Account?> finnKonto)
        {
            var gamle = new Dictionary<string, EpostRad>();
            foreach (EpostRad rad in Rader)
            {
                gamle[rad.Id] = rad;
            }

            // Ønsket resultat: grupper med rader, i rekkefølge
            var onsket = new List<(string Tittel, List<EpostRad> Rader)>();
            var sett = new HashSet<string>();
            foreach (MessageSummary epost in eposter.OrderByDescending(e => e.Date).ThenByDescending(e => e.Uid))
            {
                if (!sett.Add(epost.Id))
                {
                    continue;
                }
                EpostRad rad;
                if (gamle.TryGetValue(epost.Id, out EpostRad? finnes))
                {
                    finnes.Oppdater(epost);
                    rad = finnes;
                }
                else
                {
                    rad = new EpostRad(epost, finnKonto(epost.AccountId));
                }

                string tittel = Datotekst.Gruppe(epost.Date);
                if (onsket.Count == 0 || onsket[onsket.Count - 1].Tittel != tittel)
                {
                    onsket.Add((tittel, new List<EpostRad>()));
                }
                onsket[onsket.Count - 1].Rader.Add(rad);
            }

            // Først ut med rader som ikke skal stå i gruppen de står i nå (en rad skal aldri stå to steder samtidig)
            var onsketTittel = new Dictionary<EpostRad, string>();
            foreach ((string tittel, List<EpostRad> rader) in onsket)
            {
                foreach (EpostRad rad in rader)
                {
                    onsketTittel[rad] = tittel;
                }
            }
            foreach (Datogruppe gruppe in Grupper)
            {
                for (int i = gruppe.Count - 1; i >= 0; i--)
                {
                    if (!onsketTittel.TryGetValue(gruppe[i], out string? skalI) || skalI != gruppe.Tittel)
                    {
                        gruppe.RemoveAt(i);
                    }
                }
            }

            // Grupper: samme rekkefølge som ønsket, gjenbruk når tittelen er den samme
            for (int i = 0; i < onsket.Count; i++)
            {
                string tittel = onsket[i].Tittel;
                if (i < Grupper.Count && Grupper[i].Tittel == tittel)
                {
                    continue;
                }
                int finnesPaa = -1;
                for (int j = i + 1; j < Grupper.Count; j++)
                {
                    if (Grupper[j].Tittel == tittel)
                    {
                        finnesPaa = j;
                        break;
                    }
                }
                if (finnesPaa > i)
                {
                    // Gruppene imellom finnes ikke lenger på denne plassen
                    for (int k = finnesPaa - 1; k >= i; k--)
                    {
                        Grupper.RemoveAt(k);
                    }
                }
                else
                {
                    Grupper.Insert(i, new Datogruppe(tittel));
                }
            }
            while (Grupper.Count > onsket.Count)
            {
                Grupper.RemoveAt(Grupper.Count - 1);
            }

            // Radene i hver gruppe
            for (int i = 0; i < onsket.Count; i++)
            {
                Avstem(Grupper[i], onsket[i].Rader);
            }
        }

        /// <summary>Tar raden ut av lista (etter arkivering o.l.). Tomme grupper fjernes.</summary>
        public void Fjern(EpostRad rad)
        {
            for (int i = 0; i < Grupper.Count; i++)
            {
                if (Grupper[i].Remove(rad))
                {
                    if (Grupper[i].Count == 0)
                    {
                        Grupper.RemoveAt(i);
                    }
                    return;
                }
            }
        }

        /// <summary>Setter raden inn igjen på riktig plass etter dato (når arkiveringen feilet eller ble angret).</summary>
        public void SettInn(EpostRad rad)
        {
            if (Finn(rad.Id) != null)
            {
                return;
            }
            string tittel = Datotekst.Gruppe(rad.Epost.Date);
            for (int i = 0; i < Grupper.Count; i++)
            {
                Datogruppe gruppe = Grupper[i];
                if (gruppe.Tittel == tittel)
                {
                    int plass = 0;
                    while (plass < gruppe.Count && gruppe[plass].Epost.Date >= rad.Epost.Date)
                    {
                        plass++;
                    }
                    gruppe.Insert(plass, rad);
                    return;
                }
                if (gruppe.Count > 0 && gruppe[0].Epost.Date < rad.Epost.Date)
                {
                    var ny = new Datogruppe(tittel) { rad };
                    Grupper.Insert(i, ny);
                    return;
                }
            }
            Grupper.Add(new Datogruppe(tittel) { rad });
        }

        public void Tom() => Grupper.Clear();

        private static void Avstem(Datogruppe gruppe, List<EpostRad> onsket)
        {
            var behold = new HashSet<EpostRad>(onsket);
            for (int i = gruppe.Count - 1; i >= 0; i--)
            {
                if (!behold.Contains(gruppe[i]))
                {
                    gruppe.RemoveAt(i);
                }
            }
            for (int i = 0; i < onsket.Count; i++)
            {
                EpostRad rad = onsket[i];
                if (i < gruppe.Count && ReferenceEquals(gruppe[i], rad))
                {
                    continue;
                }
                // Ut og inn i stedet for Move – grupperte lister i WinUI tåler ikke alltid «Move»
                int finnes = gruppe.IndexOf(rad);
                if (finnes > i)
                {
                    gruppe.RemoveAt(finnes);
                }
                gruppe.Insert(i, rad);
            }
            while (gruppe.Count > onsket.Count)
            {
                gruppe.RemoveAt(gruppe.Count - 1);
            }
        }
    }
}
