namespace Brev.Core;

/// <summary>Hvor i køen en operasjon mot e-postserveren stiller seg (se <see cref="Mappeko"/>).</summary>
public enum MailPrioritet
{
    /// <summary>Det Tor nettopp trykket på (en mappe, en e-post): foran alt som venter, nyeste trykk først.</summary>
    Forst,
    /// <summary>Vanlig arbeid (innboksen, flytting, merking), i den rekkefølgen det kom.</summary>
    Vanlig,
    /// <summary>Bakgrunnsarbeid (det lokale lageret, adresseforslag, stille oppdatering): bare når ingenting annet venter.</summary>
    Bakgrunn,
}

/// <summary>
/// Køen foran IMAP-forbindelsen til én konto (som MailService.inMailbox «først/avbrytbar» på iPhone/Mac, 21.12.2026).
/// Bare én operasjon går om gangen. Når den er ferdig, slipper den som har høyest prioritet til: det Tor trykket på
/// går foran vanlig arbeid, som går foran bakgrunnsarbeid. En operasjon som blir avbrutt mens den står i kø,
/// tas ut av køen og kjøres aldri.
/// </summary>
public sealed class Mappeko
{
    private sealed class Venter
    {
        public readonly TaskCompletionSource<bool> Signal = new(TaskCreationOptions.RunContinuationsAsynchronously);
        public CancellationTokenRegistration Avbryt;
    }

    private readonly object _laas = new();
    private readonly LinkedList<Venter>[] _ko = { new(), new(), new() };
    private bool _opptatt;

    /// <summary>Hvor mange operasjoner som er tatt ut av køen fordi de ble avbrutt før de slapp til.</summary>
    public int Droppet { get; private set; }

    /// <summary>Hvor mange som står i kø nå (alle prioriteter).</summary>
    public int IKo
    {
        get
        {
            lock (_laas) return _ko[0].Count + _ko[1].Count + _ko[2].Count;
        }
    }

    /// <summary>
    /// Venter på tur. Ferdig når operasjonen kan starte – da MÅ <see cref="Slipp"/> kalles når den er ferdig.
    /// Avbrytes den mens den står i kø, kastes <see cref="OperationCanceledException"/> og plassen er borte.
    /// </summary>
    public Task VentAsync(MailPrioritet prioritet, CancellationToken avbryt = default)
    {
        avbryt.ThrowIfCancellationRequested();
        Venter venter;
        lock (_laas)
        {
            if (!_opptatt)
            {
                _opptatt = true;
                return Task.CompletedTask;
            }
            venter = new Venter();
            _ko[(int)prioritet].AddLast(venter);
        }
        if (avbryt.CanBeCanceled)
        {
            venter.Avbryt = avbryt.Register(() =>
            {
                bool fjernet;
                lock (_laas)
                {
                    fjernet = _ko[(int)prioritet].Remove(venter);
                    if (fjernet) Droppet++;
                }
                if (fjernet) venter.Signal.TrySetCanceled(avbryt);
            });
        }
        return venter.Signal.Task;
    }

    /// <summary>Operasjonen er ferdig: neste i køen slipper til.</summary>
    public void Slipp()
    {
        Venter? neste = null;
        lock (_laas)
        {
            // Det Tor trykket på sist, går aller først; ellers i den rekkefølgen det kom
            if (_ko[0].Last is { } forst)
            {
                neste = forst.Value;
                _ko[0].RemoveLast();
            }
            else if (_ko[1].First is { } vanlig)
            {
                neste = vanlig.Value;
                _ko[1].RemoveFirst();
            }
            else if (_ko[2].First is { } bakgrunn)
            {
                neste = bakgrunn.Value;
                _ko[2].RemoveFirst();
            }
            else
            {
                _opptatt = false;
            }
        }
        if (neste != null)
        {
            neste.Avbryt.Dispose();
            neste.Signal.TrySetResult(true);
        }
    }
}
