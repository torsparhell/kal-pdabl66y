using System.Collections.Concurrent;
using MailKit;
using MailKit.Net.Imap;
using MailKit.Net.Smtp;
using MailKit.Search;
using MailKit.Security;
using MimeKit;

namespace Brev.Core;

/// <summary>Hva slags flytting som ble gjort (til angre-bobla).</summary>
public enum MoveKind
{
    Archive,
    Delete,
    Move,
}

/// <summary>
/// Alt som trengs for å angre en flytting: hvor e-posten lå, hvor den havnet og (når serveren
/// oppgir det, UIDPLUS) hvilken UID den fikk der. Sendes til <see cref="MailService.UndoMoveAsync"/>.
/// </summary>
public sealed record MoveResult
{
    public Guid AccountId { get; init; }
    public MoveKind Kind { get; init; }
    public string SourceFolder { get; init; } = "";
    public string DestinationFolder { get; init; } = "";
    public uint SourceUid { get; init; }
    /// <summary>UID-en i målmappen. null når serveren ikke oppgir den – da letes e-posten opp på Message-ID.</summary>
    public uint? DestinationUid { get; init; }
    public string? MessageId { get; init; }
    /// <summary>
    /// Arkivert i Gmail: e-posten ligger fortsatt i «All Mail» og har bare mistet innboks-etiketten.
    /// Angre gir etiketten tilbake ved å kopiere til innboksen.
    /// </summary>
    public bool GmailArchive { get; init; }
}

/// <summary>En konto som ikke kunne hentes i samlet innboks.</summary>
public sealed record AccountFailure(Guid AccountId, MailException Error);

/// <summary>Samlet innboks: e-post fra alle kontoene, nyeste først, og kontoene som feilet.</summary>
public sealed record UnifiedInbox(IReadOnlyList<MessageSummary> Messages, IReadOnlyList<AccountFailure> Failures)
{
    /// <summary>
    /// E-postene som skal stå i innboksen: de ferske, og de fra før for kontoene som ikke svarte nå – ellers ble
    /// innboksen tom når nettet falt ut. <paramref name="borte"/> sier om en gammel rad er flyttet eller slettet.
    /// </summary>
    public IReadOnlyList<MessageSummary> MedGamle(IEnumerable<MessageSummary> gamle, Func<MessageSummary, bool> borte)
    {
        if (Failures.Count == 0) return Messages;
        var feilet = Failures.Select(f => f.AccountId).ToHashSet();
        return MailService.Merge(new[] { Messages, gamle.Where(m => feilet.Contains(m.AccountId) && !borte(m)).ToList() });
    }
}

/// <summary>Resultatet av en sending.</summary>
/// <param name="MessageId">Message-ID-en e-posten fikk.</param>
/// <param name="SentCopyWarning">
/// Satt når e-posten ER sendt, men kopien ikke kunne legges i Sendt. Teksten kan vises til brukeren.
/// </param>
public sealed record SendOutcome(string MessageId, string? SentCopyWarning);

/// <summary>
/// Henter, flytter og sender e-post. Én IMAP-forbindelse per konto, én operasjon om gangen på den,
/// og forbindelsen kobles opp igjen av seg selv når den har falt ned.
/// Å hente innholdet i en e-post merker den ALDRI som lest – det gjør bare <see cref="SetReadAsync"/>.
/// </summary>
public sealed class MailService : IAsyncDisposable
{
    /// <summary>Bilder i teksten større enn dette hentes ikke automatisk sammen med innholdet.</summary>
    private const uint MaxInlineImageBytes = 8 * 1024 * 1024;

    /// <summary>Kalenderdeler (.ics) større enn dette hentes ikke for å lage linja om møtet.</summary>
    private const uint MaxCalendarBytes = 1024 * 1024;

    private readonly ISecretStore _secrets;
    private readonly GoogleAuth? _google;
    private readonly ConcurrentDictionary<Guid, Connection> _connections = new();

    /// <summary>Tidsavbrudd for hver kommando mot serveren.</summary>
    public TimeSpan CommandTimeout { get; set; } = TimeSpan.FromSeconds(30);

    /// <summary>Tidsavbrudd for hver kommando mot SMTP-serveren (sending).</summary>
    private static readonly TimeSpan SmtpTimeout = TimeSpan.FromMinutes(2);

    /// <param name="google">Trengs bare for Gmail-kontoer.</param>
    public MailService(ISecretStore secrets, GoogleAuth? google = null)
    {
        _secrets = secrets ?? throw new ArgumentNullException(nameof(secrets));
        _google = google;
    }

    // =====================================================================
    // Tilkobling
    // =====================================================================

    private sealed class Connection
    {
        /// <summary>Køen foran forbindelsen: det Tor trykket på først, bakgrunnsarbeid sist (se <see cref="Mappeko"/>).</summary>
        public readonly Mappeko Ko = new();
        public ImapClient? Client;
        /// <summary>Mappene på serveren. Hører til <see cref="Client"/> og hentes på nytt etter ny tilkobling.</summary>
        public IList<IMailFolder>? Folders;

        public async Task ResetAsync()
        {
            var client = Client;
            Client = null;
            Folders = null;
            if (client == null) return;
            try
            {
                if (client.IsConnected)
                {
                    using var kort = new CancellationTokenSource(TimeSpan.FromSeconds(3));
                    await client.DisconnectAsync(true, kort.Token).ConfigureAwait(false);
                }
            }
            catch (Exception)
            {
                // Forbindelsen var alt borte
            }
            finally
            {
                client.Dispose();
            }
        }
    }

    /// <summary>Kjører én operasjon på kontoens forbindelse. Kobler til ved behov, og prøver én gang til når forbindelsen falt ned.</summary>
    private async Task<T> RunAsync<T>(Account account, Func<Connection, ImapClient, CancellationToken, Task<T>> operation, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(account);
        var connection = _connections.GetOrAdd(account.Id, _ => new Connection());
        var prioritet = Prioritet;
        var foran = connection.Ko.IKo;
        var ventet = System.Diagnostics.Stopwatch.StartNew();
        try
        {
            // Avbrytes bare mens den venter: en henting som alt er i gang får gjøre seg ferdig (ellers må
            // forbindelsen kobles opp på nytt, og det du trykket på etterpå må vente på det)
            var iKo = _avbrytIKo.Value;
            if (iKo.CanBeCanceled && cancellationToken.CanBeCanceled)
            {
                using var begge = CancellationTokenSource.CreateLinkedTokenSource(iKo, cancellationToken);
                await connection.Ko.VentAsync(prioritet, begge.Token).ConfigureAwait(false);
            }
            else
            {
                await connection.Ko.VentAsync(prioritet, iKo.CanBeCanceled ? iKo : cancellationToken).ConfigureAwait(false);
            }
        }
        catch (OperationCanceledException)
        {
            // Avbrutt mens den sto i kø (Tor valgte noe annet): tatt ut av køen, kjøres aldri
            Logg?.Invoke($"Mappekø ({MailErrors.Navn(account)}): en henting ble avbrutt i køen etter {ventet.ElapsedMilliseconds} ms og kjøres ikke");
            throw;
        }
        try
        {
            if (prioritet == MailPrioritet.Forst && (foran > 0 || ventet.ElapsedMilliseconds >= 20))
                Logg?.Invoke($"Mappekø ({MailErrors.Navn(account)}): det du trykket på gikk foran {foran} som sto i kø, og ventet {ventet.ElapsedMilliseconds} ms på den som var i gang");
            for (var attempt = 0; ; attempt++)
            {
                try
                {
                    var client = await EnsureConnectedAsync(account, connection, cancellationToken).ConfigureAwait(false);
                    return await operation(connection, client, cancellationToken).ConfigureAwait(false);
                }
                catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
                {
                    // En avbrutt kommando kan etterlate forbindelsen midt i et svar – start med ny neste gang
                    await connection.ResetAsync().ConfigureAwait(false);
                    throw;
                }
                catch (Exception ex) when (ex is not MailException)
                {
                    var lost = MailErrors.IsConnectionLoss(ex) || ex is OperationCanceledException or TimeoutException;
                    if (lost) await connection.ResetAsync().ConfigureAwait(false);
                    if (lost && attempt == 0 && ex is not OperationCanceledException and not TimeoutException) continue;
                    if (ex is OperationCanceledException)
                        throw MailErrors.Translate(new TimeoutException("Tidsavbrudd mot serveren.", ex), account);
                    throw MailErrors.Translate(ex, account);
                }
            }
        }
        finally
        {
            connection.Ko.Slipp();
        }
    }

    // ---- Prioritet i køen ----

    private static readonly AsyncLocal<MailPrioritet?> _prioritet = new();
    private static readonly AsyncLocal<CancellationToken> _avbrytIKo = new();

    /// <summary>Prioriteten kallene herfra stiller seg i køen med (vanlig når ingenting annet er sagt).</summary>
    public static MailPrioritet Prioritet => _prioritet.Value ?? MailPrioritet.Vanlig;

