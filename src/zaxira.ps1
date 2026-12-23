# zaxira.ps1 - Windows qayta o'rnatishdan oldin: fayllar, drayverlar, Wi-Fi, dasturlar ro'yxati, kalit.

function Pick-Target {
    Write-Host ''
    Write-Host 'Qayerga saqlaymiz?' -ForegroundColor Cyan
    $disks = @(Get-CimInstance Win32_LogicalDisk -ErrorAction SilentlyContinue | Where-Object { $_.DriveType -in 2, 3 -and $_.Size })
    $ustaDrive = Get-UstaDrive
    for ($i = 0; $i -lt $disks.Count; $i++) {
        $d = $disks[$i]
        $tag = ''
        if ($d.DeviceID -eq $env:SystemDrive) { $tag = '<- Windows diski (tavsiya etilmaydi)' }
        elseif ($d.DeviceID -eq $ustaDrive) { $tag = '<- USTA fleshka' }
        Write-Host ('{0,3}. {1}  {2,-18} bo''sh {3,10} / {4,10}  {5}' -f ($i + 1), $d.DeviceID, (Cut $d.VolumeName 18), (Fmt-Size $d.FreeSpace), (Fmt-Size $d.Size), $tag)
    }
    $in = Read-Host 'Disk raqami (Enter = bekor)'
    if (-not $in) { return $null }
    $s = Parse-Selection $in $disks.Count
    if ($s.Count -eq 0) { return $null }
    $d = $disks[$s[0] - 1]
    if ($d.DeviceID -eq $env:SystemDrive -and -not (Ask-YesNo 'Windows qayta o''rnatilsa C: dagi zaxira ham yo''qolishi mumkin. Baribir?')) { return $null }
    $dir = Join-Path ($d.DeviceID + '\') ('USTA_backup\' + $PcTag + '_' + (Get-Date -Format 'yyyyMMdd'))
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return $dir
}

function Get-FolderSize([string]$p) {
    $s = (Get-ChildItem -LiteralPath $p -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
    if (-not $s) { return 0 }
    return [double]$s
}

function Backup-UserFiles {
    Header 'Foydalanuvchi fayllarini zaxiralash'
    $users = @(Get-ChildItem -LiteralPath "$env:SystemDrive\Users" -Directory -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -notin @('Public', 'Default', 'Default User', 'All Users', 'defaultuser0', 'WDAGUtilityAccount') -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) })
    for ($i = 0; $i -lt $users.Count; $i++) { Write-Host ('{0,3}. {1}{2}' -f ($i + 1), $users[$i].Name, $(if ($users[$i].Name -eq $env:USERNAME) { '  <- hozirgi' } else { '' })) }
    $in = Read-Host 'Foydalanuvchi raqami'
    $s = Parse-Selection $in $users.Count
    if ($s.Count -eq 0) { return }
    $u = $users[$s[0] - 1]

    $names = @('Desktop', 'Documents', 'Downloads', 'Pictures', 'Videos', 'Music')
    $src = @()
    foreach ($n in $names) {
        $paths = @()
        if ($u.Name -eq $env:USERNAME) {
            $kf = switch ($n) { 'Desktop' { 'Desktop' } 'Documents' { 'MyDocuments' } 'Pictures' { 'MyPictures' } 'Videos' { 'MyVideos' } 'Music' { 'MyMusic' } default { '' } }
            if ($kf) { $paths += [Environment]::GetFolderPath($kf) }
        }
        $paths += (Join-Path $u.FullName $n)
        $paths += (Join-Path $u.FullName ("OneDrive\$n"))
        foreach ($p in ($paths | Select-Object -Unique)) {
            if ($p -and (Test-Path -LiteralPath $p) -and -not ($src | Where-Object { $_.Path -eq $p })) { $src += [pscustomobject]@{ Name = $n; Path = $p; Size = 0 } }
        }
    }
    $bm = @(
        @('Chrome_xatchoplar', (Join-Path $u.FullName 'AppData\Local\Google\Chrome\User Data\Default\Bookmarks')),
        @('Edge_xatchoplar', (Join-Path $u.FullName 'AppData\Local\Microsoft\Edge\User Data\Default\Bookmarks'))
    )
    Write-Host 'Hajm hisoblanmoqda...'
    $total = 0
    for ($i = 0; $i -lt $src.Count; $i++) {
        $src[$i].Size = Get-FolderSize $src[$i].Path
        $total += $src[$i].Size
        Write-Host ('{0,3}. {1,-10} {2,10}  {3}' -f ($i + 1), $src[$i].Name, (Fmt-Size $src[$i].Size), $src[$i].Path)
    }
    Write-Host ("Jami: {0}   (+ brauzer xatchoplari)" -f (Fmt-Size $total)) -ForegroundColor Cyan
    $in = Read-Host 'Qaysilarini? (999 = hammasi, yoki 1,2,4)'
    $sel = Parse-Selection $in $src.Count
    if ($sel.Count -eq 0) { return }
    $need = 0; foreach ($n in $sel) { $need += $src[$n - 1].Size }

    $dst = Pick-Target
    if (-not $dst) { return }
    $free = [double](Get-PSDrive -Name ($dst.Substring(0, 1)) -ErrorAction SilentlyContinue).Free
    if ($free -and $need -gt $free) { Write-Host ("Joy yetmaydi: kerak {0}, bor {1}" -f (Fmt-Size $need), (Fmt-Size $free)) -ForegroundColor Red; return }
    $dst = Join-Path $dst $u.Name
    $log = Join-Path $dst 'robocopy_log.txt'
    New-Item -ItemType Directory -Path $dst -Force | Out-Null
    Write-Log "BACKUP $($u.Name) -> $dst ($(Fmt-Size $need))"
    $bad = 0
    foreach ($n in $sel) {
        $x = $src[$n - 1]
        $leaf = $x.Name; if ($x.Path -match 'OneDrive') { $leaf = 'OneDrive_' + $x.Name }
        $to = Join-Path $dst $leaf
        Write-Host ''
        Write-Host (">> {0} -> {1}" -f $x.Path, $to) -ForegroundColor Cyan
        $code = Invoke-Tool "$env:SystemRoot\System32\robocopy.exe" ("`"{0}`" `"{1}`" /E /R:1 /W:1 /XJ /MT:8 /NP /NDL /XF desktop.ini /TEE /LOG+:`"{2}`"" -f $x.Path, $to, $log)
        if ($code -ge 8) { $bad++; Write-Host "  Ba'zi fayllar nusxalanmadi (kod $code) - logga qarang." -ForegroundColor Yellow }
    }
    foreach ($b in $bm) {
        if (Test-Path -LiteralPath $b[1]) { Copy-Item -LiteralPath $b[1] -Destination (Join-Path $dst ($b[0] + '.json')) -Force -ErrorAction SilentlyContinue }
    }
    Show-Result ($bad -eq 0) "Zaxira tayyor: $dst" "Zaxira tugadi, lekin xatolar bor: $log"
    Open-Path $dst
}

