# dasturlar.ps1 - tools\portable ichidagi dasturlarni ishga tushirish va rasmiy manbalardan yuklab olish.
$ProgressPreference = 'SilentlyContinue'

$Portable = Get-UstaDir 'tools\portable'
if (-not (Test-Path -LiteralPath $Portable)) { New-Item -ItemType Directory -Path $Portable -Force | Out-Null }

# Type: gh = GitHub oxirgi relizi (Asset regex), url = to'g'ridan-to'g'ri havola, page = rasmiy sahifani ochish.
$Catalog = @(
    [pscustomobject]@{ Name = 'Ventoy'; Dir = 'Ventoy'; Type = 'gh'; Src = 'ventoy/Ventoy'; Asset = 'windows\.zip$'; Exe = 'Ventoy2Disk.exe'; Page = 'https://www.ventoy.net/en/download.html'; Desc = 'fleshkani bir nechta ISO bilan yuklanadigan qilish' }
    [pscustomobject]@{ Name = 'Rufus'; Dir = 'Rufus'; Type = 'gh'; Src = 'pbatard/rufus'; Asset = '^rufus-[\d.]+p\.exe$'; Exe = 'rufus*.exe'; Page = 'https://rufus.ie/'; Desc = 'bitta ISO dan yuklanadigan fleshka' }
    [pscustomobject]@{ Name = 'RustDesk'; Dir = 'RustDesk'; Type = 'gh'; Src = 'rustdesk/rustdesk'; Asset = $(if ($Is64 -and (Get-WinBuild) -ge 10240) { '^rustdesk-[\d.\-]+-x86_64\.exe$' } else { '^rustdesk-[\d.\-]+-x86-sciter\.exe$' }); Exe = 'rustdesk*.exe'; Page = 'https://rustdesk.com/'; Desc = 'masofadan yordam (bepul, ochiq kod)' }
    [pscustomobject]@{ Name = 'Notepad++'; Dir = 'NotepadPP'; Type = 'gh'; Src = 'notepad-plus-plus/notepad-plus-plus'; Asset = 'portable\.x64\.zip$'; Exe = 'notepad++.exe'; Page = 'https://notepad-plus-plus.org/downloads/'; Desc = 'matn/kod muharriri' }
    [pscustomobject]@{ Name = 'LibreHardwareMonitor'; Dir = 'LibreHardwareMonitor'; Type = 'gh'; Src = 'LibreHardwareMonitor/LibreHardwareMonitor'; Asset = 'net472.*\.zip$|^LibreHardwareMonitor[^/]*\.zip$'; Exe = 'LibreHardwareMonitor.exe'; Page = 'https://github.com/LibreHardwareMonitor/LibreHardwareMonitor/releases'; Desc = 'temperatura, kuchlanish, ventilyator' }
    [pscustomobject]@{ Name = 'Autoruns (Sysinternals)'; Dir = 'Autoruns'; Type = 'url'; Src = 'https://download.sysinternals.com/files/Autoruns.zip'; Asset = ''; Exe = $(if ($Is64) { 'Autoruns64.exe' } else { 'Autoruns.exe' }); Page = 'https://learn.microsoft.com/sysinternals/downloads/autoruns'; Desc = 'hamma avtozapusk joylari (virus izlari)' }
    [pscustomobject]@{ Name = 'Process Explorer (Sysinternals)'; Dir = 'ProcessExplorer'; Type = 'url'; Src = 'https://download.sysinternals.com/files/ProcessExplorer.zip'; Asset = ''; Exe = $(if ($Is64) { 'procexp64.exe' } else { 'procexp.exe' }); Page = 'https://learn.microsoft.com/sysinternals/downloads/process-explorer'; Desc = 'kuchli Task Manager' }
    [pscustomobject]@{ Name = 'Kaspersky Virus Removal Tool'; Dir = 'KVRT'; Type = 'url'; Src = 'https://devbuilds.s.kaspersky-labs.com/devbuilds/KVRT/latest/full/KVRT.exe'; Asset = ''; Exe = 'KVRT.exe'; Page = 'https://www.kaspersky.com/downloads/free-virus-removal-tool'; Desc = "o'rnatmasdan virus tekshirish (~150 MB, bazasi tez eskiradi - har oy yangilang)" }
    [pscustomobject]@{ Name = '7-Zip (o''rnatuvchi)'; Dir = '7-Zip'; Type = 'gh'; Src = 'ip7z/7zip'; Asset = $(if ($Is64) { '^7z\d+-x64\.exe$' } else { '^7z\d+\.exe$' }); Exe = '7z*.exe'; Page = 'https://www.7-zip.org/download.html'; Desc = 'arxivlar; jim o''rnatish: fayl /S' }
    [pscustomobject]@{ Name = 'CrystalDiskInfo'; Dir = 'CrystalDiskInfo'; Type = 'page'; Src = ''; Asset = ''; Exe = 'DiskInfo64.exe'; Page = 'https://crystalmark.info/en/software/crystaldiskinfo/'; Desc = 'disk sog''ligi (SMART). ZIP versiyasini oling' }
    [pscustomobject]@{ Name = 'HWiNFO'; Dir = 'HWiNFO'; Type = 'page'; Src = ''; Asset = ''; Exe = 'HWiNFO64.exe'; Page = 'https://www.hwinfo.com/download/'; Desc = 'to''liq apparat ma''lumoti. Portable versiyasini oling' }
    [pscustomobject]@{ Name = 'WizTree'; Dir = 'WizTree'; Type = 'page'; Src = ''; Asset = ''; Exe = 'WizTree64.exe'; Page = 'https://diskanalyzer.com/download'; Desc = 'diskni nima to''ldirganini ko''rsatadi. Portable ZIP' }
    [pscustomobject]@{ Name = 'Everything'; Dir = 'Everything'; Type = 'page'; Src = ''; Asset = ''; Exe = 'Everything*.exe'; Page = 'https://www.voidtools.com/downloads/'; Desc = 'faylni soniyada topish. Portable ZIP' }
    [pscustomobject]@{ Name = 'Snappy Driver Installer Origin'; Dir = 'SDIO'; Type = 'page'; Src = ''; Asset = ''; Exe = 'SDIO_x64*.exe'; Page = 'https://www.glenn.delahoy.com/snappy-driver-installer-origin/'; Desc = 'internetsiz drayver o''rnatish (drayver paketlari katta)' }
    [pscustomobject]@{ Name = 'Windows 11 ISO'; Dir = ''; Type = 'page'; Src = ''; Asset = ''; Exe = ''; Page = 'https://www.microsoft.com/software-download/windows11'; Desc = 'iso papkasiga saqlang (Ventoy uchun)' }
    [pscustomobject]@{ Name = 'Windows 10 ISO'; Dir = ''; Type = 'page'; Src = ''; Asset = ''; Exe = ''; Page = 'https://www.microsoft.com/software-download/windows10'; Desc = 'iso papkasiga saqlang (Ventoy uchun)' }
)

