using Brev.Win.Services;
using Microsoft.UI.Xaml.Controls;

namespace Brev.Win.Views
{
    /// <summary>Plassholder: navnet på appen og versjonen. Byttes ut med den ekte hovedsiden.</summary>
    public sealed partial class PlassholderSide : Page
    {
        public PlassholderSide()
        {
            InitializeComponent();
            VersjonTekst.Text = "Versjon " + UpdateService.Felles.DenneVersjonen;
        }
    }
}
