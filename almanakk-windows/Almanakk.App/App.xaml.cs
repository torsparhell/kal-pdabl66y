namespace Almanakk.Skjerm;

public partial class App : Application
{
    public App()
    {
        InitializeComponent();
        Appvert.Koble(this);
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        Appvert.AapneVindu(() => Skall.Lag());
        if (Program.Bilde is { } b && Skall.Naa is { } skall) _ = Prove.Bilder.KjorAsync(skall, b.Side, b.Fil);
        if (Program.Selvtest is { } fil && Skall.Naa is { } s) _ = Prove.Selvtest.KjorAsync(s, fil);
    }
}