function Export-Drivers {
    if (-not (Require-Admin)) { return }
    Header 'Drayverlarni eksport qilish'
    Write-Host "Shu kompyuterning hamma uchinchi tomon drayverlari papkaga saqlanadi."
    Write-Host "Windows qayta o'rnatilgach: bosh menyu 15-band, keyin 3 (yoki 3-band) bilan bir bosishda o'rnatiladi."
    $def = Join-Path (Get-UstaDir 'drivers') $PcTag
    Write-Host "Standart joy: $def"
    $dst = $def
    if (-not (Ask-YesNo 'Shu joyga saqlaymi? (0 = boshqa disk tanlash)')) { $t = Pick-Target; if (-not $t) { return }; $dst = Join-Path $t 'drivers' }
    New-Item -ItemType Directory -Path $dst -Force | Out-Null
    $code = Invoke-Tool "$env:SystemRoot\System32\Dism.exe" ("/Online /Export-Driver /Destination:`"{0}`"" -f $dst)
    $n = @(Get-ChildItem -LiteralPath $dst -Recurse -Filter *.inf -ErrorAction SilentlyContinue).Count
    Show-Result ($code -eq 0) ("{0} ta drayver saqlandi ({1}): {2}" -f $n, (Fmt-Size (Get-FolderSize $dst)), $dst) "DISM xato kodi $code"
}

function Install-Drivers {
    if (-not (Require-Admin)) { return }
    Header 'Papkadan drayver o''rnatish'
    $root = Join-Path $UstaRoot 'drivers'
    $cands = @()
    if (Test-Path -LiteralPath $root) { $cands = @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue) }
    for ($i = 0; $i -lt $cands.Count; $i++) { Write-Host ('{0,3}. {1}' -f ($i + 1), $cands[$i].Name) }
    Write-Host '  yoki papka yo''lini to''liq yozing (masalan D:\Drivers)'
    $in = Read-Host 'Tanlang'
    if (-not $in) { return }
    $dir = $null
    if ($in -match '^\d+$') { $s = Parse-Selection $in $cands.Count; if ($s.Count) { $dir = $cands[$s[0] - 1].FullName } }
    elseif (Test-Path -LiteralPath $in) { $dir = $in }
    if (-not $dir) { Write-Host 'Papka topilmadi.' -ForegroundColor Red; return }
    $n = @(Get-ChildItem -LiteralPath $dir -Recurse -Filter *.inf -ErrorAction SilentlyContinue).Count
    Write-Host "$n ta .inf topildi. Faqat shu kompyuterga mos keladiganlari o'rnatiladi."
    if (-not (Ask-YesNo 'Boshlaymizmi?')) { return }
    Install-DriverDir $dir
    Write-Log "DRIVERS install from $dir"
    Write-Host "Tugadi. Qurilmalar tekshiruvini (3-band) qayta ishga tushirib natijani ko'ring." -ForegroundColor Cyan
}

function Export-Wifi {
    Header 'Wi-Fi profillarini (parollari bilan) saqlash'
    Write-Host 'DIQQAT: fayllarda parollar ochiq yoziladi. Fleshkani begona qo''lga bermang.' -ForegroundColor Yellow
    if (-not (Ask-YesNo 'Davom etamizmi?')) { return }
    $dst = Join-Path (Get-UstaDir 'backup') ($PcTag + '\wifi')
    New-Item -ItemType Directory -Path $dst -Force | Out-Null
    & netsh wlan export profile key=clear folder="$dst" | Out-Null
    $n = @(Get-ChildItem -LiteralPath $dst -Filter *.xml -ErrorAction SilentlyContinue).Count
    Show-Result ($n -gt 0) "$n ta profil saqlandi: $dst" "Profil topilmadi (Wi-Fi yo'q yoki saqlangan tarmoq yo'q)"
}

function Import-Wifi {
    Header 'Wi-Fi profillarini tiklash'
    $root = Join-Path $UstaRoot 'backup'
    $dirs = @(Get-ChildItem -LiteralPath $root -Recurse -Directory -Filter wifi -ErrorAction SilentlyContinue)
    if ($dirs.Count -eq 0) { Write-Host 'backup\*\wifi papkasi topilmadi.' -ForegroundColor Yellow; return }
    for ($i = 0; $i -lt $dirs.Count; $i++) { Write-Host ('{0,3}. {1}' -f ($i + 1), $dirs[$i].FullName.Substring($root.Length)) }
    $s = Parse-Selection (Read-Host 'Tanlang') $dirs.Count
    if ($s.Count -eq 0) { return }
    foreach ($f in @(Get-ChildItem -LiteralPath $dirs[$s[0] - 1].FullName -Filter *.xml)) {
        & netsh wlan add profile filename="$($f.FullName)" user=all | Out-Host
    }
}

function Save-ProgramList {
    $dst = Join-Path (Get-UstaDir 'backup') $PcTag
    New-Item -ItemType Directory -Path $dst -Force | Out-Null
    $f = Join-Path $dst ('dasturlar_' + (Get-Date -Format 'yyyyMMdd') + '.txt')
    $paths = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*')
    $list = foreach ($p in $paths) { Get-ItemProperty -Path $p -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -and -not $_.SystemComponent -and -not $_.ParentKeyName } }
    $lines = @($list | Sort-Object DisplayName -Unique | ForEach-Object { '{0} | {1} | {2}' -f $_.DisplayName, $_.DisplayVersion, $_.Publisher })
    Set-Content -LiteralPath $f -Value $lines -Encoding UTF8
    Show-Result $true ("{0} ta dastur ro'yxati: {1}" -f $lines.Count, $f) ''
    Open-Path $f
}

function Show-ProductKey {
    Header 'Windows litsenziya kaliti'
    try {
        $k = (Get-CimInstance SoftwareLicensingService -ErrorAction Stop).OA3xOriginalProductKey
        if ($k) {
            Write-Host "BIOS ga yozilgan (OEM) kalit: $k" -ForegroundColor Green
            Write-Host "Windows qayta o'rnatilsa odatda o'zi faollashadi; kerak bo'lsa shu kalitni kiriting." -ForegroundColor DarkGray
        } else { Write-Host "BIOS da kalit yo'q. Raqamli litsenziya bo'lsa Microsoft akkauntga bog'langan bo'ladi." -ForegroundColor Yellow }
    } catch { Write-Host "O'qib bo'lmadi: $($_.Exception.Message)" -ForegroundColor Red }
}

while ($true) {
    Header 'ZAXIRA VA DRAYVERLAR'
    Write-Host '  1. Foydalanuvchi fayllarini zaxiralash (Desktop, Documents, Downloads, rasmlar...)'
    Write-Host '  2. Drayverlarni eksport qilish (qayta o''rnatishdan OLDIN)'
    Write-Host '  3. Papkadan drayver o''rnatish (qayta o''rnatishdan KEYIN)'
    Write-Host '  4. Wi-Fi profillarini saqlash'
    Write-Host '  5. Wi-Fi profillarini tiklash'
    Write-Host "  6. O'rnatilgan dasturlar ro'yxatini saqlash"
    Write-Host '  7. Windows litsenziya kalitini ko''rish (BIOS/OEM)'
    Write-Host '  0. Orqaga'
    $c = Read-Host 'Tanlang'
    switch ($c) {
        '1' { Backup-UserFiles }
        '2' { Export-Drivers }
        '3' { Install-Drivers }
        '4' { Export-Wifi }
        '5' { Import-Wifi }
        '6' { Save-ProgramList }
        '7' { Show-ProductKey }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
