# common - hamma bo'lim uchun umumiy funksiyalar. Faqat ASCII. PowerShell 3.0 da ham ishlashi kerak.
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072 } catch {}

$UstaVersion = 0  # build paytida qo'yiladi
$UstaRepo = 'Abdulaziz0110/USTA'
$UstaHome = $env:USTA_HOME.TrimEnd('\') + '\'
# Eski fleshka tuzilishi (tools\ papkasi) bo'lsa o'shandan, bo'lmasa bat yonidagi USTA_data dan foydalanadi.
if (Test-Path -LiteralPath (Join-Path $UstaHome 'tools')) { $UstaRoot = $UstaHome } else { $UstaRoot = Join-Path $UstaHome 'USTA_data' }
$PcTag = ($env:COMPUTERNAME -replace '[^A-Za-z0-9_-]', '_')
$Is64 = [Environment]::Is64BitOperatingSystem

# ---- PowerShell 3/4 da yo'q buyruqlar ----
if (-not (Get-Command Get-FileHash -ErrorAction SilentlyContinue)) {
    function Get-FileHash {
        param([string]$LiteralPath, [string]$Algorithm = 'SHA256')
        $fs = $null; $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $fs = [IO.File]::Open($LiteralPath, 'Open', 'Read', 'ReadWrite')
            return [pscustomobject]@{ Hash = ([BitConverter]::ToString($sha.ComputeHash($fs)) -replace '-', ''); Path = $LiteralPath }
        } finally { if ($fs) { $fs.Close() } }
    }
}
if (-not (Get-Command Expand-Archive -ErrorAction SilentlyContinue)) {
    function Expand-Archive {
        param([string]$LiteralPath, [string]$DestinationPath, [switch]$Force)
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
        $base = [IO.Path]::GetFullPath($DestinationPath).TrimEnd('\') + '\'
        $z = [IO.Compression.ZipFile]::OpenRead($LiteralPath)
        try {
            foreach ($e in $z.Entries) {
                $to = [IO.Path]::GetFullPath((Join-Path $base $e.FullName))
                if (-not $to.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) { continue }
                if (-not $e.Name) { [void][IO.Directory]::CreateDirectory($to); continue }
                [void][IO.Directory]::CreateDirectory((Split-Path $to -Parent))
                [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $to, $true)
            }
        } finally { $z.Dispose() }
    }
}
if (-not (Get-Command Get-TimeZone -ErrorAction SilentlyContinue)) {
    function Get-TimeZone { [TimeZoneInfo]::ClearCachedData(); return [TimeZoneInfo]::Local }
}
if (-not (Get-Command Set-TimeZone -ErrorAction SilentlyContinue)) {
    function Set-TimeZone { param([string]$Id) & tzutil.exe /s "$Id"; if ($LASTEXITCODE -ne 0) { throw "tzutil xato kodi $LASTEXITCODE" } }
}
if (-not (Get-Command Clear-RecycleBin -ErrorAction SilentlyContinue)) {
    function Clear-RecycleBin {
        param([switch]$Force)
        foreach ($d in @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue)) {
            $rb = $d.DeviceID + '\$Recycle.Bin'
            if (Test-Path -LiteralPath $rb) { & cmd.exe /c ('rd /s /q "' + $rb + '"') 2>$null }
        }
    }
}

function Get-UstaDir([string]$name) {
    # Fleshka yozishdan himoyalangan bo'lsa TEMP ga o'tadi.
    $d = Join-Path $UstaRoot $name
    try {
        if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force -ErrorAction Stop | Out-Null }
        $t = Join-Path $d ('.w' + [guid]::NewGuid().ToString('N'))
        Set-Content -LiteralPath $t -Value '1' -ErrorAction Stop
        Remove-Item -LiteralPath $t -Force -ErrorAction SilentlyContinue
        return $d
    } catch {
        $d = Join-Path $env:TEMP ('USTA\' + $name)
        New-Item -ItemType Directory -Path $d -Force | Out-Null
        return $d
    }
}
function Get-UstaDrive { if ($UstaHome -match '^[A-Za-z]:') { return $UstaHome.Substring(0, 2) } return '' }

