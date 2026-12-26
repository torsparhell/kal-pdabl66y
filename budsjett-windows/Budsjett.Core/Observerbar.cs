using System.ComponentModel;
using System.Runtime.CompilerServices;

namespace Budsjett.Core;

/// <summary>Grunnlaget for alt skjermen binder seg til. Endringer meldes på tråden de skjer på, og det er skjermens tråd.</summary>
public abstract class Observerbar : INotifyPropertyChanged
{
    public event PropertyChangedEventHandler? PropertyChanged;

    protected bool Sett<T>(ref T felt, T verdi, [CallerMemberName] string? navn = null)
    {
        if (EqualityComparer<T>.Default.Equals(felt, verdi)) return false;
        felt = verdi;
        Meld(navn);
        return true;
    }

    /// <summary>Uten navn: alt på siden kan være endret.</summary>
    protected void Meld(string? navn = null) => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(navn ?? ""));
}
