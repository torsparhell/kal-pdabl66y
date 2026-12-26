using Xunit;

namespace Brev.Core.Tests;

/// <summary>PDF-vinduet (26.12.2026). To oppdiktede sider: «Hei fra side en» og «Side to med blåbær» (den siste snudd 90 grader).</summary>
public class PdfDokumentTests
{
    private static readonly byte[] Apen = Convert.FromBase64String(
        "JVBERi0xLjQKMSAwIG9iago8PC9UeXBlL0NhdGFsb2cvUGFnZXMgMiAwIFI+PgplbmRvYmoKMiAwIG9iago8PC9UeXBlL1BhZ2VzL0NvdW50ID" +
        "IvS2lkc1s1IDAgUiA3IDAgUl0+PgplbmRvYmoKMyAwIG9iago8PC9UeXBlL0ZvbnQvU3VidHlwZS9UeXBlMS9CYXNlRm9udC9IZWx2ZXRpY2Ev" +
        "RW5jb2RpbmcvV2luQW5zaUVuY29kaW5nPj4KZW5kb2JqCjQgMCBvYmoKPDwvTGVuZ3RoIDQ2Pj5zdHJlYW0KQlQgL0YxIDI0IFRmIDcyIDcwMC" +
        "BUZCAoSGVpIGZyYSBzaWRlIGVuKSBUaiBFVAplbmRzdHJlYW0KZW5kb2JqCjUgMCBvYmoKPDwvVHlwZS9QYWdlL1BhcmVudCAyIDAgUi9NZWRp" +
        "YUJveFswIDAgNTk1IDg0Ml0vQ29udGVudHMgNCAwIFIvUmVzb3VyY2VzPDwvRm9udDw8L0YxIDMgMCBSPj4+Pj4+CmVuZG9iago2IDAgb2JqCj" +
        "w8L0xlbmd0aCA0OT4+c3RyZWFtCkJUIC9GMSAyNCBUZiA3MiA3MDAgVGQgKFNpZGUgdG8gbWVkIGJs5WLmcikgVGogRVQKZW5kc3RyZWFtCmVu" +
        "ZG9iago3IDAgb2JqCjw8L1R5cGUvUGFnZS9QYXJlbnQgMiAwIFIvTWVkaWFCb3hbMCAwIDU5NSA4NDJdL0NvbnRlbnRzIDYgMCBSL1Jlc291cm" +
        "Nlczw8L0ZvbnQ8PC9GMSAzIDAgUj4+Pj4vUm90YXRlIDkwPj4KZW5kb2JqCnhyZWYKMCA4CjAwMDAwMDAwMDAgNjU1MzUgZiAKMDAwMDAwMDAw" +
        "OSAwMDAwMCBuIAowMDAwMDAwMDU0IDAwMDAwIG4gCjAwMDAwMDAxMTEgMDAwMDAgbiAKMDAwMDAwMDE5OSAwMDAwMCBuIAowMDAwMDAwMjkyID" +
        "AwMDAwIG4gCjAwMDAwMDA0MDQgMDAwMDAgbiAKMDAwMDAwMDUwMCAwMDAwMCBuIAp0cmFpbGVyPDwvU2l6ZSA4L1Jvb3QgMSAwIFI+PgpzdGFy" +
        "dHhyZWYKNjIyCiUlRU9GCg==");

