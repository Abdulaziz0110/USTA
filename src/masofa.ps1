# masofa - uydagi kompyuterga istalgan joydan ulanish. Dvigateli: RustDesk (ochiq kodli, akkauntsiz).
$PcList = Join-Path (Get-UstaDir 'backup') 'kompyuterlarim.txt'

function Get-RdInstalled {
    foreach ($p in @($env:ProgramFiles, $env:ProgramW6432, ${env:ProgramFiles(x86)})) {
        if ($p) { $e = Join-Path $p 'RustDesk\rustdesk.exe'; if (Test-Path -LiteralPath $e) { return $e } }
    }
    return $null
}
function Get-RdFile {
    # Windows 10/11 64-bit uchun oddiy, eski yoki 32-bit Windows uchun "sciter" varianti.
    $modern = ($Is64 -and (Get-WinBuild) -ge 10240)
    $rx = if ($modern) { '^rustdesk-[\d.\-]+-x86_64\.exe$' } else { '^rustdesk-[\d.\-]+-x86-sciter\.exe$' }
    $dir = Get-UstaDir 'tools\portable\RustDesk'
    $have = Get-ChildItem -LiteralPath $dir -Filter 'rustdesk*.exe' -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $rx } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($have) { return $have.FullName }
    Write-Host 'RustDesk rasmiy GitHub sahifasidan yuklanadi (~20-30 MB).'
    $f = Get-GitHubAsset 'rustdesk/rustdesk' $rx $dir
    if (-not $f) {
        Write-Host "Boshqa kompyuterda https://github.com/rustdesk/rustdesk/releases sahifasidan shu faylni oling:" -ForegroundColor Yellow
        Write-Host ('  ' + $(if ($modern) { 'rustdesk-...-x86_64.exe' } else { 'rustdesk-...-x86-sciter.exe' }))
        Write-Host "va shu papkaga qo'yib, qayta kiring: $dir"
    }
    return $f
}
function Run-Rd([string]$exe, [string]$argLine, [int]$sec) {
    $o = Join-Path $env:TEMP ('usta_rd_' + [guid]::NewGuid().ToString('N') + '.txt')
    try {
        $p = Start-Process -FilePath $exe -ArgumentList $argLine -RedirectStandardOutput $o -PassThru -WindowStyle Hidden -ErrorAction Stop
        if (-not $p.WaitForExit($sec * 1000)) { try { $p.Kill() } catch {} }
        return ([string](Get-Content -LiteralPath $o -Raw -ErrorAction SilentlyContinue)).Trim()
    } catch { Write-Log ('RUSTDESK xato: ' + $_.Exception.Message); return '' }
    finally { Remove-Item -LiteralPath $o -Force -ErrorAction SilentlyContinue }
}
function Get-RdId([string]$exe) {
    for ($i = 0; $i -lt 6; $i++) {
        $r = Run-Rd $exe '--get-id' 15
        if ($r -match '(\d{6,12})') { return $Matches[1] }
        Start-Sleep -Seconds 3
    }
    return ''
}
function New-Password {
    $abc = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789'
    $rng = New-Object Security.Cryptography.RNGCryptoServiceProvider; $b = New-Object byte[] 1; $s = ''
    while ($s.Length -lt 12) { $rng.GetBytes($b); if ($b[0] -lt 216) { $s += $abc[$b[0] % 54] } }
    return $s
}
function Set-RdPassword([string]$exe) {
    while ($true) {
        $p = ([string](Read-Host "Doimiy parol: kamida 10 ta harf va raqam (Enter = o'zi kuchli parol tuzadi)")).Trim()
        if (-not $p) { $p = New-Password; break }
        if ($p -match '^[A-Za-z0-9]{10,32}$' -and $p -match '[A-Za-z]' -and $p -match '\d') { break }
        Write-Host '  Faqat lotin harf va raqam, 10 tadan kam emas.' -ForegroundColor Yellow
    }
    $r = Run-Rd $exe "--password $p" 25
    if ($r -match 'Done') { Write-Host '  Parol saqlandi.' -ForegroundColor Green }
    else {
        Write-Host "  Parol saqlangani tasdiqlanmadi. RustDesk oynasini ochib, Security (Bezopasnost) bo'limida doimiy parolni o'zingiz qo'ying." -ForegroundColor Yellow
        Start-Process -FilePath $exe
    }
    return $p
}
function Read-Pcs {
    $l = @()
    foreach ($x in @(Get-Content -LiteralPath $PcList -Encoding UTF8 -ErrorAction SilentlyContinue)) { $q = $x -split '\|'; if ($q.Count -ge 2 -and $q[1] -match '^\d{6,12}$') { $l += [pscustomobject]@{ Name = $q[0]; Id = $q[1] } } }
    return $l
}
function Save-Pc([string]$name, [string]$id) {
    $l = @(Read-Pcs | Where-Object { $_.Id -ne $id })
    $l += [pscustomobject]@{ Name = ($name -replace '\|', ' '); Id = $id }
    Set-Content -LiteralPath $PcList -Value @($l | ForEach-Object { $_.Name + '|' + $_.Id }) -Encoding UTF8
}