    /// <summary>
    /// Kall mot serveren inne i denne blokka stiller seg i køen med denne prioriteten:
    /// <c>using (MailService.Med(MailPrioritet.Bakgrunn)) { await … }</c>. Gjelder også det som ventes på inni blokka.
    /// </summary>
    /// <param name="avbrytIKo">
    /// Avbrytes denne mens et kall står i kø, tas kallet ut av køen og kjøres aldri (OperationCanceledException).
    /// Et kall som alt er i gang, gjør seg ferdig.
    /// </param>
    public static IDisposable Med(MailPrioritet prioritet, CancellationToken avbrytIKo = default)
    {
        var blokk = new PrioritetBlokk(_prioritet.Value, _avbrytIKo.Value);
        _prioritet.Value = prioritet;
        _avbrytIKo.Value = avbrytIKo;
        return blokk;
    }

    private sealed class PrioritetBlokk : IDisposable
    {
        private readonly MailPrioritet? _forrige;
        private readonly CancellationToken _forrigeAvbryt;
        public PrioritetBlokk(MailPrioritet? forrige, CancellationToken forrigeAvbryt)
        {
            _forrige = forrige;
            _forrigeAvbryt = forrigeAvbryt;
        }
        public void Dispose()
        {
            _prioritet.Value = _forrige;
            _avbrytIKo.Value = _forrigeAvbryt;
        }
    }

    /// <summary>Appen kan sette denne for å få køens hendelser i loggen (hva som gikk foran, hva som ble droppet).</summary>
    public static Action<string>? Logg { get; set; }

    private Task RunAsync(Account account, Func<Connection, ImapClient, CancellationToken, Task> operation, CancellationToken cancellationToken) =>
        RunAsync<bool>(account, async (connection, client, ct) =>
        {
            await operation(connection, client, ct).ConfigureAwait(false);
            return true;
        }, cancellationToken);

    private async Task<ImapClient> EnsureConnectedAsync(Account account, Connection connection, CancellationToken cancellationToken)
    {
        if (connection.Client is { IsConnected: true, IsAuthenticated: true } ready) return ready;
        await connection.ResetAsync().ConfigureAwait(false);

        if (string.IsNullOrWhiteSpace(account.ImapHost))
            throw new MailException(MailErrorKind.Network,
                $"Kontoen {MailErrors.Navn(account)} mangler navnet på IMAP-serveren. Fyll det inn under kontoen i Innstillinger.", account.Id);

        var client = new ImapClient { Timeout = (int)CommandTimeout.TotalMilliseconds };
        try
        {
            var options = account.ImapPort switch
            {
                993 => SecureSocketOptions.SslOnConnect,
                143 => SecureSocketOptions.StartTls,
                _ => SecureSocketOptions.Auto,
            };
            await client.ConnectAsync(account.ImapHost.Trim(), account.ImapPort, options, cancellationToken).ConfigureAwait(false);
            await AuthenticateAsync(client, account, cancellationToken).ConfigureAwait(false);
        }
        catch
        {
            client.Dispose();
            throw;
        }
        connection.Client = client;
        return client;
    }

    /// <summary>Logger inn på IMAP eller SMTP: XOAUTH2 for Gmail, ellers brukernavn og passord.</summary>
    private async Task AuthenticateAsync(IMailService service, Account account, CancellationToken cancellationToken)
    {
        if (account.UsesGoogleLogin)
        {
            if (_google == null)
                throw new MailException(MailErrorKind.NeedsGoogleSignIn,
                    "Denne utgaven av Brev er bygget uten Google-innlogging, så Gmail-kontoer kan ikke brukes. Installer en nyere utgave av Brev.", account.Id);

            var token = await _google.GetAccessTokenAsync(account.Id, cancellationToken).ConfigureAwait(false);
            try
            {
                await service.AuthenticateAsync(new SaslMechanismOAuth2(account.LoginName, token), cancellationToken).ConfigureAwait(false);
            }
            catch (AuthenticationException) when (service.IsConnected)
            {
                // Nøkkelen kan være trukket tilbake før tiden – hent en ny og prøv én gang til
                _google.InvalidateAccessToken(account.Id);
                token = await _google.GetAccessTokenAsync(account.Id, cancellationToken).ConfigureAwait(false);
                await service.AuthenticateAsync(new SaslMechanismOAuth2(account.LoginName, token), cancellationToken).ConfigureAwait(false);
            }
            return;
        }

        var password = _secrets.Get(SecretKeys.Password(account.Id));
        if (string.IsNullOrEmpty(password))
            throw new MailException(MailErrorKind.MissingPassword,
                $"Passordet for {MailErrors.Navn(account)} er ikke lagret på denne maskinen. Skriv det inn under kontoen i Innstillinger.", account.Id);
        await service.AuthenticateAsync(account.LoginName, password, cancellationToken).ConfigureAwait(false);
    }

    /// <summary>
    /// Prøver innlogging mot både IMAP og SMTP (brukes når en konto legges til). Kaster
    /// <see cref="MailException"/> med forklaring når noe ikke stemmer.
    /// </summary>
    public async Task TestConnectionAsync(Account account, CancellationToken cancellationToken = default)
    {
        await RunAsync(account, (_, client, ct) => client.NoOpAsync(ct), cancellationToken).ConfigureAwait(false);
        using var smtp = await ConnectSmtpAsync(account, cancellationToken).ConfigureAwait(false);
        await DisconnectQuietlyAsync(smtp).ConfigureAwait(false);
    }

    /// <summary>Kobler fra kontoen (f.eks. når den fjernes eller innstillingene endres).</summary>
    public async Task DisconnectAsync(Guid accountId)
    {
        if (!_connections.TryRemove(accountId, out var connection)) return;
        // Bakerst: det som alt står i kø (en arkivering, for eksempel), skal bli ferdig på denne forbindelsen først
        await connection.Ko.VentAsync(MailPrioritet.Bakgrunn).ConfigureAwait(false);
        try { await connection.ResetAsync().ConfigureAwait(false); }
        finally { connection.Ko.Slipp(); }
    }

    public async ValueTask DisposeAsync()
    {
        foreach (var id in _connections.Keys.ToList())
            await DisconnectAsync(id).ConfigureAwait(false);
    }

    // =====================================================================
    // Mapper
    // =====================================================================

    private static async Task<IList<IMailFolder>> LoadFoldersAsync(Connection connection, ImapClient client, CancellationToken cancellationToken)
    {
        if (connection.Folders != null) return connection.Folders;
        var root = client.PersonalNamespaces.Count > 0 ? client.PersonalNamespaces[0] : new FolderNamespace('/', "");
        var folders = (await client.GetFoldersAsync(root, StatusItems.None, false, cancellationToken).ConfigureAwait(false)).ToList();
        if (!folders.Any(f => string.Equals(f.FullName, client.Inbox.FullName, StringComparison.OrdinalIgnoreCase)))
            folders.Insert(0, client.Inbox);
        connection.Folders = folders;
        return folders;
    }

    internal static FolderInfo Describe(IMailFolder folder)
    {
        var a = folder.Attributes;
        MailFolderKind? kind = null;
        if ((a & FolderAttributes.Inbox) != 0) kind = MailFolderKind.Inbox;
        else if ((a & FolderAttributes.Sent) != 0) kind = MailFolderKind.Sent;
        else if ((a & FolderAttributes.Drafts) != 0) kind = MailFolderKind.Drafts;
        else if ((a & FolderAttributes.Trash) != 0) kind = MailFolderKind.Trash;
        else if ((a & FolderAttributes.Junk) != 0) kind = MailFolderKind.Spam;
        else if ((a & FolderAttributes.Archive) != 0) kind = MailFolderKind.Archive;
        var selectable = (a & (FolderAttributes.NoSelect | FolderAttributes.NonExistent)) == 0;
        return new FolderInfo(folder.FullName, folder.Name, kind, (a & FolderAttributes.All) != 0, selectable);
    }

    /// <summary>Finner en spesialmappe. Lager den når den mangler og <paramref name="create"/> er satt.</summary>
    private static async Task<IMailFolder> SpecialFolderAsync(Account account, Connection connection, ImapClient client,
        MailFolderKind kind, bool create, CancellationToken cancellationToken)
    {
        if (kind == MailFolderKind.Inbox) return client.Inbox;

        var folders = await LoadFoldersAsync(connection, client, cancellationToken).ConfigureAwait(false);
        var hit = SpecialFolders.Resolve(kind, folders.Select(Describe), account.Kind == AccountKind.Gmail);
        if (hit != null)
        {
            var folder = folders.FirstOrDefault(f => f.FullName == hit.FullName);
            if (folder != null) return folder;
        }

        if (create)
        {
            var root = client.PersonalNamespaces.Count > 0 ? client.PersonalNamespaces[0] : new FolderNamespace('/', "");
            var parent = client.GetFolder(root);
            var created = await parent.CreateAsync(SpecialFolders.DefaultName(kind), true, cancellationToken).ConfigureAwait(false);
            connection.Folders = null;
            if (created != null) return created;
        }

        throw new MailException(MailErrorKind.FolderMissing,
            $"Fant ingen mappe for {Mappenavn(kind)} hos {MailErrors.Navn(account)}. Lag mappen i webposten til kontoen, og prøv igjen.", account.Id);
    }

    private static string Mappenavn(MailFolderKind kind) => kind switch
    {
        MailFolderKind.Inbox => "innboksen",
        MailFolderKind.Sent => "sendt e-post",
        MailFolderKind.Drafts => "kladder",
        MailFolderKind.Archive => "arkivet",
        MailFolderKind.Trash => "papirkurven",
        MailFolderKind.Spam => "søppelpost",
        _ => kind.ToString(),
    };