$LogFile = Join-Path (Get-UstaDir 'logs') ('{0}_{1}.txt' -f $PcTag, (Get-Date -Format 'yyyyMMdd'))
function Write-Log([string]$msg) {
    try { Add-Content -LiteralPath $LogFile -Value ('{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg) -Encoding UTF8 } catch {}
}

function Header([string]$t) {
    Write-Host ''
    Write-Host ('=' * 72) -ForegroundColor Cyan
    Write-Host "  $t" -ForegroundColor Cyan
    Write-Host ('=' * 72) -ForegroundColor Cyan
}
function Ask-YesNo([string]$q) {
    # Faqat raqam: 1 = HA, 0 = YO'Q. Bo'sh Enter = YO'Q.
    for ($i = 0; $i -lt 5; $i++) {
        $a = ([string](Read-Host "$q  [1 = HA, 0 = YO'Q]")).Trim()
        if ($a -eq '1') { Write-Host "  -> HA" -ForegroundColor Green; return $true }
        if ($a -eq '0' -or $a -eq '') { Write-Host "  -> YO'Q" -ForegroundColor DarkGray; return $false }
        Write-Host '  Faqat 1 yoki 0 yozing.' -ForegroundColor Yellow
    }
    return $false
}
function Pause-Enter { [void](Read-Host 'Davom etish uchun Enter') }
function Test-Admin {
    $p = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Require-Admin {
    if (Test-Admin) { return $true }
    Write-Host "Bu amal uchun administrator huquqi kerak. USTA.bat ni qayta oching va 'Yes' / 'Da' ni bosing." -ForegroundColor Red
    return $false
}
function Fmt-Size([double]$b) {
    if ($b -ge 1TB) { return ('{0:N2} TB' -f ($b / 1TB)) }
    if ($b -ge 1GB) { return ('{0:N2} GB' -f ($b / 1GB)) }
    if ($b -ge 1MB) { return ('{0:N1} MB' -f ($b / 1MB)) }
    if ($b -ge 1KB) { return ('{0:N0} KB' -f ($b / 1KB)) }
    return ('{0:N0} B' -f $b)
}
function Cut($s, [int]$n) {
    $s = [string]$s
    if ($s.Length -gt $n) { return ($s.Substring(0, $n - 1) + '~') }
    return $s
}
function Parse-Selection([string]$text, [int]$max) {
    # "1,3,5-8"; 999 = hammasi
    $set = New-Object System.Collections.Generic.HashSet[int]
    if ($text.Trim() -eq '999' -or $text.Trim() -ieq 'all') { for ($i = 1; $i -le $max; $i++) { [void]$set.Add($i) } }
    foreach ($part in ($text -split '[,\s]+')) {
        if (-not $part) { continue }
        if ($part -match '^(\d{1,6})-(\d{1,6})$') {
            $x = [int]$Matches[1]; $y = [math]::Min([int]$Matches[2], $max)
            for ($i = $x; $i -le $y; $i++) { if ($i -ge 1) { [void]$set.Add($i) } }
        }
        elseif ($part -match '^\d{1,6}$') { $i = [int]$part; if ($i -ge 1 -and $i -le $max) { [void]$set.Add($i) } }
    }
    return @($set | Sort-Object)
}
function Quote-Arg([string]$s) {
    if ($s -ne '' -and $s -notmatch '[\s"&()^;,]') { return $s }
    $m = [regex]::Match($s, '\\+$')
    return '"' + $s + $m.Value + '"'
}
function Run-Exe([string]$exe, [string[]]$argv, [string]$cwd) {
    # Tashqi dastur natijasi va foizi to'g'ridan-to'g'ri ekranga chiqadi. Faqat chiqish kodini qaytaradi.
    $si = New-Object System.Diagnostics.ProcessStartInfo
    $si.FileName = $exe
    $si.Arguments = (@($argv | ForEach-Object { Quote-Arg $_ }) -join ' ')
    $si.UseShellExecute = $false
    if ($cwd) { $si.WorkingDirectory = $cwd }
    try {
        $p = [System.Diagnostics.Process]::Start($si)
        $p.WaitForExit()
        return [int]$p.ExitCode
    } catch {
        Write-Host ('  Ishga tushmadi: ' + $_.Exception.Message) -ForegroundColor Red
        Write-Log ('RUN xato: ' + $exe + ' : ' + $_.Exception.Message)
        return 255
    }
}
function Invoke-Tool([string]$exe, [string]$argLine) {
    Write-Log "CMD: $exe $argLine"
    try {
        if ($argLine) { $p = Start-Process -FilePath $exe -ArgumentList $argLine -NoNewWindow -Wait -PassThru -ErrorAction Stop }
        else { $p = Start-Process -FilePath $exe -NoNewWindow -Wait -PassThru -ErrorAction Stop }
        Write-Log ('CMD kod: {0}' -f $p.ExitCode)
        return $p.ExitCode
    } catch {
        Write-Host ('  Ishga tushmadi: ' + $_.Exception.Message) -ForegroundColor Red
        Write-Log ('CMD xato: ' + $_.Exception.Message)
        return -1
    }
}
function Html-Enc($s) { return [System.Net.WebUtility]::HtmlEncode([string]$s) }
function Open-Path([string]$p) {
    try { Start-Process -FilePath $p -ErrorAction Stop } catch { Write-Host "Ochib bo'lmadi: $p" -ForegroundColor Yellow }
}
function Show-Result([bool]$ok, [string]$okText, [string]$errText) {
    if ($ok) { Write-Host "  $okText" -ForegroundColor Green; Write-Log "OK: $okText" }
    else { Write-Host "  $errText" -ForegroundColor Red; Write-Log "XATO: $errText" }
}
function Get-WinBuild { return [Environment]::OSVersion.Version.Build }
function Get-FreeBytes([string]$path) {
    try { return [double](New-Object IO.DriveInfo ($path.Substring(0, 1))).AvailableFreeSpace } catch { return [double]0 }
}
function Install-DriverDir([string]$dir) {
    if ((Get-WinBuild) -ge 14393) { & pnputil.exe /add-driver (Join-Path $dir '*.inf') /subdirs /install | Out-Host }
    else {
        foreach ($f in @(Get-ChildItem -LiteralPath $dir -Recurse -Filter *.inf -ErrorAction SilentlyContinue)) { & pnputil.exe -i -a "$($f.FullName)" | Out-Host }
    }
}
function New-RestorePoint {
    if (-not (Require-Admin)) { return }
    Write-Host 'Tiklash nuqtasi yaratilmoqda (1-2 daqiqa)...'
    try {
        Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction SilentlyContinue
        Set-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' -Name SystemRestorePointCreationFrequency -Value 0 -Type DWord -ErrorAction SilentlyContinue
        Checkpoint-Computer -Description ('USTA ' + (Get-Date -Format 'yyyy-MM-dd HH:mm')) -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
        Show-Result $true 'Tiklash nuqtasi yaratildi' ''
    } catch { Show-Result $false '' ('Yaratilmadi: ' + $_.Exception.Message) }
}

# ---- Yuklab olish (GitHub, SHA-256 tekshiruvi bilan) ----
function Download-File([string]$url, [string]$dst) {
    $curl = Join-Path $env:SystemRoot 'System32\curl.exe'
    if (Test-Path -LiteralPath $curl) {
        $c = Run-Exe $curl @('-L', '--fail', '--retry', '2', '--progress-bar', '-o', $dst, $url) ''
        return ($c -eq 0 -and (Test-Path -LiteralPath $dst))
    }
    try { (New-Object System.Net.WebClient).DownloadFile($url, $dst); return $true }
    catch { Write-Host ('  ' + $_.Exception.Message) -ForegroundColor Red; return $false }
}
function Get-GitHubAsset([string]$repo, [string]$pattern, [string]$dir) {
    # Oxirgi relizdan mos faylni yuklaydi. Tayyor fayl yo'lini yoki $null qaytaradi.
    try {
        $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases/latest" -Headers @{ 'User-Agent' = 'USTA' } -TimeoutSec 20 -ErrorAction Stop
        $as = @($rel.assets | Where-Object { $_.name -match $pattern }) | Select-Object -First 1
        if (-not $as) { throw 'mos fayl topilmadi' }
        Write-Host ('  Yuklanmoqda: {0}  ({1})' -f $as.name, (Fmt-Size $as.size))
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $tmp = Join-Path $dir ($as.name + '.yuklanmoqda')
        if (-not (Download-File $as.browser_download_url $tmp)) { throw "yuklab bo'lmadi" }
        if ([string]$as.digest -match '^sha256:([0-9a-fA-F]{64})$') {
            $want = $Matches[1]
            if ((Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash -ine $want) { Remove-Item -LiteralPath $tmp -Force; throw 'fayl buzilgan (SHA-256 mos emas)' }
        } elseif ((Get-Item -LiteralPath $tmp).Length -ne [long]$as.size) { Remove-Item -LiteralPath $tmp -Force; throw "fayl to'liq yuklanmadi" }
        $final = Join-Path $dir $as.name
        Move-Item -LiteralPath $tmp -Destination $final -Force -ErrorAction Stop
        Write-Log "DOWNLOAD $repo -> $final"
        return $final
    } catch {
        Write-Host ('  Bo''lmadi: ' + $_.Exception.Message) -ForegroundColor Yellow
        Write-Log ("DOWNLOAD xato $repo : " + $_.Exception.Message)
        return $null
    }
}

# ---- Karantin: hech narsa o'chirilmaydi, qaytarsa bo'ladi ----
$RiskExt = @('.vbs', '.vbe', '.js', '.jse', '.wsf', '.wsh', '.hta', '.scr', '.pif')
$WshShell = $null
try { $WshShell = New-Object -ComObject WScript.Shell } catch {}
function Get-Suspicion($it, [string]$root) {
    # Shubhali bo'lsa sababini, bo'lmasa bo'sh matn qaytaradi. Oddiy sayt .js fayllari va FL Studio .scr lariga tegmaydi.
    if ($it.PSIsContainer) { return '' }
    $ext = $it.Extension.ToLower()
    if ($it.Name -ieq 'autorun.inf') { return 'autorun.inf' }
    if ($ext -eq '.lnk') {
        if (-not $WshShell) { return '' }
        try {
            $l = $WshShell.CreateShortcut($it.FullName); $tp = [string]$l.TargetPath; $ar = [string]$l.Arguments
            if ($tp -match '(?i)\.(vbs|vbe|js|jse|wsf|scr|pif|hta)$') { return 'zararli yorliq' }
            if ($tp -match '(?i)\\(cmd|wscript|cscript|powershell|mshta|rundll32|regsvr32|forfiles)\.exe$' -and $ar -match '(?i)\.(vbs|vbe|js|jse|wsf|hta|scr|dll|exe|bat|cmd|dat|tmp)\b|start\s|explorer|-enc|http') { return 'zararli yorliq' }
        } catch {}
        return ''
    }
    if ($it.Name -match '(?i)\.(jpe?g|png|gif|bmp|mp4|avi|mp3|pdf|docx?|xlsx?|pptx?|txt|zip|rar)\s*\.(exe|scr|pif|com|bat|cmd|vbs|vbe|js|jse|wsf|hta|lnk)$') { return "niqoblangan dastur (rasm.jpg.exe kabi)" }
    if ($RiskExt -contains $ext) {
        $hid = (($it.Attributes -band [IO.FileAttributes]::Hidden) -ne 0)
        $inRoot = ((Split-Path $it.FullName -Parent).TrimEnd('\') -ieq $root.TrimEnd('\'))
        if (-not ($hid -or $inRoot)) { return '' }
        if ($ext -eq '.scr' -or $ext -eq '.pif') {
            $mz = $false; $fs = $null
            try { $fs = [IO.File]::Open($it.FullName, 'Open', 'Read', 'ReadWrite'); $mz = ($fs.ReadByte() -eq 77 -and $fs.ReadByte() -eq 90) } catch {} finally { if ($fs) { $fs.Close() } }
            if (-not $mz) { return '' }
        }
        return "yashirin yoki ildizdagi skript ($ext)"
    }
    return ''
}
function Move-ToQuarantine([string]$path, [string]$kar) {
    if (-not (Test-Path -LiteralPath $kar)) { New-Item -ItemType Directory -Path $kar -Force | Out-Null }
    $leaf = (Split-Path $path -Leaf)
    $name = ('{0}_{1}.karantin' -f ([guid]::NewGuid().ToString('N').Substring(0, 8)), $leaf)
    $dst = Join-Path $kar $name
    try {
        # Avval ro'yxatga yoziladi: tok uzilsa ham faylning asl joyi yo'qolmaydi.
        Add-Content -LiteralPath (Join-Path $kar 'ROYXAT.txt') -Value ($name + '|' + $path) -Encoding UTF8 -ErrorAction Stop
        try { [IO.File]::SetAttributes($path, 'Normal') } catch {}
        Move-Item -LiteralPath $path -Destination $dst -Force -ErrorAction Stop
        Write-Log "KARANTIN: $path"
        return $true
    } catch { Write-Host ('  Xato: ' + $leaf + ' - ' + $_.Exception.Message) -ForegroundColor Red; return $false }
}
function Restore-Quarantine([string]$kar) {
    $list = Join-Path $kar 'ROYXAT.txt'
    if (-not (Test-Path -LiteralPath $list)) { Write-Host "Karantin ro'yxati topilmadi: $list" -ForegroundColor Yellow; return }
    $rows = @()
    foreach ($ln in (Get-Content -LiteralPath $list -Encoding UTF8)) {
        $ix = $ln.IndexOf('|'); if ($ix -lt 1) { continue }
        $q = Join-Path $kar $ln.Substring(0, $ix)
        if (Test-Path -LiteralPath $q) { $rows += [pscustomobject]@{ Q = $q; Orig = $ln.Substring($ix + 1) } }
    }
    if ($rows.Count -eq 0) { Write-Host "Karantin bo'sh." -ForegroundColor Green; return }
    for ($i = 0; $i -lt $rows.Count; $i++) { Write-Host ('{0,4}. {1}' -f ($i + 1), $rows[$i].Orig) }
    $in = Read-Host 'Joyiga qaytariladigan raqamlar (999 = hammasi, Enter = orqaga)'
    foreach ($n in (Parse-Selection $in $rows.Count)) {
        $r = $rows[$n - 1]
        if (Test-Path -LiteralPath $r.Orig) { Write-Host ("  Joyida boshqa fayl bor, tegilmadi: " + $r.Orig) -ForegroundColor Yellow; continue }
        try {
            [void][IO.Directory]::CreateDirectory((Split-Path $r.Orig -Parent))
            Move-Item -LiteralPath $r.Q -Destination $r.Orig -ErrorAction Stop
            Write-Host ('  Qaytdi: ' + $r.Orig) -ForegroundColor Green
        } catch { Write-Host ('  Xato: ' + $_.Exception.Message) -ForegroundColor Red }
    }
}
