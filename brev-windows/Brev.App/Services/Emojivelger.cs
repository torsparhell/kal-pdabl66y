using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

namespace Brev.Win.Services
{
    /// <summary>
    /// Åpner Windows' egen emoji-velger der markøren står (som Emoji-knappen i Brev Mac, 16.12.2026).
    /// Skrivebordsapper har ingen API for den, så vi trykker Win+. slik Tor ville gjort selv.
    /// </summary>
    internal static class Emojivelger
    {
        private const uint InputTastatur = 1;
        private const uint TastOpp = 0x0002;
        private const ushort VkVenstreWin = 0x5B;
        private const ushort VkPunktum = 0xBE;

        public static void Apne()
        {
            INPUT[] taster =
            {
                Tast(VkVenstreWin, ned: true),
                Tast(VkPunktum, ned: true),
                Tast(VkPunktum, ned: false),
                Tast(VkVenstreWin, ned: false),
            };
            uint sendt = SendInput((uint)taster.Length, taster, Marshal.SizeOf<INPUT>());
            if (sendt != taster.Length)
            {
                throw new Win32Exception(Marshal.GetLastWin32Error(), "Fikk ikke åpnet emoji-velgeren (Win+.)");
            }
        }

        private static INPUT Tast(ushort vk, bool ned) => new()
        {
            type = InputTastatur,
            u = new InputUnion { ki = new KEYBDINPUT { wVk = vk, dwFlags = ned ? 0 : TastOpp } },
        };

        [DllImport("user32.dll", SetLastError = true)]
        private static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);

        [StructLayout(LayoutKind.Sequential)]
        private struct INPUT
        {
            public uint type;
            public InputUnion u;
        }

        [StructLayout(LayoutKind.Explicit)]
        private struct InputUnion
        {
            [FieldOffset(0)] public MOUSEINPUT mi;
            [FieldOffset(0)] public KEYBDINPUT ki;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct MOUSEINPUT
        {
            public int dx;
            public int dy;
            public uint mouseData;
            public uint dwFlags;
            public uint time;
            public IntPtr dwExtraInfo;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct KEYBDINPUT
        {
            public ushort wVk;
            public ushort wScan;
            public uint dwFlags;
            public uint time;
            public IntPtr dwExtraInfo;
        }
    }
}