    private static async Task<IMailFolder> FolderAsync(Connection connection, ImapClient client, string path, CancellationToken cancellationToken)
    {
        if (string.IsNullOrEmpty(path) || string.Equals(path, "INBOX", StringComparison.OrdinalIgnoreCase)) return client.Inbox;
        var known = connection.Folders?.FirstOrDefault(f => f.FullName == path);
        if (known != null) return known;
        return await client.GetFolderAsync(path, cancellationToken).ConfigureAwait(false);
    }

    /// <summary>
    /// Åpner mappen. Lesing åpner den skrivebeskyttet (da KAN ikke serveren merke noe som lest);
    /// endringer åpner den for skriving. En mappe som alt er åpen med nok tilgang, brukes som den er.
    /// </summary>
    private static async Task OpenAsync(ImapClient client, IMailFolder folder, bool write, CancellationToken cancellationToken)
    {
        if (folder.IsOpen && (!write || folder.Access == FolderAccess.ReadWrite))
        {
            // Får med seg ny e-post og endringer siden sist
            await client.NoOpAsync(cancellationToken).ConfigureAwait(false);
            if (folder.IsOpen) return;
        }
        await folder.OpenAsync(write ? FolderAccess.ReadWrite : FolderAccess.ReadOnly, cancellationToken).ConfigureAwait(false);
    }

    private static void CheckValidity(Account account, IMailFolder folder, uint expected)
    {
        if (expected != 0 && folder.UidValidity != 0 && folder.UidValidity != expected)
            throw new MailException(MailErrorKind.MessageMissing,
                $"Mappen «{folder.Name}» er bygget opp på nytt på serveren, så lista i Brev er utdatert. Oppdater lista og prøv igjen.", account.Id);
    }

    /// <summary>Navnet på spesialmappen hos kontoen («[Gmail]/Sent Mail» osv.), eller null når kontoen ikke har den.</summary>
    public Task<string?> GetFolderNameAsync(Account account, MailFolderKind kind, CancellationToken cancellationToken = default) =>
        RunAsync<string?>(account, async (connection, client, ct) =>
        {
            if (kind == MailFolderKind.Inbox) return client.Inbox.FullName;
            var folders = await LoadFoldersAsync(connection, client, ct).ConfigureAwait(false);
            return SpecialFolders.Resolve(kind, folders.Select(Describe), account.Kind == AccountKind.Gmail)?.FullName;
        }, cancellationToken);

    /// <summary>Mappene på serveren som kan åpnes (til «Flytt til»).</summary>
    public Task<IReadOnlyList<FolderInfo>> ListFoldersAsync(Account account, bool refresh = false, CancellationToken cancellationToken = default) =>
        RunAsync<IReadOnlyList<FolderInfo>>(account, async (connection, client, ct) =>
        {
            if (refresh) connection.Folders = null;
            var folders = await LoadFoldersAsync(connection, client, ct).ConfigureAwait(false);
            return folders.Select(Describe).Where(f => f.Selectable).ToList();
        }, cancellationToken);

    // =====================================================================
    // Lese
    // =====================================================================

    /// <summary>De nyeste e-postene i en spesialmappe, nyeste først. Mangler mappen, er lista tom.</summary>
    public Task<IReadOnlyList<MessageSummary>> FetchSummariesAsync(Account account, MailFolderKind kind, int limit = 60, CancellationToken cancellationToken = default) =>
        RunAsync<IReadOnlyList<MessageSummary>>(account, async (connection, client, ct) =>
        {
            IMailFolder folder;
            try
            {
                folder = await SpecialFolderAsync(account, connection, client, kind, create: false, ct).ConfigureAwait(false);
            }
            catch (MailException ex) when (ex.Kind == MailErrorKind.FolderMissing)
            {
                return Array.Empty<MessageSummary>();
            }
            return await FetchNewestAsync(account, client, folder, limit, ct).ConfigureAwait(false);
        }, cancellationToken);

    /// <summary>
    /// De nyeste flaggede (festede) e-postene i en spesialmappe, nyeste først – til «Festet», som også viser
    /// arkivert e-post du har festet. Mangler mappen, er lista tom.
    /// </summary>
    public Task<IReadOnlyList<MessageSummary>> FetchFlaggedAsync(Account account, MailFolderKind kind, int limit = 50, CancellationToken cancellationToken = default) =>
        RunAsync<IReadOnlyList<MessageSummary>>(account, async (connection, client, ct) =>
        {
            IMailFolder folder;
            try
            {
                folder = await SpecialFolderAsync(account, connection, client, kind, create: false, ct).ConfigureAwait(false);
            }
            catch (MailException ex) when (ex.Kind == MailErrorKind.FolderMissing)
            {
                return Array.Empty<MessageSummary>();
            }
            await OpenAsync(client, folder, write: false, ct).ConfigureAwait(false);
            var treff = await folder.SearchAsync(SearchQuery.Flagged, ct).ConfigureAwait(false);
            if (treff.Count == 0 || limit <= 0) return Array.Empty<MessageSummary>();
            IList<UniqueId> uids = treff.OrderByDescending(u => u.Id).Take(limit).ToList();

            const MessageSummaryItems basis = MessageSummaryItems.UniqueId | MessageSummaryItems.Envelope | MessageSummaryItems.Flags
                | MessageSummaryItems.InternalDate | MessageSummaryItems.BodyStructure | MessageSummaryItems.References;
            IList<IMessageSummary> fetched;
            try
            {
                fetched = await folder.FetchAsync(uids, basis | MessageSummaryItems.PreviewText, ct).ConfigureAwait(false);
            }
            catch (ImapCommandException)
            {
                fetched = await folder.FetchAsync(uids, basis, ct).ConfigureAwait(false);
            }
            var validity = folder.UidValidity;
            return fetched
                .Where(s => s.UniqueId.IsValid)
                .Select(s => ToSummary(account.Id, folder.FullName, validity, s))
                .OrderByDescending(m => m.Date)
                .ToList();
        }, cancellationToken);

    /// <summary>
    /// Mottakerne (Til og Kopi) i de nyeste e-postene i Sendt, med datoen de ble sendt. Henter bare hodene,
    /// ikke innhold eller forhåndsvisning. Mangler Sendt-mappa, er lista tom. Til adresseforslagene.
    /// </summary>
    public Task<IReadOnlyList<(EmailAddress Adresse, DateTimeOffset Dato)>> FetchSentRecipientsAsync(Account account, int limit = 500, CancellationToken cancellationToken = default) =>
        RunAsync<IReadOnlyList<(EmailAddress Adresse, DateTimeOffset Dato)>>(account, async (connection, client, ct) =>
        {
            var ut = new List<(EmailAddress Adresse, DateTimeOffset Dato)>();
            IMailFolder folder;
            try
            {
                folder = await SpecialFolderAsync(account, connection, client, MailFolderKind.Sent, create: false, ct).ConfigureAwait(false);
            }
            catch (MailException ex) when (ex.Kind == MailErrorKind.FolderMissing)
            {
                return ut;
            }
            await OpenAsync(client, folder, write: false, ct).ConfigureAwait(false);
            if (limit <= 0 || folder.Count == 0) return ut;
            var min = Math.Max(0, folder.Count - limit);
            var fetched = await folder.FetchAsync(min, -1,
                MessageSummaryItems.UniqueId | MessageSummaryItems.Envelope | MessageSummaryItems.InternalDate, ct).ConfigureAwait(false);
            foreach (var s in fetched)
            {
                var dato = s.Envelope?.Date ?? s.InternalDate ?? DateTimeOffset.MinValue;
                foreach (var a in Addresses(s.Envelope?.To).Concat(Addresses(s.Envelope?.Cc)))
                {
                    if (!string.IsNullOrWhiteSpace(a.Address)) ut.Add((a, dato));
                }
            }
            return ut;
        }, cancellationToken);

    /// <summary>
    /// Hodene (uten forhåndsvisning) til de nyeste e-postene i en spesialmappe – til det lokale lageret.
    /// Mangler mappen, er lista tom.
    /// </summary>
    /// <param name="skip">Hopp over så mange av de nyeste (for å hente i flere små biter, så annet slipper til imellom).</param>
    public Task<IReadOnlyList<MessageSummary>> FetchHeadersAsync(Account account, MailFolderKind kind, int limit, int skip = 0, CancellationToken cancellationToken = default) =>
        RunAsync<IReadOnlyList<MessageSummary>>(account, async (connection, client, ct) =>
        {
            IMailFolder folder;
            try
            {
                folder = await SpecialFolderAsync(account, connection, client, kind, create: false, ct).ConfigureAwait(false);
            }
            catch (MailException ex) when (ex.Kind == MailErrorKind.FolderMissing)
            {
                return Array.Empty<MessageSummary>();
            }
            await OpenAsync(client, folder, write: false, ct).ConfigureAwait(false);
            var siste = folder.Count - 1 - Math.Max(0, skip);
            if (limit <= 0 || siste < 0) return Array.Empty<MessageSummary>();
            var min = Math.Max(0, siste - limit + 1);
            var fetched = await folder.FetchAsync(min, siste, HodeDeler, ct).ConfigureAwait(false);
            var validity = folder.UidValidity;
            return fetched
                .Where(s => s.UniqueId.IsValid)
                .Select(s => ToSummary(account.Id, folder.FullName, validity, s))
                .ToList();
        }, cancellationToken);

