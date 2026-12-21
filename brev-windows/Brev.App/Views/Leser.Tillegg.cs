using Brev.Core;
using Brev.Win.ViewModels;

namespace Brev.Win.Views
{
    /// <summary>
    /// Kortene som står over e-posten i leseren (panelet «Tillegg»): invitasjon og møteforslag (Leser.Kalender.cs),
    /// Fiken (Leser.Fiken.cs) og «Claude har forslag» (Leser.Forslag.cs). Bygges når innholdet i e-posten er hentet.
    /// </summary>
    public sealed partial class Leser
    {
        private void ByggTillegg(EpostRad rad, Account konto, MessageBody innhold, int versjon)
        {
            Tillegg.Children.Clear();
        }
    }
}
