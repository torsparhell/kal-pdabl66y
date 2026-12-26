namespace Almanakk.Skjerm;

/// <summary>Dato og klokkeslett. Klokka kan velges i lista eller skrives: «930», «9.30» og «09:30» er det samme.</summary>
internal sealed partial class Datofelt : UserControl
{
    private readonly CalendarDatePicker _dag = new() { FirstDayOfWeek = Windows.Globalization.DayOfWeek.Monday, Language = "nb-NO", DateFormat = "{dayofweek.abbreviated} {day.integer}. {month.abbreviated} {year.full}", MinWidth = 180, PlaceholderText = "Velg dag" };
    private readonly ComboBox _kl = new() { IsEditable = true, Width = 104 };
    private readonly TextBlock _feil = Ui.T("", 12, Ui.Oransje);
    private bool _setter;
    private DateTimeOffset _verdi;
    public event Action<DateTimeOffset>? Endret;

    public Datofelt(string navn)
    {
        for (int m = 0; m < 24 * 60; m += 30) _kl.Items.Add($"{m / 60:00}:{m % 60:00}");
        _dag.Navn(navn + ", dag");
        _kl.Navn(navn + ", klokkeslett");
        Content = Ui.Stabel(3, Ui.Rad(8, _dag, _kl), _feil);
        _feil.Visibility = Visibility.Collapsed;
        _dag.DateChanged += (_, e) => { if (!_setter && e.NewDate is { } d) Sett(Tid.FraLokal(d.LocalDateTime.Date + Tid.Lokal(_verdi).TimeOfDay)); };
        _kl.SelectionChanged += (_, _) => { if (!_setter && _kl.SelectedItem is string s) Les(s); };
        _kl.TextSubmitted += (_, e) => { e.Handled = true; Les(e.Text); };
        // Teksten i en skrivbar nedtrekksliste blir borte når den settes før lista er tegnet
        _kl.Loaded += (_, _) => { if (_verdi == default) return; _setter = true; _kl.Text = ""; _kl.Text = Norsk.Klokke(_verdi); _setter = false; };
        _kl.LostFocus += (_, _) => { if (!_setter) Les(_kl.Text); };
    }

    public void Vis(DateTimeOffset verdi, bool medKlokke)
    {
        _setter = true;
        bool ny = verdi != _verdi;
        _verdi = verdi;
        var l = Tid.Lokal(verdi);
        _dag.Date = new DateTimeOffset(l.Date.AddHours(12));
        _kl.Visibility = medKlokke ? Visibility.Visible : Visibility.Collapsed;
        if (ny || _kl.Text == "") { _kl.Text = Norsk.Klokke(verdi); _feil.Visibility = Visibility.Collapsed; }
        _setter = false;
    }

    private bool Les(string t)
    {
        if (_kl.Visibility == Visibility.Collapsed) return true;
        if (Klokkefelt.Tolk(t) is not var (h, m)) { _feil.Text = Klokkefelt.Ugyldig(t); _feil.Visibility = Visibility.Visible; return false; }
        _feil.Visibility = Visibility.Collapsed;
        Sett(Tid.Kl(_verdi, h, m));
        return true;
    }

    /// <summary>
    /// Leser det som står i feltet nå. Med Ctrl+S har feltet fortsatt fokus, og det Tor nettopp skrev er ikke meldt ennå. Gir
    /// feilteksten når det ikke er et klokkeslett.
    /// </summary>
    public string? LesNaa()
    {
        if (!_kl.IsLoaded || _kl.Visibility == Visibility.Collapsed) return null;
        string t = Skrivefelt(_kl)?.Text ?? _kl.Text;
        return Les(t) ? null : Klokkefelt.Ugyldig(t);
    }
    public DateTimeOffset Verdi => _verdi;

    internal static TextBox? Skrivefelt(DependencyObject o)
    {
        for (int i = 0; i < VisualTreeHelper.GetChildrenCount(o); i++)
        {
            var b = VisualTreeHelper.GetChild(o, i);
            if ((b as TextBox ?? Skrivefelt(b)) is { } t) return t;
        }
        return null;
    }
    internal ComboBox Klokke => _kl;

    private void Sett(DateTimeOffset d)
    {
        if (d == _verdi) return;
        Vis(d, _kl.Visibility == Visibility.Visible);
        Endret?.Invoke(d);
    }
}
