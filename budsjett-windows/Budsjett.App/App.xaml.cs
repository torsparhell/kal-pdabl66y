namespace Budsjett.Win
{
    public partial class App : Application
    {
        public App()
        {
            InitializeComponent();
            Appvert.Koble(this);
        }

        protected override void OnLaunched(LaunchActivatedEventArgs args) => Vert.Aapne();
    }
}
