# yangi-pc.ps1 - Yangi yoki begona (o'qish/do'st) kompyuterda tez sozlash.
# winget bilan dastur o'rnatish/yangilash, WinUtil, ko'rinish sozlamalari, iz tozalash.

function Has-Winget {
    return [bool](Get-Command winget.exe -ErrorAction SilentlyContinue)
}

function Ensure-Winget {
    if (Has-Winget) { return $true }
    Write-Host "winget (App Installer) topilmadi." -ForegroundColor Yellow
    Write-Host "Eski Windows 10 larda bo'lmasligi mumkin. Microsoft Store 'App Installer' sahifasi ochiladi."
    if (Ask-YesNo "Store ochaymi?") { Start-Process 'ms-windows-store://pdp/?productid=9NBLGGH4NNS1' }
    return $false
}

# winget ID | ko'rinadigan nom | toifa
$Apps = @(
    @('7zip.7zip', '7-Zip (arxiv)', 'Asosiy'),
    @('Google.Chrome', 'Google Chrome', 'Asosiy'),
    @('Mozilla.Firefox', 'Firefox', 'Asosiy'),
    @('VideoLAN.VLC', 'VLC pleyer', 'Asosiy'),
    @('Notepad++.Notepad++', 'Notepad++', 'Asosiy'),
    @('Telegram.TelegramDesktop', 'Telegram', 'Asosiy'),
    @('Microsoft.PowerToys', 'PowerToys', 'Asosiy'),
    @('RustDesk.RustDesk', 'RustDesk (masofaviy)', 'Masofaviy'),
    @('AnyDeskSoftwareGmbH.AnyDesk', 'AnyDesk', 'Masofaviy'),
    @('Git.Git', 'Git', 'Dasturchi'),
    @('Microsoft.VisualStudioCode', 'VS Code', 'Dasturchi'),
    @('Python.Python.3.12', 'Python 3.12', 'Dasturchi'),
    @('OpenJS.NodeJS.LTS', 'Node.js LTS', 'Dasturchi'),
    @('Microsoft.PowerShell', 'PowerShell 7', 'Dasturchi'),
    @('Microsoft.WindowsTerminal', 'Windows Terminal', 'Dasturchi'),
    @('Oracle.JDK.21', 'Java JDK 21', 'Dasturchi'),
    @('Adobe.Acrobat.Reader.64-bit', 'Acrobat Reader (PDF)', 'Ofis'),
    @('qBittorrent.qBittorrent', 'qBittorrent', 'Qulaylik')
)

function Install-Apps {
    if (-not (Ensure-Winget)) { return }
    Header 'winget bilan dastur o''rnatish'
    $cat = ''
    for ($i = 0; $i -lt $Apps.Count; $i++) {
        if ($Apps[$i][2] -ne $cat) { $cat = $Apps[$i][2]; Write-Host ''; Write-Host (" --- $cat ---") -ForegroundColor DarkCyan }
        Write-Host ('{0,3}. {1,-26} ({2})' -f ($i + 1), $Apps[$i][1], $Apps[$i][0])
    }
    Write-Host ''
    $in = Read-Host 'Raqamlar (1,3,5-7; 999 = hammasi), Enter = orqaga'
    if (-not $in) { return }
    $sel = Parse-Selection $in $Apps.Count
    if ($sel.Count -eq 0) { return }
    $ok = 0; $bad = @()
    foreach ($n in $sel) {
        $a = $Apps[$n - 1]
        Write-Host ''
        Write-Host (">> {0}" -f $a[1]) -ForegroundColor Cyan
        & winget install --id $a[0] -e --accept-source-agreements --accept-package-agreements --disable-interactivity
        if ($LASTEXITCODE -eq 0) { $ok++; Write-Log "WINGET o'rnatildi: $($a[0])" }
        else { $bad += $a[1]; Write-Host ("  '{0}' o'rnatilmadi (kod {1})" -f $a[1], $LASTEXITCODE) -ForegroundColor Yellow; Write-Log "WINGET xato: $($a[0]) kod $LASTEXITCODE" }
    }
    Write-Host ''
    Write-Host ("Tayyor. O'rnatildi: {0}." -f $ok) -ForegroundColor Green
    if ($bad.Count -gt 0) { Write-Host ("O'rnatilmaganlar: " + ($bad -join ', ')) -ForegroundColor Yellow }
}