    private const MessageSummaryItems HodeDeler = MessageSummaryItems.UniqueId | MessageSummaryItems.Envelope | MessageSummaryItems.Flags
        | MessageSummaryItems.InternalDate | MessageSummaryItems.BodyStructure | MessageSummaryItems.References;

    /// <summary>
    /// Bare teksten i e-posten (tekstdelen og HTML-delen) – ikke bilder, vedlegg eller kalender. Til det lokale
    /// lageret. Merker IKKE e-posten som lest.
    /// </summary>
    public Task<(string? Text, string? Html)> FetchTextAsync(Account account, MessageSummary message, CancellationToken cancellationToken = default) =>
        RunAsync<(string? Text, string? Html)>(account, async (connection, client, ct) =>
        {
            var folder = await FolderAsync(connection, client, message.Folder, ct).ConfigureAwait(false);
            await OpenAsync(client, folder, write: false, ct).ConfigureAwait(false);
            CheckValidity(account, folder, message.UidValidity);
            var uid = new UniqueId(message.Uid);
            var fetched = await folder.FetchAsync(new[] { uid }, MessageSummaryItems.UniqueId | MessageSummaryItems.BodyStructure, ct).ConfigureAwait(false);
            var structure = fetched.FirstOrDefault() ?? throw NotFound(account);
            if (structure.Body == null) return (null, null);
            string? html = null, text = null;
            // Tekstdelen holder til søket; HTML-en hentes bare når den er liten nok til å lagres
            var textPart = structure.TextBody;
            var htmlPart = structure.HtmlBody;
            if (textPart != null)
                text = (await folder.GetBodyPartAsync(uid, textPart, ct).ConfigureAwait(false) as TextPart)?.Text;
            if (htmlPart != null && htmlPart.Octets <= EpostLager.MaksHtml)
                html = (await folder.GetBodyPartAsync(uid, htmlPart, ct).ConfigureAwait(false) as TextPart)?.Text;
            return (text, html);
        }, cancellationToken);

    /// <summary>
    /// Søker på serveren i en spesialmappe og gir de nyeste treffene (høyst <paramref name="limit"/>).
    /// <paramref name="since"/>: bare e-post fra og med denne datoen. Mangler mappen, er lista tom.
    /// </summary>
    public Task<IReadOnlyList<MessageSummary>> SearchAsync(Account account, MailFolderKind kind, Sokesporsmal query, DateTimeOffset? since = null, int limit = 60, CancellationToken cancellationToken = default) =>
        RunAsync<IReadOnlyList<MessageSummary>>(account, async (connection, client, ct) =>
        {
            IMailFolder folder;
            try
            {
                folder = await SpecialFolderAsync(account, connection, client, kind, create: false, ct).ConfigureAwait(false);
            }
            catch (MailException ex) when (ex.Kind == MailErrorKind.FolderMissing)
            {
                return Array.Empty<MessageSummary>();
            }
            return await SearchCoreAsync(account, client, folder, query, since, limit, ct).ConfigureAwait(false);
        }, cancellationToken);

    /// <summary>Søker på serveren i en navngitt mappe.</summary>
    public Task<IReadOnlyList<MessageSummary>> SearchAsync(Account account, string folderPath, Sokesporsmal query, DateTimeOffset? since = null, int limit = 60, CancellationToken cancellationToken = default) =>
        RunAsync<IReadOnlyList<MessageSummary>>(account, async (connection, client, ct) =>
        {
            var folder = await FolderAsync(connection, client, folderPath, ct).ConfigureAwait(false);
            return await SearchCoreAsync(account, client, folder, query, since, limit, ct).ConfigureAwait(false);
        }, cancellationToken);

    private static async Task<IReadOnlyList<MessageSummary>> SearchCoreAsync(Account account, ImapClient client, IMailFolder folder,
        Sokesporsmal query, DateTimeOffset? since, int limit, CancellationToken cancellationToken)
    {
        if (query.ErTomt || limit <= 0) return Array.Empty<MessageSummary>();
        await OpenAsync(client, folder, write: false, cancellationToken).ConfigureAwait(false);
        var imap = query.TilImap();
        if (since is DateTimeOffset fra) imap = imap.And(SearchQuery.DeliveredAfter(fra.UtcDateTime.Date));
        var treff = await folder.SearchAsync(imap, cancellationToken).ConfigureAwait(false);
        if (treff.Count == 0) return Array.Empty<MessageSummary>();
        IList<UniqueId> uids = treff.OrderByDescending(u => u.Id).Take(limit).ToList();
        IList<IMessageSummary> fetched;
        try
        {
            fetched = await folder.FetchAsync(uids, HodeDeler | MessageSummaryItems.PreviewText, cancellationToken).ConfigureAwait(false);
        }
        catch (ImapCommandException)
        {
            fetched = await folder.FetchAsync(uids, HodeDeler, cancellationToken).ConfigureAwait(false);
        }
        var validity = folder.UidValidity;
        return fetched
            .Where(s => s.UniqueId.IsValid)
            .Select(s => ToSummary(account.Id, folder.FullName, validity, s))
            .OrderByDescending(m => m.Date)
            .ToList();
    }

    /// <summary>De nyeste e-postene i en navngitt mappe, nyeste først.</summary>
    public Task<IReadOnlyList<MessageSummary>> FetchSummariesAsync(Account account, string folderPath, int limit = 60, CancellationToken cancellationToken = default) =>
        RunAsync<IReadOnlyList<MessageSummary>>(account, async (connection, client, ct) =>
        {
            var folder = await FolderAsync(connection, client, folderPath, ct).ConfigureAwait(false);
            return await FetchNewestAsync(account, client, folder, limit, ct).ConfigureAwait(false);
        }, cancellationToken);

    /// <summary>
    /// Samlet innboks: de nyeste e-postene i innboksen hos hver konto, flettet og sortert nyeste først.
    /// En konto som feiler stopper ikke de andre – den kommer i <see cref="UnifiedInbox.Failures"/>.
    /// </summary>
    public async Task<UnifiedInbox> FetchUnifiedInboxAsync(IEnumerable<Account> accounts, int limitPerAccount = 60, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(accounts);
        var tasks = accounts.Select(async account =>
        {
            try
            {
                var list = await FetchSummariesAsync(account, MailFolderKind.Inbox, limitPerAccount, cancellationToken).ConfigureAwait(false);
                return (List: list, Failure: (AccountFailure?)null);
            }
            catch (MailException ex)
            {
                return (List: (IReadOnlyList<MessageSummary>)Array.Empty<MessageSummary>(), Failure: new AccountFailure(account.Id, ex));
            }
        }).ToList();

        var results = await Task.WhenAll(tasks).ConfigureAwait(false);
        cancellationToken.ThrowIfCancellationRequested();
        return new UnifiedInbox(
            Merge(results.Select(r => r.List)),
            results.Where(r => r.Failure != null).Select(r => r.Failure!).ToList());
    }

    /// <summary>Fletter lister fra flere kontoer til én, nyeste først.</summary>
    public static IReadOnlyList<MessageSummary> Merge(IEnumerable<IReadOnlyList<MessageSummary>> lists) =>
        lists.SelectMany(l => l)
            .OrderByDescending(m => m.Date)
            .ThenByDescending(m => m.Uid)
            .ToList();

    private static async Task<IReadOnlyList<MessageSummary>> FetchNewestAsync(Account account, ImapClient client, IMailFolder folder, int limit, CancellationToken cancellationToken)
    {
        if (limit <= 0) return Array.Empty<MessageSummary>();
        await OpenAsync(client, folder, write: false, cancellationToken).ConfigureAwait(false);
        var count = folder.Count;
        if (count == 0) return Array.Empty<MessageSummary>();
        var min = Math.Max(0, count - limit);

        // Bare det som er nytt (gjennomgang 21.12.2026: de 60 nyeste med oppbygning og forhåndsvisning ble hentet
        // på nytt hvert 2. minutt). Er mappa uendret (samme UIDVALIDITY, UIDNEXT og antall), hentes bare flaggene –
        // eller ingenting, når serveren har CONDSTORE og ingenting er endret.
        var nokkel = account.Id.ToString("N") + "|" + folder.FullName + "|" + limit;
        var uidNext = folder.UidNext?.Id ?? 0;
        var modSeq = folder.HighestModSeq;
        if (Bilder.TryGetValue(nokkel, out var forrige)
            && forrige.Validity == folder.UidValidity && forrige.UidNext == uidNext && uidNext != 0 && forrige.Count == count)
        {
            if (modSeq != 0 && modSeq == forrige.ModSeq) return forrige.Liste;
            var flaggene = await folder.FetchAsync(min, -1, MessageSummaryItems.UniqueId | MessageSummaryItems.Flags, cancellationToken).ConfigureAwait(false);
            var perUid = flaggene.Where(f => f.UniqueId.IsValid).ToDictionary(f => f.UniqueId.Id, f => f.Flags ?? MessageFlags.None);
            if (forrige.Liste.All(m => perUid.ContainsKey(m.Uid)))
            {
                var oppdatert = forrige.Liste
                    .Select(m => m with
                    {
                        IsRead = (perUid[m.Uid] & MessageFlags.Seen) != 0,
                        IsFlagged = (perUid[m.Uid] & MessageFlags.Flagged) != 0,
                    })
                    .ToList();
                Bilder[nokkel] = forrige with { ModSeq = modSeq, Liste = oppdatert };
                return oppdatert;
            }
        }

        const MessageSummaryItems basis = MessageSummaryItems.UniqueId | MessageSummaryItems.Envelope | MessageSummaryItems.Flags
            | MessageSummaryItems.InternalDate | MessageSummaryItems.BodyStructure | MessageSummaryItems.References;

        IList<IMessageSummary> fetched;
        try
        {
            // Forhåndsvisningen hentes med BODY.PEEK, så ingenting blir merket som lest
            fetched = await folder.FetchAsync(min, -1, basis | MessageSummaryItems.PreviewText, cancellationToken).ConfigureAwait(false);
        }
        catch (ImapCommandException)
        {
            // Noen servere svarer med feil på enkelte deler – da nøyer vi oss med lista uten forhåndsvisning
            fetched = await folder.FetchAsync(min, -1, basis, cancellationToken).ConfigureAwait(false);
        }

        var validity = folder.UidValidity;
        var liste = fetched
            .Where(s => s.UniqueId.IsValid)
            .Select(s => ToSummary(account.Id, folder.FullName, validity, s))
            .OrderByDescending(m => m.Date)
            .ThenByDescending(m => m.Uid)
            .ToList();
        Bilder[nokkel] = new Mappebilde(validity, uidNext, count, modSeq, liste);
        return liste;
    }

