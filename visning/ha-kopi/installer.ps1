# Gjør PC-en Visning klar til å ta imot Home Assistants sikkerhetskopier (Tor 22.12.2026).
# Kjør i PowerShell:  irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/visning/ha-kopi/installer.ps1 | iex
# Lager mappa HA-kopier, en egen Windows-bruker (hakopi) som bare får den ene mappa, og en deling som bare er åpen på
# hjemmenettet. Passordet lages her på PC-en, legges på utklippstavla og vises eller lagres aldri. Ingen hemmeligheter i repoet.
# Kan kjøres flere ganger. Les visning/ha-kopi/README.md.
$ErrorActionPreference = "Stop"
$url = "https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/visning/ha-kopi/installer.ps1"
$bruker = "hakopi"
$deling = "HA-kopier"
$disk = "F"   # Arbeidsdisk. Tor 22.12.2026: aldri på C:
$mappe = "${disk}:\HA-kopier"
$regel = "HA-kopier (bare hjemmenettet)"

# 1. Trenger administrator: åpner seg selv på nytt og ber om «Ja»
$meg = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not ([Security.Principal.WindowsPrincipal]$meg).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  Write-Host "Windows spør om lov til å gjøre endringer. Svar Ja. Resten skjer i det nye vinduet."
  Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -NoExit -Command `"irm $url | iex`""
  return
}

function Nytt-Passord {
  # 32 tilfeldige tegn, jevnt fordelt (byte over 247 kastes), bare bokstaver og tall så alle systemer tåler det
  $tegn = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
  $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
  $b = New-Object byte[] 1
  do {
    $ut = New-Object Text.StringBuilder
    while ($ut.Length -lt 32) { $rng.GetBytes($b); if ($b[0] -lt 248) { [void]$ut.Append($tegn[$b[0] % 62]) } }
    $p = $ut.ToString()
  } until ($p -cmatch "[A-Z]" -and $p -cmatch "[a-z]" -and $p -match "[0-9]")
  $rng.Dispose()
  $p
}

function Til-Utklippstavle($tekst) {
  # Merket slik at Windows ikke tar det med i utklippshistorikken (Win+V) eller sender det til andre enheter
  Add-Type -AssemblyName System.Windows.Forms
  $d = New-Object Windows.Forms.DataObject
  $d.SetText($tekst)
  foreach ($f in "CanIncludeInClipboardHistory", "CanUploadToCloudClipboard", "ExcludeClipboardContentFromMonitorProcessing") {
    $d.SetData($f, (New-Object IO.MemoryStream(, [byte[]](0, 0, 0, 0))))
  }
  [Windows.Forms.Clipboard]::SetDataObject($d, $true)
}

Write-Host "`n== Plass til Home Assistants sikkerhetskopier ==" -ForegroundColor Cyan

# 2. Hjemmenettet må være merket som privat i Windows, ellers er delingen stengt
$nett = Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq "Up" } | Select-Object -First 1
if (-not $nett) { throw "PC-en er ikke på nett." }
$profil = Get-NetConnectionProfile -InterfaceIndex $nett.InterfaceIndex
if ($profil.NetworkCategory -eq "Public") {
  Write-Host "Windows tror at «$($profil.Name)» er et offentlig nett. Da er delingen stengt." -ForegroundColor Yellow
  if ((Read-Host "Er dette hjemmenettet ditt? (j/n)") -ne "j") { throw "Stoppet. Ingenting er endret." }
  Set-NetConnectionProfile -InterfaceIndex $nett.InterfaceIndex -NetworkCategory Private
}
$vol = Get-Volume -DriveLetter $disk -ErrorAction SilentlyContinue
if (-not $vol) { throw "Finner ikke disken ${disk}:. Ingenting er endret." }
if ($vol.FileSystemType -notin "NTFS", "ReFS") { throw "${disk}: er $($vol.FileSystemType) og kan ikke ha egne tilganger på mappa. Ingenting er endret. Si fra til Claude." }
$ledig = [math]::Round($vol.SizeRemaining / 1GB)
if ($ledig -lt 20) { throw "Bare $ledig GB ledig på ${disk}:. Kopiene trenger rundt 10 GB. Ingenting er endret." }

