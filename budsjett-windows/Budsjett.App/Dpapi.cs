using System.Security.Cryptography;
using System.Text;

namespace Budsjett.Win
{
    /// <summary>
    /// Filene på disken er Tors økonomi. De krypteres med Windows' egen nøkkel for brukeren, så bare han på denne PC-en kan
    /// lese dem.
    /// </summary>
    internal sealed class Dpapi : IFilvern
    {
        private static readonly byte[] Merke = Encoding.UTF8.GetBytes("no.sparhell.budsjett.filer");

        public string Lukk(string tekst) =>
            Convert.ToBase64String(ProtectedData.Protect(Encoding.UTF8.GetBytes(tekst), Merke, DataProtectionScope.CurrentUser));

        public string Apne(string lukket) =>
            Encoding.UTF8.GetString(ProtectedData.Unprotect(Convert.FromBase64String(lukket), Merke, DataProtectionScope.CurrentUser));
    }
}
