using System;
using System.IO;
using Felles.Core;
using Xunit;

namespace Felles.Core.Tests;

public class StartforsokTests
{
    [Fact]
    public void SammeVersjonProvesBareEnGang()
    {
        var mappe = Path.Combine(Path.GetTempPath(), "startforsok-" + Guid.NewGuid().ToString("N"));
        var fil = Path.Combine(mappe, "provd.txt");
        try
        {
            Assert.True(Startforsok.Ta(fil, "0.1.7"));
            Assert.False(Startforsok.Ta(fil, "0.1.7"));
            Assert.True(Startforsok.Ta(fil, "0.1.8"));
            Assert.False(Startforsok.Ta(fil, ""));
            // Kan merket ikke skrives (stien er en mappe), prøves det ikke
            Assert.False(Startforsok.Ta(mappe, "0.1.9"));
        }
        finally
        {
            Directory.Delete(mappe, true);
        }
    }
}
