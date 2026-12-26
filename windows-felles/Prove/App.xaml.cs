using Felles.App;
using Microsoft.UI.Xaml;

namespace Prove
{
    public partial class App : Application
    {
        public App()
        {
            InitializeComponent();
            Appvert.Koble(this);
        }

        protected override void OnLaunched(LaunchActivatedEventArgs args) => Appvert.AapneVindu(() => new Proveside());
    }
}