function Find-Exe($item) {
    if (-not $item.Dir -or -not $item.Exe) { return $null }
    $d = Join-Path $Portable $item.Dir
    if (-not (Test-Path -LiteralPath $d)) { return $null }
    return (Get-ChildItem -LiteralPath $d -Recurse -Filter $item.Exe -File -ErrorAction SilentlyContinue | Sort-Object { $_.FullName.Length } | Select-Object -First 1)
}

function Get-Item-Download($item) {
    if ($item.Type -eq 'page') {
        Write-Host ("  {0}: rasmiy sahifa ochilmoqda. Yuklab olib, {1} papkasiga joylang." -f $item.Name, $(if ($item.Dir) { "tools\portable\$($item.Dir)" } else { 'iso' })) -ForegroundColor Cyan
        Open-Path $item.Page
        return
    }
    $dir = Join-Path $Portable $item.Dir
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    if ($item.Type -eq 'gh') {
        $tmp = Get-GitHubAsset $item.Src $item.Asset $dir
        if (-not $tmp) { Write-Host '  Rasmiy sahifa ochiladi.' -ForegroundColor Yellow; Open-Path $item.Page; return }
    } else {
        $tmp = Join-Path $dir (Split-Path $item.Src -Leaf)
        Write-Host "  Yuklanmoqda: $($item.Src)"
        if (-not (Download-File $item.Src $tmp)) { Write-Host '  Yuklab bo''lmadi.' -ForegroundColor Red; return }
        $sg = $null
        if ($tmp -match '\.exe$') { $sg = Get-AuthenticodeSignature -LiteralPath $tmp; if ($sg.Status -ne 'Valid') { Remove-Item -LiteralPath $tmp -Force; Write-Host '  Raqamli imzo tasdiqlanmadi, fayl olib tashlandi.' -ForegroundColor Red; return } }
    }
    $fname = Split-Path $tmp -Leaf
    if ($fname -match '\.zip$') {
        try { Expand-Archive -LiteralPath $tmp -DestinationPath $dir -Force -ErrorAction Stop } catch { Write-Host ('  Ochib bo''lmadi: ' + $_.Exception.Message) -ForegroundColor Red; return }
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    }
    Write-Log "DOWNLOAD $($item.Name) -> $dir"
    Show-Result $true "$($item.Name) tayyor: $dir" ''
}