    // Siste henting per konto og mappe, så uendrede mapper ikke hentes på nytt
    private sealed record Mappebilde(uint Validity, uint UidNext, int Count, ulong ModSeq, IReadOnlyList<MessageSummary> Liste);
    private static readonly ConcurrentDictionary<string, Mappebilde> Bilder = new();

    private static MessageSummary ToSummary(Guid accountId, string folder, uint validity, IMessageSummary s)
    {
        var envelope = s.Envelope;
        var from = envelope?.From.Mailboxes.FirstOrDefault();
        var references = s.References?.Select(ThreadKey.Normalize).Where(r => r.Length > 0).ToList() ?? new List<string>();
        var rawSubject = envelope?.Subject ?? "";
        var flags = s.Flags ?? MessageFlags.None;

        bool attachments;
        try { attachments = s.Body != null && s.Attachments.Any(); }
        catch (Exception) { attachments = false; }

        return new MessageSummary
        {
            AccountId = accountId,
            Folder = folder,
            Uid = s.UniqueId.Id,
            UidValidity = validity,
            MessageId = NullIfEmpty(ThreadKey.Normalize(envelope?.MessageId)),
            InReplyTo = NullIfEmpty(ThreadKey.Normalize(envelope?.InReplyTo)),
            References = references,
            ThreadKey = ThreadKey.From(envelope?.MessageId, envelope?.InReplyTo, references, rawSubject),
            FromName = (from?.Name ?? "").Trim(),
            FromAddress = from?.Address ?? "",
            To = Addresses(envelope?.To),
            Cc = Addresses(envelope?.Cc),
            ReplyTo = Addresses(envelope?.ReplyTo),
            Subject = Emne.Ryddet(rawSubject),
            RawSubject = rawSubject,
            // Serveren gir starten av tekstdelen (ellers HTML-delen) – renskes for markdown, lenker og fylltegn
            Preview = Forhandsvisning.Rens(s.PreviewText),
            Date = envelope?.Date ?? s.InternalDate ?? DateTimeOffset.MinValue,
            IsRead = (flags & MessageFlags.Seen) != 0,
            IsFlagged = (flags & MessageFlags.Flagged) != 0,
            IsDraft = (flags & MessageFlags.Draft) != 0,
            HasAttachments = attachments,
        };
    }

    private static string? NullIfEmpty(string s) => s.Length == 0 ? null : s;

    private static IReadOnlyList<EmailAddress> Addresses(InternetAddressList? list) =>
        list == null
            ? Array.Empty<EmailAddress>()
            : list.Mailboxes.Select(m => new EmailAddress((m.Name ?? "").Trim(), m.Address ?? "")).ToList();

    /// <summary>
    /// Henter innholdet i e-posten: tekst, HTML, bilder i teksten og lista over vedlegg (vedleggene selv
    /// hentes med <see cref="DownloadAttachmentAsync"/>). Merker IKKE e-posten som lest.
    /// </summary>
    public Task<MessageBody> FetchBodyAsync(Account account, MessageSummary message, CancellationToken cancellationToken = default) =>
        RunAsync<MessageBody>(account, async (connection, client, ct) =>
        {
            var folder = await FolderAsync(connection, client, message.Folder, ct).ConfigureAwait(false);
            await OpenAsync(client, folder, write: false, ct).ConfigureAwait(false);
            CheckValidity(account, folder, message.UidValidity);
            var uid = new UniqueId(message.Uid);

            IMessageSummary? structure = null;
            try
            {
                var fetched = await folder.FetchAsync(new[] { uid }, MessageSummaryItems.UniqueId | MessageSummaryItems.BodyStructure, ct).ConfigureAwait(false);
                structure = fetched.FirstOrDefault();
                if (structure == null) throw NotFound(account);
            }
            catch (ImapCommandException)
            {
                // Serveren klarte ikke å beskrive oppbygningen – hent hele e-posten i stedet
            }

            if (structure?.Body == null)
                return FromWholeMessage(await folder.GetMessageAsync(uid, ct).ConfigureAwait(false));

            try
            {
                return await FromStructureAsync(folder, uid, structure, ct).ConfigureAwait(false);
            }
            catch (ImapCommandException)
            {
                // Gmail svarer av og til «Some messages could not be FETCHed» på enkeltdeler – hele e-posten går bra
                return FromWholeMessage(await folder.GetMessageAsync(uid, ct).ConfigureAwait(false));
            }
        }, cancellationToken);

    /// <summary>
    /// Avmeldingslenkene i hodet på e-posten (List-Unsubscribe), til «Meld av». Henter bare hodet, ikke innholdet.
    /// </summary>
    public Task<AvmeldLenker> FetchUnsubscribeAsync(Account account, MessageSummary message, CancellationToken cancellationToken = default) =>
        RunAsync<AvmeldLenker>(account, async (connection, client, ct) =>
        {
            var folder = await FolderAsync(connection, client, message.Folder, ct).ConfigureAwait(false);
            await OpenAsync(client, folder, write: false, ct).ConfigureAwait(false);
            CheckValidity(account, folder, message.UidValidity);
            var hode = await folder.GetHeadersAsync(new UniqueId(message.Uid), ct).ConfigureAwait(false);
            return Avmelding.Les(hode["List-Unsubscribe"], hode["List-Unsubscribe-Post"]);
        }, cancellationToken);

    private static MailException NotFound(Account account) =>
        new(MailErrorKind.MessageMissing,
            "E-posten finnes ikke lenger i denne mappen. Den kan være flyttet eller slettet fra en annen enhet. Oppdater lista.", account.Id);

    private static async Task<MessageBody> FromStructureAsync(IMailFolder folder, UniqueId uid, IMessageSummary structure, CancellationToken cancellationToken)
    {
        string? html = null, text = null;
        var htmlPart = structure.HtmlBody;
        var textPart = structure.TextBody;
        if (htmlPart != null)
            html = (await folder.GetBodyPartAsync(uid, htmlPart, cancellationToken).ConfigureAwait(false) as TextPart)?.Text;
        if (textPart != null)
            text = (await folder.GetBodyPartAsync(uid, textPart, cancellationToken).ConfigureAwait(false) as TextPart)?.Text;

        var inline = new Dictionary<string, InlineImage>(StringComparer.Ordinal);
        var attachments = new List<AttachmentInfo>();
        string? calendar = null;
        foreach (var part in structure.BodyParts)
        {
            if (ReferenceEquals(part, htmlPart) || ReferenceEquals(part, textPart)) continue;

            // Møteinvitasjon eller møtesvar: kalenderdelen leses, så leseren kan si hva det gjelder
            // (Outlook sender svar med tom tekst og bare en text/calendar-del – leseren ble helt tom)
            if (calendar == null && IsCalendar(part.ContentType, part.FileName) && part.Octets <= MaxCalendarBytes)
            {
                try
                {
                    calendar = EntityText(await folder.GetBodyPartAsync(uid, part, cancellationToken).ConfigureAwait(false));
                }
                catch (ImapCommandException)
                {
                    // Uten kalenderdelen vises e-posten som før
                }
            }

            var cid = TrimContentId(part.ContentId);
            var isImage = part.ContentType.IsMimeType("image", "*");
            var usedInText = cid.Length > 0 && html != null && html.Contains("cid:" + cid, StringComparison.OrdinalIgnoreCase);

            // Bilder som står inni teksten (logo, banner) følger med HTML-en, ikke som vedlegg
            if (isImage && usedInText)
            {
                if (part.Octets <= MaxInlineImageBytes && !inline.ContainsKey(cid)
                    && await folder.GetBodyPartAsync(uid, part, cancellationToken).ConfigureAwait(false) is MimePart image)
                {
                    inline[cid] = new InlineImage(cid, part.ContentType.MimeType, await DecodeAsync(image, cancellationToken).ConfigureAwait(false));
                }
                continue;
            }

            var name = part.FileName ?? part.ContentType.Name;
            if (!part.IsAttachment && string.IsNullOrWhiteSpace(name)) continue;
            attachments.Add(new AttachmentInfo(
                string.IsNullOrWhiteSpace(name) ? "vedlegg" : name.Trim(),
                DecodedSize(part.Octets, part.ContentTransferEncoding),
                part.ContentType.MimeType,
                part.PartSpecifier));
        }

        return new MessageBody { Html = html, Text = text, Attachments = attachments, InlineImages = inline, Calendar = calendar };
    }

