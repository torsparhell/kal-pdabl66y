using Windows.Devices.Geolocation;

namespace Almanakk.Skjerm;

/// <summary>Posisjonen til PC-en, til været. Windows spør om lov første gang, og null betyr nei eller ukjent.</summary>
internal sealed class Posisjon : IPosisjon
{
    public async Task<(double Bredde, double Lengde)?> HentAsync(CancellationToken avbryt = default)
    {
        try
        {
            if (await Geolocator.RequestAccessAsync() != GeolocationAccessStatus.Allowed) return null;
            var p = (await new Geolocator { DesiredAccuracyInMeters = 3000 }.GetGeopositionAsync(TimeSpan.FromHours(1), TimeSpan.FromSeconds(10))).Coordinate.Point.Position;
            return (p.Latitude, p.Longitude);
        }
        catch (Exception f) { Logg.Feil("Posisjon", f); return null; }
    }
}
