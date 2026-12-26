using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

namespace Felles.Core;

/// <summary>Regnestykkene bak opptaket: nivå, grense for tale, forsterkning og formatet NB-Whisper vil ha (16 kHz mono, 16 bit).</summary>
public static class Lyd
{
    public const int Frekvens = 16000;

    /// <summary>Lydnivået (0–1) i 16-biters lyd.</summary>
    public static double Rms(ReadOnlySpan<byte> pcm)
    {
        int antall = pcm.Length / 2;
        if (antall == 0) return 0;
        double sum = 0;
        for (int i = 0; i < antall; i++)
        {
            double s = BitConverter.ToInt16(pcm.Slice(i * 2, 2)) / 32768.0;
            sum += s * s;
        }
        return Math.Sqrt(sum / antall);
    }

    /// <summary>
    /// Grensen for tale. Automatisk (følsomhet 0): 2,5 ganger støyen i rommet, minst 0,0005.
    /// Fast følsomhet 1–10: 1 = 0,02 (bare tydelig tale), 10 = 0,0002 (hører svært svak lyd).
    /// </summary>
    public static double Terskel(double stoy, int folsomhet) => folsomhet >= 1
        ? 0.02 * Math.Pow(0.6, Math.Clamp(folsomhet, 1, 10) - 1)
        : Math.Max(0.0005, Math.Min(stoy, 0.02) * 2.5);

    /// <summary>Skrur opp svak lyd så den sterkeste toppen havner rundt halv styrke (høyst 40 ganger). NB-Whisper hører svak tale dårlig.</summary>
    public static byte[] Forsterk(byte[] pcm)
    {
        int antall = pcm.Length / 2, topp = 1;
        for (int i = 0; i < antall; i++) topp = Math.Max(topp, Math.Abs((int)BitConverter.ToInt16(pcm, i * 2)));
        double faktor = Math.Min(40.0, 16000.0 / topp);
        if (faktor <= 1.05) return pcm;
        var ut = new byte[antall * 2];
        for (int i = 0; i < antall; i++)
            Skriv(ut, i, BitConverter.ToInt16(pcm, i * 2) * faktor);
        return ut;
    }

    private static void Skriv(byte[] ut, int i, double verdi)
    {
        int v = (int)Math.Clamp(verdi, -32768, 32767);
        ut[i * 2] = (byte)(v & 0xff);
        ut[i * 2 + 1] = (byte)((v >> 8) & 0xff);
    }

    /// <summary>Lyden som WAV, slik NB-Whisper leser den.</summary>
    public static void SkrivWav(Stream ut, byte[] pcm)
    {
        using var w = new BinaryWriter(ut, Encoding.ASCII, leaveOpen: true);
        w.Write(Encoding.ASCII.GetBytes("RIFF"));
        w.Write(36 + pcm.Length);
        w.Write(Encoding.ASCII.GetBytes("WAVEfmt "));
        w.Write(16);
        w.Write((short)1);
        w.Write((short)1);
        w.Write(Frekvens);
        w.Write(Frekvens * 2);
        w.Write((short)2);
        w.Write((short)16);
        w.Write(Encoding.ASCII.GetBytes("data"));
        w.Write(pcm.Length);
        w.Write(pcm);
    }
}

/// <summary>Gjør mikrofonens eget format (ofte 48 kHz, 2 kanaler, flyttall) om til 16 kHz mono, 16 bit – bit for bit mens det tas opp.</summary>
public sealed class Til16k
{
    private readonly int _kanaler;
    private readonly int _bytes;
    private readonly bool _flyt;
    private readonly double _steg;
    private double _pos;
    private float _forrige;

    public Til16k(int frekvens, int kanaler, int bitsPerProve, bool flyttall)
    {
        _kanaler = Math.Max(1, kanaler);
        _bytes = Math.Max(1, bitsPerProve / 8);
        _flyt = flyttall;
        _steg = (double)frekvens / Lyd.Frekvens;
    }

    private float Les(byte[] b, int i) => _flyt && _bytes == 4
        ? BitConverter.ToSingle(b, i)
        : _bytes switch
        {
            2 => BitConverter.ToInt16(b, i) / 32768f,
            3 => ((b[i] << 8) | (b[i + 1] << 16) | (b[i + 2] << 24)) / 2147483648f,
            4 => BitConverter.ToInt32(b, i) / 2147483648f,
            _ => (b[i] - 128) / 128f,
        };

    public byte[] Gjor(byte[] buffer, int lengde)
    {
        int ramme = _bytes * _kanaler, rammer = lengde / ramme;
        var mono = new float[rammer];
        for (int r = 0; r < rammer; r++)
        {
            float sum = 0;
            for (int k = 0; k < _kanaler; k++) sum += Les(buffer, r * ramme + k * _bytes);
            mono[r] = sum / _kanaler;
        }
        var ut = new List<byte>((int)(rammer * 2 / _steg) + 4);
        // Lineær interpolering; _pos er forskjøvet én prøve bakover og fortsetter over buffergrensene
        while (_pos < rammer)
        {
            int i = (int)_pos;
            float a = i == 0 ? _forrige : mono[i - 1];
            short s = (short)Math.Clamp((a + (mono[i] - a) * (_pos - i)) * 32767.0, -32768, 32767);
            ut.Add((byte)(s & 0xff));
            ut.Add((byte)((s >> 8) & 0xff));
            _pos += _steg;
        }
        _pos -= rammer;
        if (rammer > 0) _forrige = mono[rammer - 1];
        return ut.ToArray();
    }
}
