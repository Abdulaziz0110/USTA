# menu - bosh menyu va o'zini yangilash
try { $Host.UI.RawUI.WindowTitle = 'USTA - kompyuter yordamchisi' } catch {}
try {
    $ui = $Host.UI.RawUI; $h = [math]::Min(42, $ui.MaxPhysicalWindowSize.Height - 2)
    $bs = $ui.BufferSize; if ($bs.Height -lt 3000) { $bs.Height = 3000; $ui.BufferSize = $bs }
    $ws = $ui.WindowSize; if ($ws.Height -lt $h) { $ws.Height = $h; $ui.WindowSize = $ws }
} catch {}

function Get-LatestInfo([int]$ms) {
    # Alohida oqimda so'raydi: internet yo'q yoki sekin bo'lsa ham $ms dan ortiq kutmaydi.
    try {
        if (-not [Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable()) { return $null }
        $ps = [powershell]::Create()
        [void]$ps.AddScript({
                param($u)
                [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
                $w = New-Object Net.WebClient; $w.Headers.Add('User-Agent', 'USTA'); $w.Encoding = [Text.Encoding]::UTF8
                $w.DownloadString($u)
            }).AddArgument("https://github.com/$UstaRepo/releases/latest/download/version.json")
        $h = $ps.BeginInvoke()
        if (-not $h.AsyncWaitHandle.WaitOne($ms)) { return $null }
        $txt = [string]($ps.EndInvoke($h) | Select-Object -First 1)
        $ps.Dispose()
        if (-not $txt) { return $null }
        return ($txt | ConvertFrom-Json)
    } catch { return $null }
}
function Update-Usta($info) {
    $new = $env:USTA_BAT + '.new'; $old = $env:USTA_BAT + '.old'
    try {
        Write-Host ('  Yangi versiya chiqibdi: {0}. Yuklanmoqda...' -f $info.version) -ForegroundColor Cyan
        if (-not (Download-File "https://github.com/$UstaRepo/releases/latest/download/USTA.bat" $new)) { throw "yuklab bo'lmadi" }
        if ((Get-FileHash -LiteralPath $new -Algorithm SHA256).Hash -ine [string]$info.sha256) { throw 'SHA-256 mos emas' }
        if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force -ErrorAction Stop }
        Move-Item -LiteralPath $env:USTA_BAT -Destination $old -ErrorAction Stop
        try { Move-Item -LiteralPath $new -Destination $env:USTA_BAT -ErrorAction Stop }
        catch { Move-Item -LiteralPath $old -Destination $env:USTA_BAT -Force; throw }
        try { Set-Content -LiteralPath (Join-Path (Get-UstaDir 'logs') 'yangilik.txt') -Value @($info.notes) -Encoding UTF8 } catch {}
        Write-Log ('YANGILANDI -> ' + $info.version)
        Start-Process -FilePath $env:USTA_BAT -ArgumentList 'admin' -ErrorAction Stop
        exit 0
    } catch {
        Remove-Item -LiteralPath $new -Force -ErrorAction SilentlyContinue
        Write-Host ('  Yangilanmadi (' + $_.Exception.Message + '). Hozirgi versiya bilan davom etadi.') -ForegroundColor Yellow
        Write-Log ('YANGILANISH xato: ' + $_.Exception.Message)
        Start-Sleep -Seconds 2
    }
}
function Copy-Problem {
    $o = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    $l = @("USTA versiya $UstaVersion", ("Windows: {0} build {1} {2}" -f $o.Caption, $o.BuildNumber, $o.OSArchitecture), ('PowerShell: ' + $PSVersionTable.PSVersion), '--- oxirgi yozuvlar ---')
    $l += @(Get-Content -LiteralPath $LogFile -Encoding UTF8 -ErrorAction SilentlyContinue | Select-Object -Last 40)
    $f = Join-Path (Get-UstaDir 'logs') 'muammo.txt'
    Set-Content -LiteralPath $f -Value $l -Encoding UTF8
    $l | & clip.exe
    Write-Host "Nusxalandi. Chatga Ctrl+V bilan tashlang. Ichida papka va fayl nomlari bo'lishi mumkin - ko'rib chiqing." -ForegroundColor Green
    Write-Host "Fayl: $f"
}

$Groups = @(
    @{ T = 'TEZ YORDAM'; I = @(
            @('1', 'BIR TUGMADA XIZMAT: tekshirish, tozalash, soat, hisobot', 'avto', ''),
            @('2', 'Uydagi kompyuterga masofadan ulanish (akkauntsiz)', 'masofa', '')) },
    @{ T = 'TEKSHIRISH'; I = @(
            @('3', 'Qurilma va drayverlar (Wi-Fi, Bluetooth, LAN, ovoz, disk...)', 'diag', 'Modullar'),
            @('4', "Kompyuter pasporti (to'liq hisobot)", 'diag', 'Pasport'),
            @('5', 'Ekran, klaviatura, sichqoncha, kamera testi', 'test', '')) },
    @{ T = 'TUZATISH'; I = @(
            @('6', 'Internet va Wi-Fi', 'internet', ''),
            @('7', 'Printer', 'printer', ''),
            @('8', 'Soat, taskbar, ikonka, klaviatura tili', 'tezkor', ''),
            @('9', "Windows'ni tiklash (SFC, DISM, disk, xavfsiz rejim)", 'tiklash', ''),
            @('10', 'Quvvat, uyqu, batareya', 'quvvat', '')) },
    @{ T = 'TOZALASH'; I = @(
            @('11', 'Disk joyi, dasturlar, avtozagruzka', 'tozalash', ''),
            @('12', 'Eski kompyuterni tezlashtirish', 'tezlash', ''),
            @('13', 'Fleshka virusi (yorliq virusi)', 'fleshka', '')) },
    @{ T = 'FAYLLAR'; I = @(
            @('14', "Saralash, arxivlash, bo'laklash, ko'chirish, takrorlar", 'fayllar', ''),
            @('15', 'Windows almashtirishdan oldin zaxira, drayverlar', 'zaxira', '')) },
    @{ T = 'DASTURLAR'; I = @(
            @('16', "Yangi kompyuterga dasturlar o'rnatish", 'yangi-pc', ''),
            @('17', 'Portativ dasturlar (KVRT, Ventoy, Rufus...)', 'dasturlar', ''),
            @('18', 'Shaxsiy vositalarim', 'shaxsiy', ''),
            @('19', 'Fleshkani himoyalash', 'himoya', '')) }
)

Write-Log ('USTA v{0} ochildi. Admin: {1}' -f $UstaVersion, (Test-Admin))
$latest = $null
if ($UstaVersion -gt 0 -and -not $env:USTA_NOUPDATE) {
    Write-Host '  Yangilanish tekshirilmoqda...' -ForegroundColor DarkGray
    $latest = Get-LatestInfo 3000
    if ($latest -and [int]$latest.version -gt $UstaVersion) { Update-Usta $latest }
}
$noteFile = Join-Path (Get-UstaDir 'logs') 'yangilik.txt'
if (Test-Path -LiteralPath $noteFile) {
    Header "NIMA YANGI (versiya $UstaVersion)"
    Get-Content -LiteralPath $noteFile -Encoding UTF8 | ForEach-Object { Write-Host "  - $_" }
    Remove-Item -LiteralPath $noteFile -Force -ErrorAction SilentlyContinue
    Pause-Enter
}
$osName = [string](Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue).Caption

while ($true) {
    try { Clear-Host } catch {}
    $adm = if (Test-Admin) { 'admin' } else { 'ADMIN EMAS' }
    Write-Host ''
    Write-Host '  USTA - kompyuter yordamchisi' -ForegroundColor Cyan
    Write-Host ("  {0} | {1} | {2} | versiya {3}" -f $env:COMPUTERNAME, $osName, $adm, $UstaVersion) -ForegroundColor DarkGray
    foreach ($g in $Groups) {
        Write-Host ('  ' + $g.T) -ForegroundColor Yellow
        foreach ($i in $g.I) { Write-Host ('   {0,2}. {1}' -f $i[0], $i[1]) }
    }
    Write-Host "  BOSHQA" -ForegroundColor Yellow
    Write-Host "   20. Hisobotlar papkasi    21. Muammoni nusxalash    22. Yangilanishni tekshirish"
    Write-Host '    0. Chiqish'
    $c = ([string](Read-Host '  Raqamni yozing')).Trim()
    if ($c -eq '0') { break }
    if ($c -eq '20') { Open-Path (Get-UstaDir 'reports'); continue }
    if ($c -eq '21') { Copy-Problem; Pause-Enter; continue }
    if ($c -eq '22') {
        $latest = Get-LatestInfo 15000
        if (-not $latest) { Write-Host "Tekshirib bo'lmadi (internet yoki GitHub ochilmadi)." -ForegroundColor Yellow }
        elseif ([int]$latest.version -gt $UstaVersion) { Update-Usta $latest }
        else { Write-Host "Sizda eng yangi versiya ($UstaVersion)." -ForegroundColor Green }
        Pause-Enter; continue
    }
    $it = $null
    foreach ($g in $Groups) { foreach ($i in $g.I) { if ($i[0] -eq $c) { $it = $i } } }
    if (-not $it) { continue }
    Write-Host ('  -> ' + $it[1]) -ForegroundColor Green
    Write-Log ('MENYU {0}: {1}' -f $it[0], $it[1])
    $env:USTA_MOD = $it[2]; $env:USTA_ARG = $it[3]
    & (Join-Path $PSHOME 'powershell.exe') -NoProfile -ExecutionPolicy Bypass -Command $env:USTA_BOOT
    if ($LASTEXITCODE -ne 0) { Write-Log ('Bolim xato kodi: ' + $LASTEXITCODE); Write-Host "Bo'lim xato bilan yopildi. 21-band bilan muammoni nusxalab yuboring." -ForegroundColor Red; Pause-Enter }
}
Write-Log 'USTA yopildi'
exit 0