function Upgrade-All {
    if (-not (Ensure-Winget)) { return }
    Header 'Hamma dasturlarni yangilash (winget upgrade --all)'
    Write-Host 'Biroz vaqt oladi. Ba''zi dasturlar o''z oynasini ochishi mumkin.'
    if (-not (Ask-YesNo 'Boshlaymizmi?')) { return }
    & winget upgrade --all --include-unknown --accept-source-agreements --accept-package-agreements --disable-interactivity
    Write-Log 'WINGET upgrade --all'
    Write-Host 'Tugadi.' -ForegroundColor Green
}

function Run-Remote([string]$name, [string]$url) {
    Header $name
    Write-Host "Manba: $url"
    Write-Host "Internetdan skript yuklab, shu yerda ishga tushiriladi."
    if (-not (Ask-YesNo 'Davom etamizmi?')) { return }
    if (-not (Test-Connection -ComputerName 1.1.1.1 -Count 1 -Quiet -ErrorAction SilentlyContinue)) {
        Write-Host 'Internet yo''q.' -ForegroundColor Red; return
    }
    Write-Log "REMOTE run: $url"
    try {
        $code = (Invoke-WebRequest -Uri $url -UseBasicParsing -ErrorAction Stop).Content
        $sb = [scriptblock]::Create($code)
        & $sb
    } catch { Write-Host ('Xato: ' + $_.Exception.Message) -ForegroundColor Red }
}

function Export-AppList {
    if (-not (Ensure-Winget)) { return }
    Header 'Dastur ro''yxatini saqlash (eski PC da)'
    $dst = Join-Path (Get-UstaDir 'backup') $PcTag
    New-Item -ItemType Directory -Path $dst -Force | Out-Null
    $f = Join-Path $dst 'winget-apps.json'
    & winget export -o "$f" --accept-source-agreements --disable-interactivity
    if (Test-Path -LiteralPath $f) {
        Show-Result $true "Saqlandi: $f" ''
        Write-Host "Yangi PC da shu ro'yxatni 9-band bilan bir bosishda qayta o'rnatasiz." -ForegroundColor DarkGray
        Write-Log "WINGET export -> $f"
    } else { Show-Result $false '' 'winget export ishlamadi' }
}

function Import-AppList {
    if (-not (Ensure-Winget)) { return }
    Header 'Saqlangan ro''yxatdan dasturlarni o''rnatish (yangi PC da)'
    $root = Join-Path $UstaRoot 'backup'
    $files = @(Get-ChildItem -LiteralPath $root -Recurse -Filter 'winget-apps.json' -File -ErrorAction SilentlyContinue)
    if ($files.Count -eq 0) { Write-Host "backup ichida winget-apps.json topilmadi. Avval eski PC da 8-bandni bajaring." -ForegroundColor Yellow; return }
    for ($i = 0; $i -lt $files.Count; $i++) { Write-Host ('{0,3}. {1}' -f ($i + 1), $files[$i].FullName.Substring($root.Length)) }
    $s = Parse-Selection (Read-Host 'Qaysi ro''yxat? (Enter = bekor)') $files.Count
    if ($s.Count -eq 0) { return }
    Write-Host "Microsoft Store ilovalari o'tkazib yuboriladi (faqat oddiy dasturlar)."
    & winget import -i "$($files[$s[0] - 1].FullName)" --accept-source-agreements --accept-package-agreements --ignore-unavailable --ignore-versions --disable-interactivity
    Write-Log "WINGET import <- $($files[$s[0] - 1].FullName)"
    Write-Host 'Tugadi.' -ForegroundColor Green
}

function Toggle-Theme {
    $k = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    if (-not (Test-Path $k)) { New-Item -Path $k -Force | Out-Null }
    $cur = (Get-ItemProperty -Path $k -ErrorAction SilentlyContinue).AppsUseLightTheme
    $dark = ($cur -ne 0)  # hozir yorug' bo'lsa -> dark qilamiz
    $val = if ($dark) { 0 } else { 1 }
    Set-ItemProperty -Path $k -Name AppsUseLightTheme -Value $val -Type DWord
    Set-ItemProperty -Path $k -Name SystemUsesLightTheme -Value $val -Type DWord
    Show-Result $true ("Rejim: " + $(if ($dark) { "QORONG'I (dark)" } else { 'YORUG (light)' })) ''
}

