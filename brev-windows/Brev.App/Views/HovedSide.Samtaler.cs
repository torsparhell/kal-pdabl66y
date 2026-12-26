using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;

namespace Brev.Win.Views
{
    /// <summary>
    /// Én rad per samtale i lista (Tor 26.12.2026), som på iPhone og Mac: raden er den nyeste e-posten, med antallet
    /// ved tiden. Arkiver, slett, flytt, utsett og lest gjelder hele samtalen. Reglene står i Brev.Core/Samtaler.cs.
    /// Ikke i søk, Kladd, Utboks og Utsatt (som Mac).
    /// </summary>
    public sealed partial class HovedSide
    {
        /// <summary>Raden som vises → de andre e-postene i samtalen den står for.</summary>
        private readonly Dictionary<string, List<MessageSummary>> _samtaler = new Dictionary<string, List<MessageSummary>>();

        /// <summary>E-posten leseren ble åpnet på (leseren kan vise et annet kort i samtalen, også et fra Sendt).</summary>
        private string? _apnetFra;

        private static IEnumerable<string> EgneAdresser => Epost.Alle.Select(k => k.Email).Where(e => !string.IsNullOrWhiteSpace(e));

        private bool SamlerSamtaler => _postkasse.Type is PostkasseType.Sendt or PostkasseType.Arkiv or PostkasseType.Mappe
            || (_postkasse.ErFraInnboksen && _postkasse.Type != PostkasseType.Utsatt);

        /// <summary>Alt som er hentet og kan høre til en samtale. Kladder (også dem i Gmails «All Mail») er aldri med.</summary>
        private IEnumerable<MessageSummary> Hentet => _innboks.Concat(_eposter).Concat(_sendt).Where(m => !m.IsDraft);

        /// <summary>De andre e-postene raden står for (samtalen, eller flere møtesvar). Tom når raden er én e-post.</summary>
        private IReadOnlyList<MessageSummary> AndreIRaden(string id) =>
            _svarGrupper.TryGetValue(id, out List<MessageSummary>? svar) ? svar
                : _samtaler.TryGetValue(id, out List<MessageSummary>? andre) ? andre
                : (IReadOnlyList<MessageSummary>)Array.Empty<MessageSummary>();

        /// <summary>Raden e-posten står på i lista: sin egen, eller samtalen den er en del av.</summary>
        private EpostRad? RadMed(string? id)
        {
            if (id == null)
            {
                return null;
            }
            if (_liste.Finn(id) is EpostRad egen)
            {
                return egen;
            }
            foreach (KeyValuePair<string, List<MessageSummary>> par in _svarGrupper.Concat(_samtaler))
            {
                if (par.Value.Any(m => m.Id == id))
                {
                    return _liste.Finn(par.Key);
                }
            }
            return null;
        }

        /// <summary>Raden samtalen i leseren hører til, eller null når den ikke står i lista.</summary>
        private EpostRad? ApenRad() => _apen == null ? null : RadMed(_apen.Id) ?? RadMed(_apnetFra);

        /// <summary>E-posten slik den ble hentet. Raden kan ha et annet emne og være ulest for hele samtalen.</summary>
        private MessageSummary Raa(MessageSummary epost) =>
            _innboks.Concat(_eposter).Concat(_festetArkiv).Concat(_sendt).FirstOrDefault(m => m.Id == epost.Id) ?? epost;

        /// <summary>Slår sammen e-postene i samme samtale. Radene for møtesvar er alt slått sammen og røres ikke.</summary>
        private IEnumerable<MessageSummary> SamleSamtaler(IEnumerable<MessageSummary> kilde)
        {
            List<MessageSummary> alle = kilde.ToList();
            var ut = alle.Where(m => _svarGrupper.ContainsKey(m.Id)).ToList();
            foreach (Samtalerad rad in Samtaler.Samle(alle.Where(m => !_svarGrupper.ContainsKey(m.Id)), Hentet, EgneAdresser))
            {
                if (rad.Alle.Count > 1)
                {
                    _samtaler[rad.Topp.Id] = rad.Alle.Skip(1).ToList();
                }
                ut.Add(rad.Topp);
            }
            return ut;
        }

