namespace Budsjett.Win
{
    public static class Program
    {
        /// <summary>
        /// «--prove» gir prøvemodus: oppdiktede data, egne mapper og ingen kall på nettet. «--bilde» og «--selvtest» er alltid prøve.
        /// </summary>
        [STAThread]
        public static int Main(string[] args)
        {
            bool prove = args.Any(a => a is "--prove" or "--bilde" or "--selvtest");
            Vert.Prove = prove;
            return Oppstart.Kjor(new AppOppsett
            {
                Id = prove ? "BudsjettProve" : "Budsjett",
                Navn = prove ? "Budsjett · Prøvedata" : "Budsjett",
                Release = prove ? "finnes-ikke" : "budsjett-windows",
                FeilApp = "budsjett",
                Ikon = @"Assets\Budsjett.ico",
                SendFeil = !prove,
                HuskSisteTale = false, // beløp og navn på kategorier hører ikke hjemme i en åpen fil
                LagSupabase = prove ? () => new Prove.FalskSupabase() : null,
                ErOpptatt = Vert.ErOpptatt,
                ForAvslutning = Vert.ForAvslutningAsync,
                VedAvlogging = Vert.LagreNaa,
                VedAvinstallering = prove ? null : Protokoll.Fjern,
            }, args, () => new App());
        }
    }
}
