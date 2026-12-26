using System;
using Felles.App;

namespace Prove
{
    public static class Program
    {
        [STAThread]
        public static int Main(string[] args) => Oppstart.Kjor(new AppOppsett
        {
            Id = "FellesProve",
            Navn = "Prøve",
            Release = "finnes-ikke",
            FeilApp = "prove",
            Ikon = @"Assets\Prove.ico",
            SendFeil = false,                       // aldri noe til serveren herfra
            LagSupabase = () => new FalskSupabase(), // ingen ekte innlogging
        }, args, () => new App());
    }
}
