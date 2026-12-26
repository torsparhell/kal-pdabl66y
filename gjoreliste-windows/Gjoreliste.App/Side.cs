namespace Gjoremal;

/// <summary>Noe som er åpnet og fyller vinduet: en oppgave, innstillingene, et spill. Tilbakeknappen og Esc lukker den.</summary>
internal abstract class Side
{
    protected Side(Skall s) => S = s;

    protected Skall S { get; }
    protected Motor M => S.Motor;

    /// <summary>Navnet på siden, til tilbakeknappen på det som åpnes herfra.</summary>
    public abstract string Navn { get; }
    public abstract FrameworkElement Innhold { get; }
    /// <summary>Knappene ved siden av tilbakeknappen.</summary>
    public virtual IReadOnlyList<UIElement> Knapper => Array.Empty<UIElement>();
    /// <summary>Oppgaven talen gjelder.</summary>
    public virtual string? OppgaveId => null;
    /// <summary>Motoren har noe nytt.</summary>
    public virtual void Oppdater() { }
    /// <summary>Siden er framme, også når noe over den ble lukket.</summary>
    public virtual void Vist() { }
    /// <summary>Lagre det som er skrevet. Kalles når siden lukkes, og når appen avslutter.</summary>
    public virtual void Lagre() { }
    /// <summary>Siden er lukket for godt.</summary>
    public virtual void Lukket() { }
    /// <summary>En tast. Sann = brukt.</summary>
    public virtual bool Tast(VirtualKey tast, bool ctrl, bool skift, bool alt, bool iFelt) => false;

    /// <summary>En rulleflate med luften fra skissen. Innholdet er høyst så bredt at linjene kan leses.</summary>
    protected static ScrollViewer Rull(UIElement innhold, double maks = 1000) => new()
    {
        Content = new Grid { Padding = new Thickness(Ui.Marg, 18, Ui.Marg, 80), Children = { new Grid { MaxWidth = maks, HorizontalAlignment = HorizontalAlignment.Stretch, Children = { innhold } } } },
        VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollMode = ScrollMode.Disabled,
    };
}