    /// <summary>Den samme fila, låst med passordet «hemmelig».</summary>
    private static readonly byte[] Laast = Convert.FromBase64String(
        "JVBERi0xLjYKJb/3ov4KMSAwIG9iago8PCAvUGFnZXMgMiAwIFIgL1R5cGUgL0NhdGFsb2cgPj4KZW5kb2JqCjIgMCBvYmoKPDwgL0NvdW50ID" +
        "IgL0tpZHMgWyAzIDAgUiA0IDAgUiBdIC9UeXBlIC9QYWdlcyA+PgplbmRvYmoKMyAwIG9iago8PCAvQ29udGVudHMgNSAwIFIgL01lZGlhQm94" +
        "IFsgMCAwIDU5NSA4NDIgXSAvUGFyZW50IDIgMCBSIC9SZXNvdXJjZXMgPDwgL0ZvbnQgPDwgL0YxIDYgMCBSID4+ID4+IC9UeXBlIC9QYWdlID" +
        "4+CmVuZG9iago0IDAgb2JqCjw8IC9Db250ZW50cyA3IDAgUiAvTWVkaWFCb3ggWyAwIDAgNTk1IDg0MiBdIC9QYXJlbnQgMiAwIFIgL1Jlc291" +
        "cmNlcyA8PCAvRm9udCA8PCAvRjEgNiAwIFIgPj4gPj4gL1JvdGF0ZSA5MCAvVHlwZSAvUGFnZSA+PgplbmRvYmoKNSAwIG9iago8PCAvTGVuZ3" +
        "RoIDgwIC9GaWx0ZXIgL0ZsYXRlRGVjb2RlID4+CnN0cmVhbQqnvEVpiuKxyNg8ZDjK/a/GEchYNrpYg+mpXfGW5OOhgbVFDH1Yz52iWXxQ0JUp" +
        "14J6C/Z7LWgFyXYk0V+GgbaGIskdqseQlzTQEV/Not1o2GVuZHN0cmVhbQplbmRvYmoKNiAwIG9iago8PCAvQmFzZUZvbnQgL0hlbHZldGljYS" +
        "AvRW5jb2RpbmcgL1dpbkFuc2lFbmNvZGluZyAvU3VidHlwZSAvVHlwZTEgL1R5cGUgL0ZvbnQgPj4KZW5kb2JqCjcgMCBvYmoKPDwgL0xlbmd0" +
        "aCA4MCAvRmlsdGVyIC9GbGF0ZURlY29kZSA+PgpzdHJlYW0KU0iW6wL0dQglrARMiX6hd9Q1ZVNZ0aTl+NxWfIuNSqelx7Q+8IJRR3xdRBfhFu" +
        "MGnc5btMWqD1rDJ1z2pXv3Zgm0Xn8Ye144f46lk16Zpf9lbmRzdHJlYW0KZW5kb2JqCjggMCBvYmoKPDwgL0NGIDw8IC9TdGRDRiA8PCAvQXV0" +
        "aEV2ZW50IC9Eb2NPcGVuIC9DRk0gL0FFU1YyIC9MZW5ndGggMTYgPj4gPj4gL0ZpbHRlciAvU3RhbmRhcmQgL0xlbmd0aCAxMjggL08gPDUwMz" +
        "cxYTc2N2FjMjA5NDk3OWVjNmFlNGViODJmN2MxYjJiN2M0MjZmYTkzODg0YzYxMGE2YTlkNjM5NWZjMDc+IC9PRSA8PiAvUCAtNCAvUiA0IC9T" +
        "dG1GIC9TdGRDRiAvU3RyRiAvU3RkQ0YgL1UgPDc2NWYyYWY5ZDU4ZDJlMWUxYmI2ODA2OWIwOWExODAyMDAyMTQ0Njk5MGI5ZTQxMTQwNzFhNG" +
        "Q5MTA0OTg0YzE+IC9VRSA8PiAvViA0ID4+CmVuZG9iagp4cmVmCjAgOQowMDAwMDAwMDAwIDY1NTM1IGYgCjAwMDAwMDAwMTUgMDAwMDAgbiAK" +
        "MDAwMDAwMDA2NCAwMDAwMCBuIAowMDAwMDAwMTI5IDAwMDAwIG4gCjAwMDAwMDAyNTcgMDAwMDAgbiAKMDAwMDAwMDM5NiAwMDAwMCBuIAowMD" +
        "AwMDAwNTQ2IDAwMDAwIG4gCjAwMDAwMDA2NDMgMDAwMDAgbiAKMDAwMDAwMDc5MyAwMDAwMCBuIAp0cmFpbGVyIDw8IC9Sb290IDEgMCBSIC9T" +
        "aXplIDkgL0lEIFs8ZGM3ZmY4NzFlZTYxMTYwNzFkNzM1NTEwNmI4YTZkOWQ+PGRjN2ZmODcxZWU2MTE2MDcxZDczNTUxMDZiOGE2ZDlkPl0gL0" +
        "VuY3J5cHQgOCAwIFIgPj4Kc3RhcnR4cmVmCjExMDYKJSVFT0YK");