    /// <summary>Er delen en kalender (text/calendar, application/ics eller en .ics-fil)?</summary>
    internal static bool IsCalendar(ContentType? type, string? fileName) =>
        (type != null && (type.IsMimeType("text", "calendar") || type.IsMimeType("application", "ics")))
        || (fileName ?? type?.Name ?? "").Trim().EndsWith(".ics", StringComparison.OrdinalIgnoreCase);

    /// <summary>Teksten i en del (kalender o.l.), eller null.</summary>
    private static string? EntityText(MimeEntity? entity)
    {
        if (entity is TextPart text) return text.Text;
        if (entity is MimePart part) return System.Text.Encoding.UTF8.GetString(Decode(part));
        return null;
    }

    /// <summary>Innholdet lest fra hele e-posten (reserveløsning). Vedleggene får del-ID «#0», «#1» …</summary>
    internal static MessageBody FromWholeMessage(MimeMessage message)
    {
        var html = message.HtmlBody;
        var inline = new Dictionary<string, InlineImage>(StringComparer.Ordinal);
        var attachments = new List<AttachmentInfo>();
        var index = 0;
        foreach (var entity in message.Attachments)
        {
            var id = "#" + index++;
            if (entity is MimePart part)
            {
                attachments.Add(new AttachmentInfo(
                    string.IsNullOrWhiteSpace(part.FileName) ? "vedlegg" : part.FileName.Trim(),
                    Decode(part).LongLength, part.ContentType.MimeType, id));
            }
            else if (entity is MessagePart)
            {
                attachments.Add(new AttachmentInfo("Videresendt e-post.eml", 0, "message/rfc822", id));
            }
        }
        if (html != null)
        {
            foreach (var part in message.BodyParts.OfType<MimePart>())
            {
                var cid = TrimContentId(part.ContentId);
                if (cid.Length == 0 || inline.ContainsKey(cid) || !part.ContentType.IsMimeType("image", "*")) continue;
                if (!html.Contains("cid:" + cid, StringComparison.OrdinalIgnoreCase)) continue;
                inline[cid] = new InlineImage(cid, part.ContentType.MimeType, Decode(part));
            }
        }
        var calendarPart = message.BodyParts.OfType<MimePart>().FirstOrDefault(p => IsCalendar(p.ContentType, p.FileName));
        string? calendar = null;
        try { calendar = calendarPart == null ? null : EntityText(calendarPart); }
        catch (Exception) { calendar = null; }
        return new MessageBody { Html = html, Text = message.TextBody, Attachments = attachments, InlineImages = inline, Calendar = calendar };
    }

    private static string TrimContentId(string? id) => (id ?? "").Trim().Trim('<', '>').Trim();

    /// <summary>Omtrentlig størrelse på innholdet (base64 tar en tredjedel mer plass under sending).</summary>
    private static long DecodedSize(uint octets, string? encoding) =>
        string.Equals(encoding, "base64", StringComparison.OrdinalIgnoreCase) ? (long)octets * 3 / 4 : octets;

    private static byte[] Decode(MimePart part)
    {
        if (part.Content == null) return Array.Empty<byte>();
        using var stream = new MemoryStream();
        part.Content.DecodeTo(stream);
        return stream.ToArray();
    }

    private static async Task<byte[]> DecodeAsync(MimePart part, CancellationToken cancellationToken)
    {
        if (part.Content == null) return Array.Empty<byte>();
        using var stream = new MemoryStream();
        await part.Content.DecodeToAsync(stream, cancellationToken).ConfigureAwait(false);
        return stream.ToArray();
    }

    private static async Task<byte[]> EntityBytesAsync(MimeEntity entity, CancellationToken cancellationToken)
    {
        if (entity is MimePart part) return await DecodeAsync(part, cancellationToken).ConfigureAwait(false);
        using var stream = new MemoryStream();
        if (entity is MessagePart { Message: not null } attached)
            await attached.Message.WriteToAsync(stream, cancellationToken).ConfigureAwait(false);
        else
            await entity.WriteToAsync(stream, cancellationToken).ConfigureAwait(false);
        return stream.ToArray();
    }

    /// <summary>
    /// Hele kladden slik den ligger på serveren – også blindkopi, svarhodene, HTML-en, bildene og vedleggene.
    /// Merker den ikke som lest.
    /// </summary>
    public Task<Kladdinnhold> FetchDraftAsync(Account account, MessageSummary message, CancellationToken cancellationToken = default) =>
        RunAsync<Kladdinnhold>(account, async (connection, client, ct) =>
        {
            var folder = await FolderAsync(connection, client, message.Folder, ct).ConfigureAwait(false);
            await OpenAsync(client, folder, write: false, ct).ConfigureAwait(false);
            CheckValidity(account, folder, message.UidValidity);
            try
            {
                return Kladdinnhold.Les(await folder.GetMessageAsync(new UniqueId(message.Uid), ct).ConfigureAwait(false));
            }
            catch (MessageNotFoundException)
            {
                throw NotFound(account);
            }
        }, cancellationToken);

    /// <summary>
    /// Legger kladden i Kladd-mappa på serveren (som Brev på iPhone/Mac), så den finnes på de andre enhetene.
    /// Forrige utgave (<paramref name="replace"/>) slettes for godt fra Kladd. Gir den nye kladden.
    /// </summary>
    public Task<MessageSummary?> SaveDraftAsync(Account account, OutgoingMessage message, MessageSummary? replace, CancellationToken cancellationToken = default) =>
        RunAsync<MessageSummary?>(account, async (connection, client, ct) =>
        {
            var mime = MessageComposer.Build(message, kladd: true);
            // En UID gjelder bare hos kontoen den kom fra: er Fra byttet, skal ingenting slettes her
            if (replace != null && replace.AccountId != account.Id) replace = null;
            var drafts = await SpecialFolderAsync(account, connection, client, MailFolderKind.Drafts, create: true, ct).ConfigureAwait(false);
            UniqueId? uid = await drafts.AppendAsync(mime, MessageFlags.Draft | MessageFlags.Seen, ct).ConfigureAwait(false);
            if (replace != null && string.Equals(replace.Folder, drafts.FullName, StringComparison.Ordinal))
            {
                try
                {
                    await OpenAsync(client, drafts, write: true, ct).ConfigureAwait(false);
                }
                catch (ImapCommandException)
                {
                    replace = null; // Den gamle kladden blir liggende – den nye er lagret
                }
            }
            // Samme mappe som da kladden ble lagret? Ellers kan UID-en peke på en annen e-post
            // (gjennomgang 21.12.2026) – da blir den gamle kladden heller liggende
            if (replace != null && replace.UidValidity != 0 && drafts.UidValidity != 0 && drafts.UidValidity != replace.UidValidity)
                replace = null;
            if (replace != null && string.Equals(replace.Folder, drafts.FullName, StringComparison.Ordinal))
            {
                try
                {
                    var gammel = new UniqueId(replace.Uid);
                    await drafts.AddFlagsAsync(gammel, MessageFlags.Deleted, true, ct).ConfigureAwait(false);
                    try
                    {
                        await drafts.ExpungeAsync(new[] { gammel }, ct).ConfigureAwait(false);
                    }
                    catch (NotSupportedException)
                    {
                        await drafts.ExpungeAsync(ct).ConfigureAwait(false); // Serveren kan ikke UIDPLUS
                    }
                }
                catch (ImapCommandException)
                {
                    // Den gamle kladden ble liggende – den nye er lagret, så ingenting går tapt
                }
            }
            if (uid == null) return null;
            return new MessageSummary
            {
                AccountId = account.Id,
                Folder = drafts.FullName,
                Uid = uid.Value.Id,
                UidValidity = drafts.UidValidity,
                MessageId = mime.MessageId,
                FromName = message.From.Name,
                FromAddress = message.From.Address,
                To = message.To,
                Cc = message.Cc,
                Subject = message.Subject,
                RawSubject = message.Subject,
                Date = DateTimeOffset.Now,
                IsRead = true,
                HasAttachments = message.Attachments.Count > 0,
            };
        }, cancellationToken);

    /// <summary>Hele e-posten slik serveren har den (kilden, «Vis original»). Merker den ikke som lest.</summary>
    public Task<string> FetchRawAsync(Account account, MessageSummary message, CancellationToken cancellationToken = default) =>
        RunAsync<string>(account, async (connection, client, ct) =>
        {
            var folder = await FolderAsync(connection, client, message.Folder, ct).ConfigureAwait(false);
            await OpenAsync(client, folder, write: false, ct).ConfigureAwait(false);
            CheckValidity(account, folder, message.UidValidity);
            var whole = await folder.GetMessageAsync(new UniqueId(message.Uid), ct).ConfigureAwait(false);
            using var minne = new MemoryStream();
            await whole.WriteToAsync(minne, ct).ConfigureAwait(false);
            return System.Text.Encoding.UTF8.GetString(minne.ToArray());
        }, cancellationToken);

