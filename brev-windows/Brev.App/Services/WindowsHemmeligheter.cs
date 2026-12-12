using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// Passord og Google-nøkler i Windows' Legitimasjonsbehandling (Credential Manager), for innlogget bruker.
    /// Brukes direkte gjennom Win32 (CredRead/CredWrite) – det virker i en app uten pakke (MSIX), og trenger
    /// ingen ekstra pakker. Hver hemmelighet heter «Brev/&lt;nøkkel&gt;» der.
    /// Verdiene logges aldri.
    /// </summary>
    public sealed class WindowsHemmeligheter : ISecretStore
    {
        private const string Prefiks = "Brev/";
        private const uint CRED_TYPE_GENERIC = 1;
        private const uint CRED_PERSIST_LOCAL_MACHINE = 2;
        private const int ERROR_NOT_FOUND = 1168;
        private const int MaksBytes = 5 * 512; // CRED_MAX_CREDENTIAL_BLOB_SIZE

        public string? Get(string key)
        {
            if (!CredRead(Prefiks + key, CRED_TYPE_GENERIC, 0, out IntPtr peker))
            {
                int kode = Marshal.GetLastWin32Error();
                if (kode != ERROR_NOT_FOUND)
                {
                    Logg.Info("Fant ikke hemmeligheten i Legitimasjonsbehandling (feilkode " + kode + ").");
                }
                return null;
            }

            try
            {
                CREDENTIAL cred = Marshal.PtrToStructure<CREDENTIAL>(peker);
                if (cred.CredentialBlob == IntPtr.Zero || cred.CredentialBlobSize == 0)
                {
                    return "";
                }
                byte[] bytes = new byte[cred.CredentialBlobSize];
                Marshal.Copy(cred.CredentialBlob, bytes, 0, bytes.Length);
                return Encoding.UTF8.GetString(bytes);
            }
            finally
            {
                CredFree(peker);
            }
        }

        public void Set(string key, string value)
        {
            byte[] bytes = Encoding.UTF8.GetBytes(value ?? "");
            if (bytes.Length > MaksBytes)
            {
                throw new InvalidOperationException("Hemmeligheten er for lang til å lagres i Windows' legitimasjonsbehandling.");
            }

            IntPtr blob = Marshal.AllocHGlobal(Math.Max(bytes.Length, 1));
            try
            {
                Marshal.Copy(bytes, 0, blob, bytes.Length);
                var cred = new CREDENTIAL
                {
                    Flags = 0,
                    Type = CRED_TYPE_GENERIC,
                    TargetName = Prefiks + key,
                    Comment = null,
                    CredentialBlobSize = (uint)bytes.Length,
                    CredentialBlob = blob,
                    Persist = CRED_PERSIST_LOCAL_MACHINE,
                    AttributeCount = 0,
                    Attributes = IntPtr.Zero,
                    TargetAlias = null,
                    UserName = "Brev",
                };
                if (!CredWrite(ref cred, 0))
                {
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "Kunne ikke lagre i Windows' legitimasjonsbehandling.");
                }
            }
            finally
            {
                // Ikke la passordet ligge igjen i minnet lenger enn nødvendig.
                for (int i = 0; i < bytes.Length; i++)
                {
                    Marshal.WriteByte(blob, i, 0);
                }
                Marshal.FreeHGlobal(blob);
            }
        }

        public void Delete(string key)
        {
            if (!CredDelete(Prefiks + key, CRED_TYPE_GENERIC, 0))
            {
                int kode = Marshal.GetLastWin32Error();
                if (kode != ERROR_NOT_FOUND)
                {
                    Logg.Info("Kunne ikke slette hemmeligheten i Legitimasjonsbehandling (feilkode " + kode + ").");
                }
            }
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct CREDENTIAL
        {
            public uint Flags;
            public uint Type;
            public string TargetName;
            public string? Comment;
            public System.Runtime.InteropServices.ComTypes.FILETIME LastWritten;
            public uint CredentialBlobSize;
            public IntPtr CredentialBlob;
            public uint Persist;
            public uint AttributeCount;
            public IntPtr Attributes;
            public string? TargetAlias;
            public string? UserName;
        }

        [DllImport("advapi32.dll", EntryPoint = "CredReadW", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool CredRead(string target, uint type, uint reservedFlag, out IntPtr credential);

        [DllImport("advapi32.dll", EntryPoint = "CredWriteW", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool CredWrite([In] ref CREDENTIAL credential, uint flags);

        [DllImport("advapi32.dll", EntryPoint = "CredDeleteW", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool CredDelete(string target, uint type, uint flags);

        [DllImport("advapi32.dll", SetLastError = false)]
        private static extern void CredFree(IntPtr buffer);
    }
}