function Menu-Download {
    Header 'Rasmiy manbalardan yuklab olish (internet kerak)'
    for ($i = 0; $i -lt $Catalog.Count; $i++) {
        $x = $Catalog[$i]
        $have = if (Find-Exe $x) { '[bor] ' } else { '      ' }
        $how = switch ($x.Type) { 'gh' { 'avto' } 'url' { 'avto' } default { 'sahifa' } }
        Write-Host ('{0,3}. {1}{2,-32} {3,-6} {4}' -f ($i + 1), $have, (Cut $x.Name 32), $how, (Cut $x.Desc 50))
    }
    Write-Host ''
    Write-Host "'avto' = o'zi yuklab joylaydi, 'sahifa' = rasmiy sahifani ochadi (o'zingiz yuklaysiz)." -ForegroundColor DarkGray
    $in = Read-Host 'Raqamlar (1,3,6-8; 999 = hammasi), Enter = orqaga'
    if (-not $in) { return }
    foreach ($n in (Parse-Selection $in $Catalog.Count)) { Get-Item-Download $Catalog[$n - 1] }
}

function Menu-Run {
    Header 'Portativ dasturlarni ishga tushirish'
    $list = @()
    foreach ($x in $Catalog) { $e = Find-Exe $x; if ($e) { $list += [pscustomobject]@{ Name = $x.Name; Path = $e.FullName } } }
    $known = @($list | ForEach-Object { $_.Path })
    foreach ($e in @(Get-ChildItem -LiteralPath $Portable -Recurse -Filter *.exe -File -ErrorAction SilentlyContinue)) {
        $depth = ($e.FullName.Substring($Portable.Length).Trim('\') -split '\\').Count
        if ($depth -gt 3 -or $known -contains $e.FullName) { continue }
        if ($e.Name -match '(?i)unins|uninstall|setup|update|crash|helper|vcredist|elevate') { continue }
        if (@($list | Where-Object { $_.Path -like ((Split-Path $e.FullName -Parent) + '\*') }).Count -gt 0) { continue }
        $list += [pscustomobject]@{ Name = $e.BaseName; Path = $e.FullName }
    }
    if ($list.Count -eq 0) { Write-Host "tools\portable bo'sh. Avval 2-banddan yuklab oling yoki o'zingiz joylang."; return }
    for ($i = 0; $i -lt $list.Count; $i++) { Write-Host ('{0,3}. {1,-32} {2}' -f ($i + 1), (Cut $list[$i].Name 32), (Cut $list[$i].Path.Substring($Portable.Length) 50)) }
    $in = Read-Host 'Raqam (Enter = orqaga)'
    if (-not $in) { return }
    foreach ($n in (Parse-Selection $in $list.Count)) {
        $p = $list[$n - 1].Path
        try { Unblock-File -LiteralPath $p -ErrorAction SilentlyContinue; Start-Process -FilePath $p -WorkingDirectory (Split-Path $p -Parent) -ErrorAction Stop; Write-Log "RUN $p" }
        catch { Write-Host ('  Ishga tushmadi: ' + $_.Exception.Message) -ForegroundColor Red }
    }
}

while ($true) {
    Header 'PORTATIV DASTURLAR'
    Write-Host '  1. Ishga tushirish'
    Write-Host '  2. Yuklab olish / yangilash (rasmiy manbalardan)'
    Write-Host '  3. tools\portable papkasini ochish'
    Write-Host '  0. Orqaga'
    $c = Read-Host 'Tanlang'
    switch ($c) {
        '1' { Menu-Run }
        '2' { Menu-Download }
        '3' { Open-Path $Portable }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