    /// <summary>Henter innholdet i ett vedlegg. <paramref name="partId"/> er <see cref="AttachmentInfo.PartId"/>.</summary>
    public Task<byte[]> DownloadAttachmentAsync(Account account, MessageSummary message, string partId, CancellationToken cancellationToken = default) =>
        RunAsync<byte[]>(account, async (connection, client, ct) =>
        {
            var folder = await FolderAsync(connection, client, message.Folder, ct).ConfigureAwait(false);
            await OpenAsync(client, folder, write: false, ct).ConfigureAwait(false);
            CheckValidity(account, folder, message.UidValidity);
            var uid = new UniqueId(message.Uid);

            if (partId.StartsWith('#') && int.TryParse(partId.AsSpan(1), out var index))
            {
                var whole = await folder.GetMessageAsync(uid, ct).ConfigureAwait(false);
                var entity = whole.Attachments.Skip(index).FirstOrDefault() ?? throw AttachmentMissing(account);
                return await EntityBytesAsync(entity, ct).ConfigureAwait(false);
            }

            var fetched = await folder.FetchAsync(new[] { uid }, MessageSummaryItems.UniqueId | MessageSummaryItems.BodyStructure, ct).ConfigureAwait(false);
            var structure = fetched.FirstOrDefault() ?? throw NotFound(account);
            var part = structure.Body == null ? null : structure.BodyParts.FirstOrDefault(p => p.PartSpecifier == partId);
            if (part == null) throw AttachmentMissing(account);
            var fetchedEntity = await folder.GetBodyPartAsync(uid, part, ct).ConfigureAwait(false);
            return await EntityBytesAsync(fetchedEntity, ct).ConfigureAwait(false);
        }, cancellationToken);

    private static MailException AttachmentMissing(Account account) =>
        new(MailErrorKind.MessageMissing, "Fant ikke vedlegget i e-posten. Åpne e-posten på nytt og prøv igjen.", account.Id);

    // =====================================================================
    // Merke
    // =====================================================================

    /// <summary>Merker e-posten som lest eller ulest.</summary>
    public Task SetReadAsync(Account account, MessageSummary message, bool read, CancellationToken cancellationToken = default) =>
        SetFlagAsync(account, message, MessageFlags.Seen, read, cancellationToken);

    /// <summary>Setter eller fjerner flagget.</summary>
    public Task SetFlaggedAsync(Account account, MessageSummary message, bool flagged, CancellationToken cancellationToken = default) =>
        SetFlagAsync(account, message, MessageFlags.Flagged, flagged, cancellationToken);

    /// <summary>Merker e-posten som besvart (\Answered), så andre e-postprogrammer viser svar-pila.</summary>
    public Task SetAnsweredAsync(Account account, MessageSummary message, CancellationToken cancellationToken = default) =>
        SetFlagAsync(account, message, MessageFlags.Answered, true, cancellationToken);

    private Task SetFlagAsync(Account account, MessageSummary message, MessageFlags flag, bool on, CancellationToken cancellationToken) =>
        Teller(RunAsync<bool>(account, async (connection, client, ct) =>
        {
            var folder = await FolderAsync(connection, client, message.Folder, ct).ConfigureAwait(false);
            await OpenAsync(client, folder, write: true, ct).ConfigureAwait(false);
            CheckValidity(account, folder, message.UidValidity);
            var uid = new UniqueId(message.Uid);
            if (on) await folder.AddFlagsAsync(uid, flag, true, ct).ConfigureAwait(false);
            else await folder.RemoveFlagsAsync(uid, flag, true, ct).ConfigureAwait(false);
            return true;
        }, cancellationToken));

    // ---- Endringer som er på vei til serveren (Brev venter på dem før den avslutter) ----

    private int _endringer;

    /// <summary>Hvor mange flyttinger og merkinger som står i kø eller er i gang.</summary>
    public int EndringerPaaVei => Volatile.Read(ref _endringer);

    private async Task<T> Teller<T>(Task<T> endring)
    {
        Interlocked.Increment(ref _endringer);
        try { return await endring.ConfigureAwait(false); }
        finally { Interlocked.Decrement(ref _endringer); }
    }

    // =====================================================================
    // Flytte
    // =====================================================================

    /// <summary>
    /// Arkiverer e-posten. Gmail: flyttes til «All Mail» (tas ut av innboksen). Andre: flyttes til
    /// arkivmappen, som lages når den mangler.
    /// </summary>
    public Task<MoveResult> ArchiveAsync(Account account, MessageSummary message, CancellationToken cancellationToken = default) =>
        Teller(RunAsync<MoveResult>(account, async (connection, client, ct) =>
        {
            var destination = await SpecialFolderAsync(account, connection, client, MailFolderKind.Archive, create: true, ct).ConfigureAwait(false);
            var gmailArchive = account.Kind == AccountKind.Gmail
                && ((destination.Attributes & FolderAttributes.All) != 0 || SpecialFolders.IsGmailAllMail(destination.FullName));
            return await MoveCoreAsync(account, connection, client, message, destination, MoveKind.Archive, gmailArchive, ct).ConfigureAwait(false);
        }, cancellationToken));

    /// <summary>Sletter e-posten ved å flytte den til papirkurven.</summary>
    public Task<MoveResult> DeleteAsync(Account account, MessageSummary message, CancellationToken cancellationToken = default) =>
        Teller(RunAsync<MoveResult>(account, async (connection, client, ct) =>
        {
            var destination = await SpecialFolderAsync(account, connection, client, MailFolderKind.Trash, create: false, ct).ConfigureAwait(false);
            return await MoveCoreAsync(account, connection, client, message, destination, MoveKind.Delete, false, ct).ConfigureAwait(false);
        }, cancellationToken));

    /// <summary>Flytter e-posten til en navngitt mappe.</summary>
    public Task<MoveResult> MoveAsync(Account account, MessageSummary message, string destinationFolder, CancellationToken cancellationToken = default) =>
        Teller(RunAsync<MoveResult>(account, async (connection, client, ct) =>
        {
            var destination = await FolderAsync(connection, client, destinationFolder, ct).ConfigureAwait(false);
            return await MoveCoreAsync(account, connection, client, message, destination, MoveKind.Move, false, ct).ConfigureAwait(false);
        }, cancellationToken));

    // ---- Det som er flyttet eller slettet herfra (så lister som er husket fra før, ikke viser det igjen) ----

    private readonly System.Collections.Concurrent.ConcurrentDictionary<string, byte> _borte = new();

    private static string KopiNokkel(Guid konto, string messageId) => $"kopi-{konto:D}-{messageId}";

    /// <summary>E-posten er flyttet eller slettet herfra siden appen startet, og ligger ikke lenger der den lå.</summary>
    /// <param name="ogsaKopier">
    /// Regn også med kopier i andre mapper av en e-post som er SLETTET (Gmails «All Mail» har den samme e-posten som innboksen).
    /// </param>
    public bool ErBorte(MessageSummary message, bool ogsaKopier = false) =>
        _borte.ContainsKey(message.Id)
        || (ogsaKopier && !string.IsNullOrEmpty(message.MessageId) && _borte.ContainsKey(KopiNokkel(message.AccountId, message.MessageId)));

    private async Task<MoveResult> MoveCoreAsync(Account account, Connection connection, ImapClient client, MessageSummary message,
        IMailFolder destination, MoveKind kind, bool gmailArchive, CancellationToken cancellationToken)
    {
        var source = await FolderAsync(connection, client, message.Folder, cancellationToken).ConfigureAwait(false);
        if (string.Equals(source.FullName, destination.FullName, StringComparison.Ordinal))
            throw new MailException(MailErrorKind.Server, $"E-posten ligger allerede i «{destination.Name}».", account.Id);

        await OpenAsync(client, source, write: true, cancellationToken).ConfigureAwait(false);
        CheckValidity(account, source, message.UidValidity);
        var newUid = await source.MoveToAsync(new UniqueId(message.Uid), destination, cancellationToken).ConfigureAwait(false);

        _borte[message.Id] = 0;
        if (kind == MoveKind.Delete && !string.IsNullOrEmpty(message.MessageId)) _borte[KopiNokkel(account.Id, message.MessageId)] = 0;

        return new MoveResult
        {
            AccountId = account.Id,
            Kind = kind,
            SourceFolder = source.FullName,
            DestinationFolder = destination.FullName,
            SourceUid = message.Uid,
            DestinationUid = newUid is { IsValid: true } valid ? (uint?)valid.Id : null,
            MessageId = message.MessageId,
            GmailArchive = gmailArchive,
        };
    }

