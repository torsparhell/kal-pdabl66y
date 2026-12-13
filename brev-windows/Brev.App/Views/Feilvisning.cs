using System;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;

namespace Brev.Win.Views
{
    /// <summary>
    /// Tidligere boksen for uventede feil. Fra 13.12.2026 viser Brev ingen feilbokser (Tors regel): kallet
    /// sender feilen til feilbanneret øverst i vinduet (Views/Feilbanner), som også logger den.
    /// Bruk <c>Feilbanner.Vis</c> direkte i ny kode.
    /// </summary>
    public static class Feilvisning
    {
        public static Task VisAsync(XamlRoot? rot, Exception feil)
        {
            Feilbanner.Vis("Brev", feil);
            return Task.CompletedTask;
        }
    }
}