        /// <summary>Tallet på raden: hvor mange e-poster samtalen har i lista.</summary>
        private int AntallIRaden(string id) =>
            _samtaler.TryGetValue(id, out List<MessageSummary>? andre)
                ? andre.Select(m => m.MessageId ?? m.Id).Append(_liste.Finn(id)?.Epost.MessageId ?? id).Distinct(StringComparer.OrdinalIgnoreCase).Count()
                : 1;

        /// <summary>
        /// E-postene i samme samtale som er hentet (innboksen, postkassen som vises og Sendt når den er hentet),
        /// med denne. Bare én: ingen kort.
        /// </summary>
        private IReadOnlyList<MessageSummary> Samtale(MessageSummary epost)
        {
            if (KladdLager.ErLokal(epost))
            {
                return new[] { epost };
            }
            return Samtaler.Finn(epost, Hentet.Where(m => m.Id == epost.Id || !_skjult.ContainsKey(m.Id)), EgneAdresser);
        }

        // ---- Resten av samtalen følger raden ----

        /// <summary>En e-post som flyttes sammen med raden (og kommer tilbake med Angre).</summary>
        private sealed record Medlem(Account Konto, MessageSummary Epost, bool FraInnboks, Task<MoveResult> Oppgave)
        {
            public DateTimeOffset? UtsattTil { get; set; }
        }

        /// <summary>Arkiverer, sletter eller flytter resten av samtalen raden står for, med kopiene i andre kontoer.</summary>
        private void FlyttResten(Angring angring, MoveKind type, string? mappe)
        {
            foreach (MessageSummary m in AndreIRaden(angring.Rad.Id).ToList())
            {
                if (Epost.Finn(m.AccountId) is not Account konto || _skjult.ContainsKey(m.Id)
                    || (type == MoveKind.Move && m.AccountId != angring.Konto.Id) // Mappa finnes bare hos den ene kontoen
                    || (type == MoveKind.Archive && (LiggerIArkivet(m, konto) || _festetArkiv.Any(f => f.Id == m.Id))))
                {
                    continue;
                }
                bool fraInnboks = _innboks.Any(i => i.Id == m.Id);
                _skjult[m.Id] = null;
                Task<MoveResult> oppgave = type switch
                {
                    MoveKind.Archive => Epost.Tjeneste.ArchiveAsync(konto, m),
                    MoveKind.Delete => Epost.Tjeneste.DeleteAsync(konto, m),
                    _ => Epost.Tjeneste.MoveAsync(konto, m, mappe ?? ""),
                };
                var medlem = new Medlem(konto, m, fraInnboks, oppgave);
                angring.Medlemmer.Add(medlem);
                if (fraInnboks && type is MoveKind.Archive or MoveKind.Delete)
                {
                    angring.Kopier.AddRange(FlyttKopier(m, type));
                }
                _ = FulgteMedlemmetAsync(medlem);
            }
        }

        private async Task FulgteMedlemmetAsync(Medlem medlem)
        {
            try
            {
                await medlem.Oppgave;
                _skjult[medlem.Epost.Id] = DateTime.UtcNow;
                FjernFraKilde(medlem.Epost.Id, medlem.FraInnboks);
                medlem.UtsattTil = Utsatt.Glem(medlem.Epost);
            }
            catch (Exception feil)
            {
                _skjult.Remove(medlem.Epost.Id);
                VisListe();
                Feilbanner.Vis("Flytting av e-post", feil);
            }
        }

        private async Task AngreMedlemAsync(Medlem medlem)
        {
            MoveResult resultat;
            try
            {
                resultat = await medlem.Oppgave;
            }
            catch (Exception)
            {
                return; // Ble aldri flyttet, og er alt tilbake (FulgteMedlemmetAsync)
            }
            try
            {
                uint? nyUid = await Epost.Tjeneste.UndoMoveAsync(medlem.Konto, resultat);
                FjernFraKilde(medlem.Epost.Id, medlem.FraInnboks);
                _skjult.Remove(medlem.Epost.Id);
                if (nyUid is uint uid)
                {
                    MessageSummary ny = medlem.Epost with { Uid = uid, Folder = resultat.SourceFolder };
                    if (medlem.UtsattTil is DateTimeOffset til)
                    {
                        Utsatt.Sett(ny, til);
                    }
                    LeggTilKilde(ny, medlem.FraInnboks);
                    VisListe();
                }
                else
                {
                    await HentAsync(); // Serveren sa ikke hvilket nummer e-posten fikk
                }
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Angre flytting", feil);
            }
        }
    }
}