    /// <summary>
    /// Angrer en flytting: e-posten legges tilbake der den lå. Gir UID-en den fikk der, når serveren oppgir den
    /// (ellers null – oppdater lista).
    /// </summary>
    public Task<uint?> UndoMoveAsync(Account account, MoveResult move, CancellationToken cancellationToken = default) =>
        Teller(RunAsync<uint?>(account, async (connection, client, ct) =>
        {
            ArgumentNullException.ThrowIfNull(move);
            var current = await FolderAsync(connection, client, move.DestinationFolder, ct).ConfigureAwait(false);
            var original = await FolderAsync(connection, client, move.SourceFolder, ct).ConfigureAwait(false);
            await OpenAsync(client, current, write: true, ct).ConfigureAwait(false);

            UniqueId? uid = move.DestinationUid is uint known ? (UniqueId?)new UniqueId(known) : null;
            if (uid == null && !string.IsNullOrEmpty(move.MessageId))
            {
                // Serveren oppga ikke ny UID – finn e-posten på Message-ID (den nyeste hvis det er flere)
                var hits = await current.SearchAsync(SearchQuery.HeaderContains("Message-ID", move.MessageId), ct).ConfigureAwait(false);
                if (hits.Count > 0) uid = hits.Max();
            }
            if (uid == null)
                throw new MailException(MailErrorKind.MessageMissing,
                    $"Fant ikke e-posten igjen i «{current.Name}», så flyttingen kunne ikke angres. Flytt den tilbake for hånd.", account.Id);

            // Gmail-arkiv: e-posten skal bli liggende i «All Mail»; kopien til innboksen gir bare etiketten tilbake
            var back = move.GmailArchive
                ? await current.CopyToAsync(uid.Value, original, ct).ConfigureAwait(false)
                : await current.MoveToAsync(uid.Value, original, ct).ConfigureAwait(false);
            if (!string.IsNullOrEmpty(move.MessageId)) _borte.TryRemove(KopiNokkel(account.Id, move.MessageId), out _);
            return back is { IsValid: true } valid ? (uint?)valid.Id : null;
        }, cancellationToken));

    // =====================================================================
    // Sende
    // =====================================================================

    /// <summary>
    /// Sender e-posten gjennom kontoens SMTP-server og legger en kopi i Sendt (Gmail gjør det selv).
    /// Kaster <see cref="MailException"/> når e-posten IKKE ble sendt.
    /// </summary>
    public async Task<SendOutcome> SendAsync(Account account, OutgoingMessage message, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(account);
        var mime = MessageComposer.Build(message);
        var request = new TrackedSendRequest(mime);

        try
        {
            using var smtp = await ConnectSmtpAsync(account, cancellationToken).ConfigureAwait(false);
            await smtp.SendAsync(request, cancellationToken).ConfigureAwait(false);
            await DisconnectQuietlyAsync(smtp).ConfigureAwait(false);
        }
        catch (Exception ex) when (ex is not MailException && MailErrors.SendMayHaveReachedServer(ex, request.DataStarted))
        {
            // Serveren hadde fått (noe av) innholdet da forbindelsen brøt: e-posten KAN være sendt.
            // Appen skal sjekke Sendt (IsInSentAsync) før et nytt forsøk, ikke sende blindt.
            throw new MailException(MailErrorKind.MaybeSent,
                $"Forbindelsen til {account.SmtpHost} brøt mens e-posten ble levert ({MailErrors.Navn(account)}), så Brev vet ikke om den kom fram. "
                + (account.ServerSavesSent
                    ? "Den ligger i Utboks, og Brev sjekker Sendt før den prøves igjen, så den ikke sendes to ganger."
                    : "Den ligger i Utboks og sendes ikke på nytt av seg selv, så den ikke kommer fram to ganger."),
                account.Id, ex);
        }
        catch (Exception ex) when (ex is not MailException && !(ex is OperationCanceledException && cancellationToken.IsCancellationRequested))
        {
            throw MailErrors.Translate(ex is OperationCanceledException ? new TimeoutException("Tidsavbrudd mot serveren.", ex) : ex, account, sending: true);
        }

        string? warning = null;
        if (!account.ServerSavesSent)
        {
            try
            {
                // E-posten er alt sendt – kopien skal lagres selv om brukeren avbryter akkurat nå
                await RunAsync(account, async (connection, client, ct) =>
                {
                    var sent = await SpecialFolderAsync(account, connection, client, MailFolderKind.Sent, create: true, ct).ConfigureAwait(false);
                    await sent.AppendAsync(mime, MessageFlags.Seen, ct).ConfigureAwait(false);
                }, CancellationToken.None).ConfigureAwait(false);
            }
            catch (MailException ex)
            {
                warning = "E-posten er sendt, men kopien kunne ikke legges i Sendt: " + ex.Message;
            }
        }
        return new SendOutcome(mime.MessageId ?? "", warning);
    }

    /// <summary>
    /// Ligger e-posten med denne Message-ID-en i Sendt hos kontoen? Brukes før et nytt forsøk etter en sending
    /// som brøt midt i leveringen (<see cref="MailErrorKind.MaybeSent"/>). Leter bare i det som kom fra og med
    /// dagen før <paramref name="since"/>. Kaster <see cref="MailException"/> når Sendt ikke kunne sjekkes
    /// (da skal e-posten IKKE sendes blindt). Mangler kontoen Sendt-mappe, er svaret false.
    /// </summary>
    public Task<bool> IsInSentAsync(Account account, string messageId, DateTimeOffset since, CancellationToken cancellationToken = default) =>
        RunAsync<bool>(account, async (connection, client, ct) =>
        {
            var id = (messageId ?? "").Trim().Trim('<', '>').Trim();
            if (id.Length == 0) return false;

            IMailFolder sent;
            try
            {
                sent = await SpecialFolderAsync(account, connection, client, MailFolderKind.Sent, create: false, ct).ConfigureAwait(false);
            }
            catch (MailException ex) when (ex.Kind == MailErrorKind.FolderMissing)
            {
                return false;
            }
            await OpenAsync(client, sent, write: false, ct).ConfigureAwait(false);

            var fraDato = since.UtcDateTime.Date.AddDays(-1);
            var hits = await sent.SearchAsync(SearchQuery.DeliveredAfter(fraDato).And(SearchQuery.HeaderContains("Message-ID", id)), ct).ConfigureAwait(false);
            if (hits.Count > 0) return true;

            if (account.Kind == AccountKind.Gmail)
            {
                // Gmails eget søk på Message-ID, i tilfelle HEADER-søket ikke treffer
                try
                {
                    hits = await sent.SearchAsync(SearchQuery.GMailRawSearch("rfc822msgid:" + id), ct).ConfigureAwait(false);
                    if (hits.Count > 0) return true;
                }
                catch (Exception ex) when (ex is ImapCommandException or NotSupportedException)
                {
                    // Svaret fra HEADER-søket gjelder
                }
            }
            return false;
        }, cancellationToken);

    private async Task<SmtpClient> ConnectSmtpAsync(Account account, CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(account.SmtpHost))
            throw new MailException(MailErrorKind.Network,
                $"Kontoen {MailErrors.Navn(account)} mangler navnet på SMTP-serveren. Fyll det inn under kontoen i Innstillinger.", account.Id);

        // Lengre frist enn for IMAP: serveren kan bruke lang tid på å sjekke store vedlegg før den svarer «250 OK».
        // Med 30 sekunder ble slike e-poster regnet som «uten nett», lagt i Utboks og sendt én gang til.
        var smtp = new SmtpClient { Timeout = (int)Math.Max(CommandTimeout.TotalMilliseconds, SmtpTimeout.TotalMilliseconds) };
        try
        {
            var options = account.SmtpPort switch
            {
                465 => SecureSocketOptions.SslOnConnect,
                587 or 25 => SecureSocketOptions.StartTls,
                _ => SecureSocketOptions.Auto,
            };
            await smtp.ConnectAsync(account.SmtpHost.Trim(), account.SmtpPort, options, cancellationToken).ConfigureAwait(false);
            await AuthenticateAsync(smtp, account, cancellationToken).ConfigureAwait(false);
            return smtp;
        }
        catch (Exception ex)
        {
            smtp.Dispose();
            if (ex is MailException || (ex is OperationCanceledException && cancellationToken.IsCancellationRequested)) throw;
            throw MailErrors.Translate(ex is OperationCanceledException ? new TimeoutException("Tidsavbrudd mot serveren.", ex) : ex, account, sending: true);
        }
    }

    private static async Task DisconnectQuietlyAsync(SmtpClient smtp)
    {
        try
        {
            using var kort = new CancellationTokenSource(TimeSpan.FromSeconds(3));
            await smtp.DisconnectAsync(true, kort.Token).ConfigureAwait(false);
        }
        catch (Exception)
        {
            // E-posten er alt levert; en treg avskjed betyr ingenting
        }
    }
}

/// <summary>
/// SMTP-sendingen med et merke for når serveren har sagt ja til å ta imot innholdet (svar på DATA, eller
/// rett før BDAT). Feiler sendingen etter det, kan e-posten være sendt (se <see cref="MailErrorKind.MaybeSent"/>).
/// </summary>
internal sealed class TrackedSendRequest : SendRequest
{
    private volatile bool _dataStarted;

    public TrackedSendRequest(MimeMessage message) : base(message)
    {
    }

    /// <summary>Serveren har begynt å ta imot innholdet.</summary>
    public bool DataStarted => _dataStarted;

    public override void OnStarted(IMailTransport transport)
    {
        _dataStarted = true;
        base.OnStarted(transport);
    }
}