# 3. Brukeren: ikke medlem av noen grupper. Finnes den fra før, beholdes passordet hvis du ikke ber om et nytt
$passord = $null
$finnes = Get-LocalUser -Name $bruker -ErrorAction SilentlyContinue
if (-not $finnes -or (Read-Host "Brukeren finnes fra før. Lage nytt passord? Da må det limes inn i Home Assistant på nytt. (j/n)") -eq "j") {
  $passord = Nytt-Passord
  $sikkert = ConvertTo-SecureString $passord -AsPlainText -Force
  if ($finnes) { Set-LocalUser -Name $bruker -Password $sikkert }
  else {
    New-LocalUser -Name $bruker -Password $sikkert -PasswordNeverExpires -UserMayNotChangePassword -AccountNeverExpires `
      -Description "Bare for Home Assistants sikkerhetskopier" | Out-Null
  }
}
$konto = "$env:COMPUTERNAME\$bruker"

# 4. Mappa: bare systemet, administratorer, du (lese) og hakopi (lese og skrive). SID-er, så det virker på norsk Windows
New-Item -ItemType Directory -Force -Path $mappe | Out-Null
$acl = New-Object Security.AccessControl.DirectorySecurity
$acl.SetAccessRuleProtection($true, $false)
$arv = [Security.AccessControl.InheritanceFlags]"ContainerInherit,ObjectInherit"
$ingen = [Security.AccessControl.PropagationFlags]::None
foreach ($r in @(
    @((New-Object Security.Principal.SecurityIdentifier "S-1-5-18"), "FullControl"),
    @((New-Object Security.Principal.SecurityIdentifier "S-1-5-32-544"), "FullControl"),
    @($meg.User, "ReadAndExecute"),
    @((Get-LocalUser -Name $bruker).SID, "Modify"))) {
  $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($r[0], [Security.AccessControl.FileSystemRights]$r[1], $arv, $ingen, "Allow")))
}
Set-Acl -LiteralPath $mappe -AclObject $acl

# 5. Delingen: bare hakopi kommer inn
$gammelMappe = Join-Path $env:SystemDrive "HA-kopier"
$gammel = Get-SmbShare -Name $deling -ErrorAction SilentlyContinue
if ($gammel) {
  # Første utgave la mappa på C:. Bare den flyttes, alt annet stopper
  if ($gammel.Path -ne $mappe -and $gammel.Path -ne $gammelMappe) { throw "Det finnes alt en annen deling som heter $deling ($($gammel.Path)). Stoppet." }
  Remove-SmbShare -Name $deling -Force
}
New-SmbShare -Name $deling -Path $mappe -ChangeAccess $konto -CachingMode None -FolderEnumerationMode AccessBased `
  -Description "Home Assistants sikkerhetskopier" | Out-Null

# Flytt det som alt ligger på C:. Mappa på C: slettes bare når alle filene er på plass med riktig størrelse
$flyttet = Test-Path -LiteralPath $gammelMappe
if ($flyttet) {
  $filer = @(Get-ChildItem -LiteralPath $gammelMappe -Recurse -File -Force)
  $mangler = @()
  foreach ($f in $filer) {
    $maal = Join-Path $mappe $f.FullName.Substring($gammelMappe.Length).TrimStart([char]92)
    New-Item -ItemType Directory -Force -Path (Split-Path $maal) | Out-Null
    Copy-Item -LiteralPath $f.FullName -Destination $maal -Force -ErrorAction Continue
    if (-not (Test-Path -LiteralPath $maal) -or (Get-Item -LiteralPath $maal -Force).Length -ne $f.Length) { $mangler += $f.Name }
  }
  if ($mangler) { Write-Host "Fikk ikke flyttet: $($mangler -join ', '). $gammelMappe er ikke slettet. Si fra til Claude." -ForegroundColor Yellow }
  else {
    Remove-Item -LiteralPath $gammelMappe -Recurse -Force
    Write-Host "Flyttet $($filer.Count) filer til $mappe. $gammelMappe er slettet." -ForegroundColor Green
  }
}

# 6. Brannmuren: port 445 bare på privat nett og bare fra samme lokalnett
Get-NetFirewallRule -DisplayName $regel -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName $regel -Direction Inbound -Action Allow -Protocol TCP -LocalPort 445 `
  -Profile Private -RemoteAddress LocalSubnet | Out-Null

# 7. Si fra om andre delinger på PC-en som alle brukere (også hakopi) kan komme inn på. Endrer dem ikke
$alle = "S-1-1-0", "S-1-5-11", "S-1-5-32-545" | ForEach-Object {
  (New-Object Security.Principal.SecurityIdentifier $_).Translate([Security.Principal.NTAccount]).Value }
$andre = Get-SmbShare | Where-Object { -not $_.Special -and $_.Name -ne $deling } |
  Where-Object { Get-SmbShareAccess -Name $_.Name | Where-Object { $_.AccessControlType -eq "Allow" -and $alle -contains $_.AccountName } }
if ($andre) { Write-Host "Obs: disse delingene er åpne for alle brukere på PC-en: $($andre.Name -join ', '). Si fra til Claude." -ForegroundColor Yellow }

# 8. Det som skal inn i Home Assistant
$ip = ($nett.IPv4Address | Select-Object -First 1).IPAddress
Write-Host "`nPC-en er klar." -ForegroundColor Green
if ($passord) {
  Til-Utklippstavle $passord
  $passord = $null
  Write-Host "`nFyll ut dette i Home Assistant (Innstillinger > System > Lagring > Legg til lagring):"
  Write-Host "  Navn:          Visning"
  Write-Host "  Bruk:          Sikkerhetskopi (Backup)"
  Write-Host "  Server:        $ip"
  Write-Host "  Type:          Samba/Windows (CIFS)"
  Write-Host "  Deling:        $deling"
  Write-Host "  Brukernavn:    $bruker"
  Write-Host "  Passord:       ligger på utklippstavla – trykk Ctrl+V i feltet"
  Start-Process explorer.exe "http://homeassistant.local:8123/config/storage"
  Read-Host "`nTrykk Enter her når Home Assistant har koblet til. Da tømmes utklippstavla" | Out-Null
  [Windows.Forms.Clipboard]::Clear()
}

# 9. Kontroll: er Home Assistant inne?
$okt = Get-SmbSession -ErrorAction SilentlyContinue | Where-Object { $_.ClientUserName -like "*\$bruker" }
if ($okt) { Write-Host "Home Assistant er koblet til mappa $mappe." -ForegroundColor Green }
elseif ($flyttet) { Write-Host "Kopiene skal nå til $mappe. Si fra til Claude, så kobles Home Assistant til på nytt." -ForegroundColor Green }
else { Write-Host "Ser ikke Home Assistant på delingen ennå. Fikk du feil i Home Assistant, kjør skriptet på nytt og svar j på nytt passord." -ForegroundColor Yellow }
Write-Host "Ferdig. Du kan lukke vinduet."