function Enable-Clipboard {
    $k = 'HKCU:\Software\Microsoft\Clipboard'
    if (-not (Test-Path $k)) { New-Item -Path $k -Force | Out-Null }
    Set-ItemProperty -Path $k -Name EnableClipboardHistory -Value 1 -Type DWord
    Show-Result $true "Clipboard tarixi yoqildi. Win+V bilan oxirgi nusxalarni ko'rasiz" ''
}

function Make-GodMode {
    $d = [Environment]::GetFolderPath('Desktop')
    $g = Join-Path $d 'Sozlamalar.{ED7BA470-8E54-465E-825C-99712043E01C}'
    if (Test-Path -LiteralPath $g) { Write-Host 'Allaqachon bor (Sozlamalar).' -ForegroundColor Yellow; return }
    try { New-Item -ItemType Directory -Path $g -ErrorAction Stop | Out-Null; Show-Result $true "Desktopda 'Sozlamalar' papkasi: barcha Control Panel sozlamalari bir joyda" '' }
    catch { Show-Result $false '' $_.Exception.Message }
}

function No-Trace {
    Header "Iz qoldirmaslik (begona PC da o'z izingizni tozalash)"
    Write-Host "Faqat HOZIRGI foydalanuvchi ($env:USERNAME) izlari tozalanadi:"
    Write-Host "  - Oxirgi ochilgan fayllar (Recent, jump list)"
    Write-Host "  - Explorer manzil tarixi va Run (Win+R) tarixi"
    Write-Host "  - Sizning TEMP papkangiz, clipboard"
    Write-Host "Egasining fayllari va dasturlariga tegilmaydi." -ForegroundColor DarkGray
    if (-not (Ask-YesNo 'Tozalaymizmi?')) { return }

    $paths = @(
        (Join-Path $env:APPDATA 'Microsoft\Windows\Recent'),
        (Join-Path $env:APPDATA 'Microsoft\Windows\Recent\AutomaticDestinations'),
        (Join-Path $env:APPDATA 'Microsoft\Windows\Recent\CustomDestinations'),
        $env:TEMP
    )
    foreach ($p in $paths) {
        if (Test-Path -LiteralPath $p) { Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue }
    }
    foreach ($rk in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\RunMRU', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\TypedPaths', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\WordWheelQuery')) {
        if (Test-Path $rk) { Remove-Item -Path $rk -Recurse -Force -ErrorAction SilentlyContinue }
    }
    & cmd.exe /c "echo.| clip" 2>$null
    Show-Result $true "Izlar tozalandi. To'liq yangilanishi uchun chiqib-kirsangiz yaxshi." ''
    Write-Host "Brauzer tarixi uchun: brauzerda Ctrl+Shift+Del, yoki inkognito oynadan foydalaning." -ForegroundColor DarkGray
    Write-Log 'NO-TRACE bajarildi'
}

while ($true) {
    Header 'YANGI / BEGONA PC'
    Write-Host '  1. Kerakli dasturlarni o''rnatish (winget: Chrome, 7-Zip, VLC, Telegram...)'
    Write-Host '  2. O''rnatilgan hamma dasturni yangilash (winget upgrade --all)'
    Write-Host '  3. Chris Titus WinUtil (debloat, tweak, dastur o''rnatish) - internetdan'
    Write-Host "  4. Qorong'i / yorug' rejim almashtirish"
    Write-Host '  5. Clipboard tarixini yoqish (Win+V)'
    Write-Host "  6. Desktopga 'Sozlamalar' (GodMode) papkasi"
    Write-Host "  7. Iz qoldirmaslik: begona PC da o'z izingizni tozalash"
    Write-Host '  8. Dastur ro''yxatini saqlash (eski PC da)'
    Write-Host '  9. Saqlangan ro''yxatdan o''rnatish (yangi PC da)'
    Write-Host '  0. Orqaga'
    $c = Read-Host 'Tanlang'
    switch ($c) {
        '1' { Install-Apps }
        '2' { Upgrade-All }
        '3' { Run-Remote 'Chris Titus WinUtil' 'https://christitus.com/win' }
        '4' { Toggle-Theme }
        '5' { Enable-Clipboard }
        '6' { Make-GodMode }
        '7' { No-Trace }
        '8' { Export-AppList }
        '9' { Import-AppList }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
