using System;
using System.Threading.Tasks;
using Felles.Core;
using Microsoft.UI;
using Windows.UI;

namespace Felles.App
{
    /// <summary>Alt som er forskjellig fra app til app. Lages én gang i Program.cs og gis til <see cref="Oppstart.Kjor"/>.</summary>
    public sealed class AppOppsett
    {
        private static AppOppsett? _felles;

        /// <summary>Oppsettet til appen som kjører.</summary>
        public static AppOppsett Felles
        {
            get => _felles ?? throw new InvalidOperationException("Start appen med Oppstart.Kjor(oppsett, args, () => new App()).");
            internal set => _felles = value;
        }

        /// <summary>
        /// Fast navn uten mellomrom og æøå, for eksempel «Gjoremal». Brukes til mappene, innloggingen og exe-fila, og skal være
        /// det samme som --packId i workflowen. Endres det senere, mister appen innlogging og innstillinger.
        /// </summary>
        public required string Id { get; init; }

        /// <summary>Navnet Tor ser, for eksempel «Gjøremål».</summary>
        public required string Navn { get; init; }

        /// <summary>GitHub-releasen oppdateringene hentes fra, for eksempel «gjoreliste-windows».</summary>
        public required string Release { get; init; }

        /// <summary>Navnet i app_feil. Må stå i regelen feil_inn i databasen: «gjoreliste» og «budsjett» gjør det.</summary>
        public required string FeilApp { get; init; }

        /// <summary>Fargen på toppen og tittellinja.</summary>
        public Color Toppfarge { get; init; } = ColorHelper.FromArgb(255, 0x04, 0x2C, 0x53);

        /// <summary>Teksten i toppen og tittellinja.</summary>
        public Color Topptekst { get; init; } = ColorHelper.FromArgb(255, 0xB5, 0xD4, 0xF4);

        /// <summary>Knapper, valgt rad og brytere, i stedet for aksentfargen i Windows.</summary>
        public Color Aksent { get; init; } = Farger.Blaa;

        /// <summary>Teksten når musa holdes over mikrofonen.</summary>
        public string Mikrofontekst { get; init; } = "Snakk: kommando eller tekst (Ctrl+M)";

        /// <summary>Ikonfila ved siden av exe-fila. Standard: Assets\&lt;Id&gt;.ico.</summary>
        public string? Ikon { get; init; }

        /// <summary>Størrelsen på hovedvinduet første gang, i vanlige punkter.</summary>
        public int Bredde { get; init; } = 1400;
        public int Hoyde { get; init; } = 880;

        /// <summary>Usann i prøveappen: da sendes feil aldri til serveren.</summary>
        public bool SendFeil { get; init; } = true;

        /// <summary>Lager klienten. Standard er den ekte <see cref="SupabaseKlient"/> med innloggingen i Windows.</summary>
        public Func<ISupabase>? LagSupabase { get; init; }

        /// <summary>
        /// Lagre det som ble sagt sist, i klartekst på PC-en (siste-tale.txt, til feilsøking). Usann når talen kan ha noe i seg som
        /// ikke skal ligge åpent, for eksempel beløp.
        /// </summary>
        public bool HuskSisteTale { get; init; } = true;

        /// <summary>Sann når noe er på vei til serveren, så appen ikke oppgraderer seg selv i kurven akkurat nå.</summary>
        public Func<bool>? ErOpptatt { get; init; }

        /// <summary>Gjøres ferdig før appen avslutter (høyst 30 sekunder), for eksempel køen med endringer.</summary>
        public Func<Task>? ForAvslutning { get; init; }

        /// <summary>Windows logger av: lagre med en gang. Må være ferdig på et par sekunder.</summary>
        public Action? VedAvlogging { get; init; }

        /// <summary>Appen avinstalleres: ta bort det den har registrert i Windows. Ingen vinduer, ferdig på et par sekunder.</summary>
        public Action? VedAvinstallering { get; init; }

        /// <summary>Venstreklikk på ikonet i kurven, på vindustråden. Null = hovedvinduet hentes fram.</summary>
        public Action? VedKurvklikk { get; init; }

        private Appmapper? _mapper;

        public Appmapper Mapper => _mapper ??= new Appmapper(Id);

        internal string Ikonfil => System.IO.Path.Combine(AppContext.BaseDirectory, Ikon ?? System.IO.Path.Combine("Assets", Id + ".ico"));
    }
}