    [Fact]
    public void Sider_og_maal_leses_ogsaa_naar_siden_er_snudd()
    {
        using var pdf = PdfDokument.Aapne(Apen);
        Assert.Equal(2, pdf.AntallSider);
        Assert.Equal((595.0, 842.0), pdf.Maal[0]);
        Assert.Equal((842.0, 595.0), pdf.Maal[1]);
    }

    [Fact]
    public void Siden_tegnes_paa_hvitt_med_svart_tekst()
    {
        using var pdf = PdfDokument.Aapne(Apen);
        var bilde = pdf.Tegn(0, 298, 421)!;
        Assert.Equal(298 * 421 * 4, bilde.Length);
        Assert.Equal(255, (int)bilde[0]);
        Assert.Contains(bilde.Where((_, i) => i % 4 == 0), b => b < 60);
        Assert.Null(pdf.Tegn(7, 10, 10));
    }

    [Fact]
    public void Tekst_finnes_og_kan_kopieres()
    {
        using var pdf = PdfDokument.Aapne(Apen);
        Assert.Equal("Hei fra side en", pdf.Tekst(0, 0, 999));
        var treff = Assert.Single(pdf.Sok(1, "BLÅBÆR"));
        Assert.Equal("blåbær", pdf.Tekst(1, treff.Start, treff.Antall));
        Assert.Single(pdf.Sok(0, "side"));
        Assert.Empty(pdf.Sok(0, "finnes ikke"));
        Assert.Empty(pdf.Sok(0, " "));
        Assert.Single(pdf.Sok(0, "  fra   SIDE "));
    }

    [Fact]
    public void Flaten_til_et_ord_ligger_der_ordet_vises_ogsaa_paa_snudd_side()
    {
        using var pdf = PdfDokument.Aapne(Apen);
        for (var side = 0; side < 2; side++)
        {
            var treff = Assert.Single(pdf.Sok(side, side == 0 ? "fra" : "med"));
            var flate = Assert.Single(pdf.Flater(side, treff.Start, treff.Antall));
            var (b, h) = pdf.Maal[side];
            Assert.True(flate.X > 0 && flate.Y > 0 && flate.X + flate.Bredde < b && flate.Y + flate.Hoyde < h);
            var tegn = pdf.TegnVed(side, flate.X + flate.Bredde / 2, flate.Y + flate.Hoyde / 2);
            Assert.True(tegn >= treff.Start && tegn < treff.Start + treff.Antall);
        }
        Assert.Equal(-1, pdf.TegnVed(0, 5, 5));
    }

    [Fact]
    public void Passord_og_odelagt_fil_gir_hver_sin_feil()
    {
        Assert.Equal(PdfFeil.Passord, Feil(Laast, null));
        Assert.Equal(PdfFeil.Passord, Feil(Laast, "feil"));
        using var pdf = PdfDokument.Aapne(Laast, "hemmelig");
        Assert.Equal(2, pdf.AntallSider);
        Assert.Equal(PdfFeil.Odelagt, Feil(new byte[] { 1, 2, 3 }, null));
        Assert.Equal(PdfFeil.Odelagt, Feil(Array.Empty<byte>(), null));
        Assert.Equal(PdfFeil.Odelagt, Feil(Apen.Take(40).ToArray(), null));
    }

    [Fact]
    public void Lukket_dokument_svarer_tomt_i_stedet_for_aa_krasje()
    {
        var pdf = PdfDokument.Aapne(Apen);
        pdf.Dispose();
        pdf.Dispose();
        Assert.Null(pdf.Tegn(0, 10, 10));
        Assert.Equal("", pdf.Tekst(0, 0, 5));
        Assert.Empty(pdf.Sok(0, "side"));
    }

    [Fact]
    public void Kjenner_igjen_en_pdf()
    {
        Assert.True(PdfDokument.ErPdf(Apen));
        Assert.False(PdfDokument.ErPdf("hei"u8));
    }

    private static PdfFeil? Feil(byte[] data, string? passord)
    {
        try
        {
            PdfDokument.Aapne(data, passord).Dispose();
            return null;
        }
        catch (PdfUnntak feil)
        {
            return feil.Type;
        }
    }
}
