namespace Gjoremal;

/// <summary>Boblen nederst fra skissen: «Hørte «ikke nå, noen dager» · Angre». Forsvinner av seg selv.</summary>
internal sealed class Boble : UserControl
{
    private readonly Grid _rad = new();
    private string _vist = "";

    public Boble()
    {
        Visibility = Visibility.Collapsed;
        MaxWidth = 640;
        AutomationProperties.SetLiveSetting(this, Microsoft.UI.Xaml.Automation.Peers.AutomationLiveSetting.Polite);
        Content = new Border { Background = Ui.Boble, CornerRadius = new CornerRadius(8), Padding = new Thickness(16, 7, 16, 8), Child = _rad };
    }

    /// <param name="nokkel">Lik nøkkel = boblen som alt står der.</param>
    public void Vis(string? nokkel, string tekst, params (string Navn, string? Ikon, Action Trykk)[] knapper)
    {
        if (nokkel == null)
        {
            if (_vist.Length > 0) Visibility = Visibility.Collapsed;
            _vist = "";
            return;
        }
        if (nokkel + tekst == _vist) return;
        _vist = nokkel + tekst;
        _rad.Children.Clear();
        var valg = new StackPanel { Orientation = Orientation.Horizontal };
        foreach (var (navn, ikon, trykk) in knapper)
        {
            var b = Ui.Knapp(ikon == null ? navn : "", trykk, ikon, Stil.Lenke, navn, str: 14);
            if (ikon == null) (b.Foreground, b.Padding, b.MinHeight) = (Ui.Lys, new Thickness(4, 1, 4, 2), 24);
            if (b.Content is TextBlock t) t.Foreground = Ui.Lys;
            valg.Children.Add(b);
        }
        Grid innhold = Ui.Kolonner("*aa", 4, Ui.T(tekst), knapper.Length > 0 && knapper[0].Ikon == null ? Ui.T("·") : null, valg);
        _rad.Children.Add(innhold);
        AutomationProperties.SetName(this, tekst);
        if (Visibility == Visibility.Visible) return;
        Visibility = Visibility.Visible;
        Bevegelse.Inn(this);
    }
}