function Setup-Host {
    if (-not (Require-Admin)) { return }
    Header 'SHU KOMPYUTERNI MASOFADAN OCHILADIGAN QILISH'
    Write-Host "ID va parolni bilgan odam bu kompyuterni to'liq boshqara oladi." -ForegroundColor Yellow
    if (-not (Ask-YesNo "Bu kompyuter sizniki (yoki egasi rozi)mi?")) { return }
    $exe = Get-RdInstalled
    if (-not $exe) {
        $f = Get-RdFile; if (-not $f) { return }
        Unblock-File -LiteralPath $f -ErrorAction SilentlyContinue
        Write-Host "O'rnatilmoqda, 1 daqiqagacha kuting..."
        try { Start-Process -FilePath $f -ArgumentList '--silent-install' -ErrorAction Stop } catch { Write-Host ('  ' + $_.Exception.Message) -ForegroundColor Red; return }
        for ($i = 0; $i -lt 45; $i++) {
            Start-Sleep -Seconds 2
            $exe = Get-RdInstalled
            $sv = Get-Service -Name RustDesk -ErrorAction SilentlyContinue
            if ($exe -and $sv -and $sv.Status -eq 'Running') { break }
        }
        if (-not $exe) { Write-Host "O'rnatilmadi. Antivirus to'sgan bo'lishi mumkin." -ForegroundColor Red; Write-Log "RUSTDESK o'rnatilmadi"; return }
        Start-Sleep -Seconds 3
    }
    if (-not (Get-Service -Name RustDesk -ErrorAction SilentlyContinue)) { [void](Run-Rd $exe '--install-service' 25) }
    Set-Service -Name RustDesk -StartupType Automatic -ErrorAction SilentlyContinue
    Start-Service -Name RustDesk -ErrorAction SilentlyContinue
    $pass = Set-RdPassword $exe
    if (Ask-YesNo "Tokka ulanganda kompyuter uxlab qolmasinmi? (masofadan ulanish uchun kerak)") {
        & powercfg.exe /change standby-timeout-ac 0; & powercfg.exe /change hibernate-timeout-ac 0
        if (Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue) {
            & powercfg.exe /setacvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION 0 2>$null; & powercfg.exe /setactive SCHEME_CURRENT
            Write-Host '  Noutbuk: tokda turganda qopqog''i yopilsa ham ishlaydi.' -ForegroundColor Green
        }
    }
    $id = Get-RdId $exe
    $sv = Get-Service -Name RustDesk -ErrorAction SilentlyContinue
    Header 'NATIJA'
    if ($id) { Write-Host "  ID    : $id" -ForegroundColor Green; Save-Pc $env:COMPUTERNAME $id } else { Write-Host "  ID olinmadi. RustDesk oynasida ko'rinadi." -ForegroundColor Yellow; Start-Process -FilePath $exe }
    Write-Host "  Parol : $pass" -ForegroundColor Green
    Write-Host ("  Windows yonishi bilan ishga tushadi: " + $(if ($sv -and $sv.Status -eq 'Running') { 'HA' } else { "YO'Q - tekshiring" }))
    Write-Host ''
    Write-Host '  ID va parolni telefoningizga yozib oling. Parol bu yerda saqlanmaydi.' -ForegroundColor Yellow
    Write-Host '  Telefonda: rustdesk.com dan ilovani oling, ID ni yozing, ulaning.'
    Write-Host "  Kompyuter o'chiq bo'lsa ulanib bo'lmaydi. BIOS da 'Restore on AC Power Loss = On' bo'lsa, tok kelganda o'zi yonadi." -ForegroundColor DarkGray
}
function Connect-Pc {
    Header 'KOMPYUTERIMGA ULANISH'
    $l = @(Read-Pcs)
    for ($i = 0; $i -lt $l.Count; $i++) { Write-Host ('{0,3}. {1,-24} {2}' -f ($i + 1), (Cut $l[$i].Name 24), $l[$i].Id) }
    Write-Host '  Ro''yxatdagi raqamni yoki yangi kompyuter ID sini yozing.'
    $in = ([string](Read-Host 'Raqam yoki ID (Enter = orqaga)')) -replace '\s', ''
    if (-not $in) { return }
    if ($in -match '^\d{6,12}$') {
        $id = $in; $nm = ([string](Read-Host 'Nomi (masalan Uy; Enter = saqlamaslik)')).Trim()
        if ($nm) { Save-Pc $nm $id }
    } else { $s = @(Parse-Selection $in $l.Count); if ($s.Count -eq 0) { Write-Host 'Topilmadi.' -ForegroundColor Red; return }; $id = $l[$s[0] - 1].Id }
    $exe = Get-RdInstalled; if (-not $exe) { $exe = Get-RdFile }
    if (-not $exe) { return }
    Unblock-File -LiteralPath $exe -ErrorAction SilentlyContinue
    Start-Process -FilePath $exe -ArgumentList "--connect $id"
    Write-Host '  Oyna ochilmoqda. Parolni o''sha yerda yozing.' -ForegroundColor Green
    Write-Host "  Begona kompyuterda parolni eslab qolish belgisini qo'ymang." -ForegroundColor Yellow
}
function Show-RdState {
    Header 'HOLAT'
    $exe = Get-RdInstalled
    if (-not $exe) { Write-Host "  RustDesk o'rnatilmagan."; return }
    $sv = Get-Service -Name RustDesk -ErrorAction SilentlyContinue
    Write-Host ('  Xizmat: ' + $(if ($sv) { $sv.Status } else { "yo'q" }))
    Write-Host ('  ID    : ' + (Get-RdId $exe))
}
function Remove-Rd {
    if (-not (Require-Admin)) { return }
    $exe = Get-RdInstalled
    if (-not $exe) { Write-Host "RustDesk o'rnatilmagan."; return }
    if (-not (Ask-YesNo "RustDesk bu kompyuterdan o'chirilsinmi? Masofadan ulanib bo'lmay qoladi.")) { return }
    Start-Process -FilePath $exe -ArgumentList '--uninstall'
    Start-Sleep -Seconds 10
    Show-Result (-not (Get-Service -Name RustDesk -ErrorAction SilentlyContinue)) "O'chirildi" "Hali o'chmadi. Ochilgan oynada tasdiqlang yoki 'Programs and Features' dan o'chiring."
}

while ($true) {
    Header 'MASOFADAN ULANISH (RustDesk, akkauntsiz)'
    Write-Host '  1. SHU kompyuterni sozlash (uydagi kompyuterda bir marta)'
    Write-Host '  2. Kompyuterimga ulanish'
    Write-Host '  3. Holat va ID'
    Write-Host '  4. Parolni almashtirish'
    Write-Host "  5. Bu kompyuterdan o'chirish"
    Write-Host '  0. Orqaga'
    $c = ([string](Read-Host 'Tanlang')).Trim()
    switch ($c) {
        '1' { Setup-Host }
        '2' { Connect-Pc }
        '3' { Show-RdState }
        '4' { if (Require-Admin) { $e = Get-RdInstalled; if ($e) { $np = Set-RdPassword $e; Write-Host "  Yangi parol: $np" -ForegroundColor Green } else { Write-Host 'Avval 1-bandni bajaring.' -ForegroundColor Yellow } } }
        '5' { Remove-Rd }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
