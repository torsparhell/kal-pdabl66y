# Viser et stort varsel på PC-skjermen for strom.mjs i noen sekunder. JSON på stdin: { modell, gb }
# Tar aldri fokus, slipper museklikk rett gjennom og forsvinner selv. Vises på alle skjermene; der pekeren er, ligger det
# ved pekeren, for Moonbum viser ofte bare utsnittet rundt den.
param([int]$Sek = 10)
$ErrorActionPreference = 'Stop'
$inn = (New-Object IO.StreamReader ([Console]::OpenStandardInput()), (New-Object Text.UTF8Encoding $false)).ReadToEnd() | ConvertFrom-Json
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Windows.Forms; using System.Runtime.InteropServices;
public class LokalKiVarsel : Form {
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr e, int x, int y, int b, int o, uint f);
  protected override bool ShowWithoutActivation { get { return true; } }
  // TOPMOST, TRANSPARENT (klikk går gjennom), TOOLWINDOW, LAYERED, NOACTIVATE
  protected override CreateParams CreateParams { get { var p = base.CreateParams; p.ExStyle |= 0x8 | 0x20 | 0x80 | 0x80000 | 0x8000000; return p; } }
  public void Vis() { Show(); SetWindowPos(Handle, new IntPtr(-1), 0, 0, 0, 0, 0x1 | 0x2 | 0x10 | 0x40); }
}
'@
[void][LokalKiVarsel]::SetProcessDPIAware()
$gb = ([double]$inn.gb).ToString('0.0', [Globalization.CultureInfo]::GetCultureInfo('nb-NO'))
$under = 'Koble fra når du er ferdig, så får modellen mer plass.'
if ([double]$inn.gb -ge 0.1) { $under = "Sunshine bruker $gb GB av skjermkortet. " + $under }
$peker = [Windows.Forms.Cursor]::Position
$vinduer = @(foreach ($s in [Windows.Forms.Screen]::AllScreens) {
  $f = $s.Bounds; $h = [Math]::Max(110, [int]($f.Height * 0.15)); $b = [Math]::Min([int]($f.Width * 0.48), $h * 5)
  $v = New-Object LokalKiVarsel
  $v.FormBorderStyle = 'None'; $v.StartPosition = 'Manual'; $v.ShowInTaskbar = $false; $v.AutoScaleMode = 'None'; $v.Opacity = 0.96
  $v.BackColor = [Drawing.Color]::FromArgb(255, 200, 80); $v.ForeColor = [Drawing.Color]::FromArgb(30, 22, 0)
  $x = $f.Left + [int](($f.Width - $b) / 2); $y = $f.Top + [int]($f.Height * 0.06)
  if ($f.Contains($peker)) {
    $x = [Math]::Max($f.Left, [Math]::Min($f.Right - $b, $peker.X - [int]($b / 2)))
    $y = $peker.Y - $h - 40; if ($y -lt $f.Top) { $y = [Math]::Min($f.Bottom - $h, $peker.Y + 40) }
  }
  $v.Bounds = New-Object Drawing.Rectangle $x, $y, $b, $h
  $rader = @(@('Du er fortsatt tilkoblet', 0.25, 'Bold', 0.06, 0.34), @("Lokal KI laster inn $($inn.modell)", 0.17, 'Bold', 0.40, 0.25), @($under, 0.125, 'Regular', 0.66, 0.26))
  foreach ($r in $rader) {
    $t = New-Object Windows.Forms.Label
    $t.Text = $r[0]; $t.AutoSize = $false; $t.TextAlign = 'MiddleCenter'; $t.UseMnemonic = $false; $t.BackColor = $v.BackColor
    $t.Bounds = New-Object Drawing.Rectangle 0, ([int]($h * $r[3])), $b, ([int]($h * $r[4]))
    # Krymp skriften til linja får plass, så ingenting kuttes
    $px = $h * $r[1]
    do { $skrift = New-Object Drawing.Font 'Segoe UI', ([single]$px), ([Drawing.FontStyle]$r[2]), ([Drawing.GraphicsUnit]::Pixel); $px *= 0.93 } while ($px -gt 9 -and [Windows.Forms.TextRenderer]::MeasureText($t.Text, $skrift).Width -gt $b * 0.95)
    $t.Font = $skrift; $v.Controls.Add($t)
  }
  $v
})
$ur = New-Object Windows.Forms.Timer; $ur.Interval = $Sek * 1000
$ur.Add_Tick({ [Windows.Forms.Application]::ExitThread() }); $ur.Start()
foreach ($v in $vinduer) { $v.Vis() }
[Windows.Forms.Application]::Run()
