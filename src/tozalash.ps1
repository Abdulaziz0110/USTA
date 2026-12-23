# tozalash.ps1 - Windows 10/11 va Server uchun xavfsiz tozalash vositasi (USTA tarkibida).
# Faqat ASCII belgilar ishlatilgan (kodlash muammosi bo'lmasligi uchun).
# Har bir ish tasdiqlash so'raydi va USTA\logs ga yoziladi.

Add-Type -AssemblyName Microsoft.VisualBasic

if (-not (Test-Admin)) {
    Write-Host "Administrator huquqi kerak. USTA.bat ni qayta oching va UAC da 'Yes' bosing." -ForegroundColor Red
    Read-Host "Chiqish uchun Enter"
    exit 0
}

function Free-Bytes { return [double](Get-PSDrive ($env:SystemDrive.Substring(0, 1))).Free }

function Tag-Info([string]$cls) {
    switch ($cls) {
        'JUNK'    { return @{ Text = 'TAVSIYA: keraksiz bo''lishi mumkin'; Color = 'Green' } }
        'CAUTION' { return @{ Text = 'EHTIYOT BO''LING';                   Color = 'Yellow' } }
        'LOCK'    { return @{ Text = 'HIMOYALANGAN (tanlab bo''lmaydi)';   Color = 'DarkGray' } }
        default   { return @{ Text = '';                                   Color = 'White' } }
    }
}

# ---------------------------------------------------------------
#  1. Tizim chiqindilari
# ---------------------------------------------------------------
function Clear-Folder([string]$path) {
    if (Test-Path -LiteralPath $path) {
        Get-ChildItem -LiteralPath $path -Force -ErrorAction SilentlyContinue |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Menu-Junk {
    Header "Tizim chiqindilarini tozalash"
    Write-Host "Tozalanadi : Temp fayllar, Windows Update keshi, xatolik hisobotlari,"
    Write-Host "             DNS kesh, eski Windows komponent qoldiqlari (DISM)."
    Write-Host "Tegilmaydi : dasturlar, Documents, Desktop, Downloads, registry, Services."
    if (-not (Ask-YesNo "Davom etamizmi?")) { return }

    $before = Free-Bytes
    Write-Log "JUNK cleanup boshlandi"

    Write-Host "[1/5] Temp fayllar..."
    Clear-Folder $env:TEMP
    Clear-Folder "$env:SystemRoot\Temp"

    Write-Host "[2/5] Windows Update keshi..."
    $wuWas   = (Get-Service wuauserv -ErrorAction SilentlyContinue).Status
    $bitsWas = (Get-Service bits -ErrorAction SilentlyContinue).Status
    Stop-Service wuauserv -Force -ErrorAction SilentlyContinue
    Stop-Service bits -Force -ErrorAction SilentlyContinue
    Clear-Folder "$env:SystemRoot\SoftwareDistribution\Download"
    if ($bitsWas -eq 'Running') { Start-Service bits -ErrorAction SilentlyContinue }
    if ($wuWas -eq 'Running')   { Start-Service wuauserv -ErrorAction SilentlyContinue }

    Write-Host "[3/5] Xatolik hisobotlari..."
    Clear-Folder "$env:ProgramData\Microsoft\Windows\WER\ReportQueue"
    Clear-Folder "$env:ProgramData\Microsoft\Windows\WER\ReportArchive"

    Write-Host "[4/5] DNS kesh..."
    try { Clear-DnsClientCache } catch { ipconfig /flushdns | Out-Null }

    Write-Host "[5/5] Windows komponent qoldiqlari (bir necha daqiqa olishi mumkin)..."
    & "$env:SystemRoot\System32\Dism.exe" /online /Cleanup-Image /StartComponentCleanup

    Write-Host ""
    if (Ask-YesNo "Brauzer keshi ham tozalansinmi? (Chrome/Edge/Firefox YOPIQ bo'lsin; parol va tarix qoladi)") {
        foreach ($b in @('Google\Chrome', 'Microsoft\Edge', 'BraveSoftware\Brave-Browser', 'Yandex\YandexBrowser')) {
            $ud = Join-Path $env:LOCALAPPDATA "$b\User Data"
            if (-not (Test-Path -LiteralPath $ud)) { continue }
            foreach ($prof in @(Get-ChildItem -LiteralPath $ud -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' })) {
                foreach ($c in @('Cache', 'Code Cache', 'GPUCache', 'Service Worker\CacheStorage')) { Clear-Folder (Join-Path $prof.FullName $c) }
            }
        }
        foreach ($prof in @(Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'Mozilla\Firefox\Profiles') -Directory -ErrorAction SilentlyContinue)) { Clear-Folder (Join-Path $prof.FullName 'cache2') }
        Write-Log "Brauzer keshi tozalandi"
    }

    Write-Host ""
    if (Ask-YesNo "Recycle Bin (Savat) ham bo'shatilsinmi? Downloads'dan o'chirganlaringiz ham yo'qoladi!") {
        Clear-RecycleBin -Force -ErrorAction SilentlyContinue
        Write-Log "Recycle Bin bo'shatildi"
    }

    $freed = (Free-Bytes) - $before
    if ($freed -lt 0) { $freed = 0 }
    Write-Host ""
    Write-Host ("Bo'shagan joy: {0}.  Hozir bo'sh: {1}" -f (Fmt-Size $freed), (Fmt-Size (Free-Bytes))) -ForegroundColor Green
    Write-Log ("JUNK cleanup tugadi, bo'shagan: " + (Fmt-Size $freed))
}

# ---------------------------------------------------------------
#  2. Downloads
# ---------------------------------------------------------------
function Menu-Downloads {
    Header "Downloads papkasi"
    $dl = Join-Path $env:USERPROFILE 'Downloads'
    if (-not (Test-Path -LiteralPath $dl)) { Write-Host "Papka topilmadi: $dl"; return }
    Write-Host "Papka: $dl"
    Write-Host "Hisoblanmoqda, kuting..."

    $items = @(Get-ChildItem -LiteralPath $dl -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -ne 'desktop.ini' } |
        ForEach-Object {
            if ($_.PSIsContainer) {
                $sz = (Get-ChildItem -LiteralPath $_.FullName -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
            } else { $sz = $_.Length }
            [pscustomobject]@{ Name = $_.Name; Path = $_.FullName; IsDir = $_.PSIsContainer; Size = [double]$sz; Date = $_.LastWriteTime }
        } | Sort-Object Size -Descending)

    if ($items.Count -eq 0) { Write-Host "Papka bo'sh."; return }

    Write-Host ""
    for ($i = 0; $i -lt $items.Count; $i++) {
        $x = $items[$i]
        $type = if ($x.IsDir) { '[papka]' } else { '' }
        Write-Host ("{0,3}. {1,-48} {2,10}  {3:yyyy-MM-dd} {4}" -f ($i + 1), (Cut $x.Name 48), (Fmt-Size $x.Size), $x.Date, $type)
    }
    Write-Host ""
    Write-Host "Raqamlar (1,3,5-8)  |  888 = eski fayllar (kunini so'raydi)  |  999 = hammasi  |  Enter = orqaga"
    $in = Read-Host ">"
    if (-not $in) { return }

    if ($in.Trim() -eq '888') {
        $dt = [string](Read-Host 'Necha kundan eski (masalan 30)')
        if ($dt -notmatch '^\d{1,4}$' -or [int]$dt -lt 1) { Write-Host 'Bekor qilindi.'; return }
        $days = [int]$dt
        $cut = (Get-Date).AddDays(-$days)
        $sel = @(1..$items.Count | Where-Object { $items[$_ - 1].Date -lt $cut })
    }
    elseif ($in.Trim() -eq '999') { $sel = @(1..$items.Count) }
    else { $sel = @(Parse-Selection $in $items.Count) }

    if ($sel.Count -eq 0) { Write-Host "Hech narsa tanlanmadi."; return }

    $total = 0
    Write-Host ""
    Write-Host "O'chiriladigan elementlar:" -ForegroundColor Yellow
    foreach ($n in $sel) { $x = $items[$n - 1]; $total += $x.Size; Write-Host ("  - {0}  ({1})" -f $x.Name, (Fmt-Size $x.Size)) }
    Write-Host ("Jami: {0}" -f (Fmt-Size $total)) -ForegroundColor Yellow
    Write-Host "Ular Recycle Bin'ga yuboriladi (kerak bo'lsa u yerdan qaytarish mumkin)."
    if (-not (Ask-YesNo "O'chiramizmi?")) { Write-Host "Bekor qilindi."; return }

    foreach ($n in $sel) {
        $x = $items[$n - 1]
        try {
            if ($x.IsDir) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($x.Path, 'OnlyErrorDialogs', 'SendToRecycleBin') }
            else          { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($x.Path, 'OnlyErrorDialogs', 'SendToRecycleBin') }
            Write-Host "  O'chirildi: $($x.Name)" -ForegroundColor Green
            Write-Log "DOWNLOADS recycle: $($x.Path)"
        } catch {
            Write-Host "  Xato: $($x.Name) - $($_.Exception.Message)" -ForegroundColor Red
        }
    }
}

# ---------------------------------------------------------------
#  3. O'rnatilgan dasturlar
# ---------------------------------------------------------------
function Get-InstalledPrograms {
    $paths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $all = foreach ($p in $paths) { Get-ItemProperty -Path $p -ErrorAction SilentlyContinue }
    $all | Where-Object {
        $_.DisplayName -and
        -not $_.SystemComponent -and
        -not $_.ParentKeyName -and
        ($_.UninstallString -or $_.QuietUninstallString) -and
        $_.DisplayName -notmatch '^(Update for|Security Update|Hotfix|KB\d+)'
    } | Sort-Object DisplayName -Unique
}

function Get-ProgramClass([string]$name, [string]$pub) {
    $lockPub  = '^(Microsoft|Intel|NVIDIA|Advanced Micro|AMD|Realtek|Dell|HP |Hewlett|Lenovo|ASUS|Acer|Synaptics|Elan|Qualcomm|Broadcom|MediaTek)'
    $junk     = 'Toolbar|Conduit|Babylon|Search Protect|WebCompanion|Driver Booster|IObit|Driver Updater|DriverPack|PC Cleaner|Registry (Cleaner|Booster)|Optimizer|McAfee|Norton|Adware|Candy Crush|Adobe Flash'
    $lockName = 'SQL Server|Visual Studio|\.NET|Visual C\+\+|Redistributable|Driver|Chipset|Firmware|BIOS|Bluetooth|Hyper-V|Windows|Defender|Antimalware|VMware|Guest Additions'
    $caution  = 'Java|JDK|JRE|Python|Node|Git|Android|Kotlin|Gradle|OpenSSH|PowerShell|Docker|WinRAR|7-Zip|Notepad\+\+'

    if ($pub -match $lockPub) { return 'LOCK' }
    if ($name -match $junk) { return 'JUNK' }
    if ($name -match $lockName) { return 'LOCK' }
    if ($name -match $caution) { return 'CAUTION' }
    return 'OK'
}

function Uninstall-Program($x) {
    if ($x.Uninst -match 'msiexec' -and $x.Uninst -match '(\{[0-9A-Fa-f\-]{36}\})') {
        $cmd = "msiexec.exe /x $($Matches[1]) /qb /norestart"
    }
    elseif ($x.Quiet) { $cmd = $x.Quiet }
    else { $cmd = $x.Uninst }

    Write-Log "UNINSTALL boshlandi: $($x.Name) :: $cmd"
    try {
        $p = Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -ArgumentList @('/c', "`"$cmd`"") -Wait -PassThru
        Write-Log "UNINSTALL tugadi: $($x.Name) (exit code $($p.ExitCode))"
        Write-Host "  Tugadi: $($x.Name) (kod: $($p.ExitCode))" -ForegroundColor Green
    } catch {
        Write-Host "  Xato: $($x.Name) - $($_.Exception.Message)" -ForegroundColor Red
        Write-Log "UNINSTALL xato: $($x.Name) - $($_.Exception.Message)"
    }
}

function Menu-Programs {
    Header "O'rnatilgan dasturlar"
    Write-Host "Ro'yxat tayyorlanmoqda..."
    $list = @()
    foreach ($p in (Get-InstalledPrograms)) {
        $size = 0.0
        if ($p.EstimatedSize) { $size = [double]$p.EstimatedSize * 1KB }
        $list += [pscustomobject]@{
            Name = [string]$p.DisplayName; Publisher = [string]$p.Publisher; Size = $size
            Date = [string]$p.InstallDate; Class = (Get-ProgramClass ([string]$p.DisplayName) ([string]$p.Publisher))
            Quiet = [string]$p.QuietUninstallString; Uninst = [string]$p.UninstallString
        }
    }
    $order = @{ JUNK = 0; OK = 1; CAUTION = 2; LOCK = 3 }
    $list = @($list | Sort-Object @{ Expression = { $order[$_.Class] } }, Name)

    if ($list.Count -eq 0) { Write-Host "Dastur topilmadi."; return }

    Write-Host ""
    Write-Host ("{0,3}  {1,-42} {2,-18} {3,9} {4,9}" -f '#', 'Nomi', 'Ishlab chiqaruvchi', 'Hajmi', 'Sana') -ForegroundColor Cyan
    for ($i = 0; $i -lt $list.Count; $i++) {
        $x = $list[$i]
        $t = Tag-Info $x.Class
        $line = "{0,3}. {1,-42} {2,-18} {3,9} {4,9}  {5}" -f ($i + 1), (Cut $x.Name 42), (Cut $x.Publisher 18), (Fmt-Size $x.Size), $x.Date, $t.Text
        Write-Host $line -ForegroundColor $t.Color
    }
    Write-Host ""
    Write-Host "Eslatma: tavsiya faqat nom bo'yicha taxmin. Tanimagan dasturni o'chirishdan oldin internetdan tekshiring."
    $in = Read-Host "O'chirish uchun raqamlar (masalan 2,5-7) yoki Enter = orqaga"
    if (-not $in) { return }

    $sel = @(Parse-Selection $in $list.Count)
    $chosen = @()
    foreach ($n in $sel) {
        $x = $list[$n - 1]
        if ($x.Class -eq 'LOCK') { Write-Host "  Himoyalangan, o'tkazib yuborildi: $($x.Name)" -ForegroundColor DarkGray; continue }
        $chosen += $x
    }
    if ($chosen.Count -eq 0) { Write-Host "O'chiriladigan dastur tanlanmadi."; return }

    Write-Host ""
    Write-Host "O'chiriladigan dasturlar:" -ForegroundColor Yellow
    foreach ($x in $chosen) {
        $warn = ''
        if ($x.Class -eq 'CAUTION') { $warn = '   <-- EHTIYOT: boshqa dasturlar shunga bog''liq bo''lishi mumkin' }
        Write-Host ("  - {0}{1}" -f $x.Name, $warn) -ForegroundColor Yellow
    }
    if (-not (Ask-YesNo "Haqiqatan o'chiramizmi?")) { Write-Host "Bekor qilindi."; return }

    foreach ($x in $chosen) { Uninstall-Program $x }
    Write-Host ""
    Write-Host "Ba'zi dasturlar o'z oynasini ochishi mumkin - uni oxirigacha bajaring." -ForegroundColor Cyan
}

# ---------------------------------------------------------------
#  4. Startup (avtomatik ishga tushish)
# ---------------------------------------------------------------
$ApprBase = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'

function Test-StartupEnabled($e) {
    try {
        $v = (Get-ItemProperty -Path $e.Approved -Name $e.Name -ErrorAction Stop).($e.Name)
        if ($v -is [byte[]] -and $v.Length -gt 0) { return (($v[0] -band 1) -eq 0) }
    } catch {}
    return $true
}

function Set-StartupState($e, [bool]$enable) {
    if (-not (Test-Path $e.Approved)) { New-Item -Path $e.Approved -Force | Out-Null }
    $bytes = New-Object byte[] 12
    if ($enable) { $bytes[0] = 2 } else { $bytes[0] = 3 }
    New-ItemProperty -Path $e.Approved -Name $e.Name -PropertyType Binary -Value $bytes -Force | Out-Null
}

function Get-StartupEntries {
    $out = @()
    $regs = @(
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run';             App = "HKLM:\$ApprBase\Run";   Where = 'HKLM Run' },
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; App = "HKLM:\$ApprBase\Run32"; Where = 'HKLM Run (32-bit)' },
        @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run';             App = "HKCU:\$ApprBase\Run";   Where = 'HKCU Run' }
    )
    foreach ($r in $regs) {
        if (Test-Path $r.Path) {
            $props = Get-ItemProperty -Path $r.Path
            foreach ($n in ($props.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS(Path|ParentPath|ChildName|Drive|Provider)$' })) {
                $out += [pscustomobject]@{ Name = $n.Name; Command = [string]$n.Value; Where = $r.Where; Approved = $r.App }
            }
        }
    }
    $folders = @(
        @{ Path = "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup"; App = "HKLM:\$ApprBase\StartupFolder"; Where = 'Startup papka (hamma)' },
        @{ Path = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup";     App = "HKCU:\$ApprBase\StartupFolder"; Where = 'Startup papka (siz)' }
    )
    foreach ($f in $folders) {
        if (Test-Path -LiteralPath $f.Path) {
            Get-ChildItem -LiteralPath $f.Path -File -Force -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -ne 'desktop.ini' } |
                ForEach-Object { $out += [pscustomobject]@{ Name = $_.Name; Command = $_.FullName; Where = $f.Where; Approved = $f.App } }
        }
    }
    foreach ($e in $out) {
        $en = Test-StartupEnabled $e
        $cls = 'OK'
        $text = ("$($e.Name) $($e.Command)") -replace 'ProgramData', ''
        if ($text -match 'SecurityHealth|Defender|Realtek|RtkAu|Waves|Intel|igfx|NVIDIA|nvcpl|nvtray|Radeon|\bAMD\b|Synaptics|Elan|Touchpad|Bluetooth|ctfmon|SQL|VMware|Hyper-V') { $cls = 'LOCK' }
        elseif ($text -match 'Update|Updater|Helper|Spotify|Teams|Skype|Steam|Discord|Adobe|jusched|OneDrive|Dropbox|iTunes|Apple|Opera|Telegram|Zoom|Viber|Cortana|WhatsApp') { $cls = 'JUNK' }
        $e | Add-Member -NotePropertyName Enabled -NotePropertyValue $en
        $e | Add-Member -NotePropertyName Class -NotePropertyValue $cls
    }
    return @($out)
}

function Menu-Startup {
    Header "Startup - kompyuter yonganda avtomatik ishga tushadiganlar"
    Write-Host "Bu yerda dastur O'CHIRILMAYDI, faqat avtomatik ishga tushishi to'xtatiladi."
    Write-Host "Task Manager'dagi 'Disable' bilan bir xil, istalgan vaqtda qaytarsa bo'ladi."
    $list = @(Get-StartupEntries)
    if ($list.Count -eq 0) { Write-Host "Startup yozuvlari topilmadi."; return }

    Write-Host ""
    for ($i = 0; $i -lt $list.Count; $i++) {
        $x = $list[$i]
        $t = Tag-Info $x.Class
        $state = if ($x.Enabled) { 'YONIQ ' } else { 'o''chiq' }
        $line = "{0,3}. [{1}] {2,-28} {3,-20} {4}" -f ($i + 1), $state, (Cut $x.Name 28), (Cut $x.Where 20), $t.Text
        Write-Host $line -ForegroundColor $t.Color
        Write-Host ("       " + (Cut $x.Command 90)) -ForegroundColor DarkGray
    }
    Write-Host ""
    Write-Host "O'chirish: raqamlar (masalan 2,4)   |   888 = o'chirilganini qayta yoqish   |   Enter = orqaga"
    $in = Read-Host ">"
    if (-not $in) { return }

    $enable = $false
    if ($in.Trim() -eq '888') { $enable = $true; $in = [string](Read-Host 'Qayta yoqiladigan raqamlar') }
    $sel = @(Parse-Selection $in $list.Count)
    if ($sel.Count -eq 0) { Write-Host "Hech narsa tanlanmadi."; return }

    foreach ($n in $sel) {
        $x = $list[$n - 1]
        if (-not $enable -and $x.Class -eq 'LOCK') { Write-Host "  Himoyalangan, o'tkazib yuborildi: $($x.Name)" -ForegroundColor DarkGray; continue }
        try {
            Set-StartupState $x $enable
            $act = if ($enable) { 'yoqildi' } else { 'avtomatik ishga tushishi o''chirildi' }
            Write-Host "  $($x.Name): $act" -ForegroundColor Green
            Write-Log "STARTUP $act : $($x.Name) [$($x.Where)]"
        } catch {
            Write-Host "  Xato: $($x.Name) - $($_.Exception.Message)" -ForegroundColor Red
        }
    }
    Write-Host "O'zgarish kompyuter qayta yoqilganda seziladi." -ForegroundColor Cyan
}

# ---------------------------------------------------------------
#  5. Hozir fonda ishlayotgan jarayonlar
# ---------------------------------------------------------------
function Menu-Processes {
    Header "Hozir ishlayotgan uchinchi tomon dasturlari (RAM bo'yicha)"
    Write-Host "Faqat Microsoft va Windows'ga tegishli bo'lmaganlar ko'rsatiladi."
    Write-Host "To'xtatish vaqtinchalik: kompyuter qayta yonganda yana ishga tushadi."

    $procs = @(Get-Process | Where-Object { $_.Id -ne $PID } | ForEach-Object {
        $path = $null; $comp = $null
        try { $path = $_.Path; $comp = $_.Company } catch {}
        [pscustomobject]@{ Name = $_.ProcessName; Mem = [double]$_.WorkingSet64; Path = $path; Company = [string]$comp }
    })

    $third = @($procs | Where-Object { $_.Path -and $_.Path -notmatch '^[A-Za-z]:\\Windows\\' -and $_.Company -notmatch 'Microsoft' })
    $groups = @($third | Group-Object Name | ForEach-Object {
        $g = $_.Group
        $name = $_.Name
        $comp = ($g | Select-Object -First 1).Company
        $cls = 'OK'
        if ($name -match '^(sql|ssms|devenv|java|javaw|node|adb|studio|powershell|pwsh|cmd|conhost|explorer|WindowsTerminal|Code|MsMp|NisSrv|vmware|vmms)' -or
            $comp -match 'Intel|NVIDIA|Advanced Micro|AMD|Realtek|Dell|HP|Hewlett|Lenovo|ASUS|Acer|Synaptics|Elan|Qualcomm|Broadcom|VMware') { $cls = 'LOCK' }
        [pscustomobject]@{ Name = $name; Count = $g.Count; Mem = ($g | Measure-Object Mem -Sum).Sum; Company = $comp; Class = $cls }
    } | Sort-Object Mem -Descending | Select-Object -First 30)

    if ($groups.Count -eq 0) { Write-Host "Uchinchi tomon jarayonlari topilmadi."; return }

    Write-Host ""
    for ($i = 0; $i -lt $groups.Count; $i++) {
        $x = $groups[$i]
        $t = Tag-Info $x.Class
        $line = "{0,3}. {1,-28} x{2,-3} {3,10}  {4,-22} {5}" -f ($i + 1), (Cut $x.Name 28), $x.Count, (Fmt-Size $x.Mem), (Cut $x.Company 22), $t.Text
        Write-Host $line -ForegroundColor $t.Color
    }
    Write-Host ""
    Write-Host "Saqlanmagan ishingiz bo'lsa, avval saqlab oling!" -ForegroundColor Yellow
    $in = Read-Host "To'xtatish uchun raqamlar yoki Enter = orqaga"
    if (-not $in) { return }

    $sel = @(Parse-Selection $in $groups.Count)
    $chosen = @()
    foreach ($n in $sel) {
        $x = $groups[$n - 1]
        if ($x.Class -eq 'LOCK') { Write-Host "  Himoyalangan, o'tkazib yuborildi: $($x.Name)" -ForegroundColor DarkGray; continue }
        $chosen += $x
    }
    if ($chosen.Count -eq 0) { return }
    Write-Host ("To'xtatiladi: " + (($chosen | ForEach-Object { $_.Name }) -join ', ')) -ForegroundColor Yellow
    if (-not (Ask-YesNo "To'xtatamizmi?")) { return }

    foreach ($x in $chosen) {
        try {
            Stop-Process -Name $x.Name -Force -ErrorAction Stop
            Write-Host "  To'xtatildi: $($x.Name)" -ForegroundColor Green
            Write-Log "PROCESS to'xtatildi: $($x.Name)"
        } catch {
            Write-Host "  Xato: $($x.Name) - $($_.Exception.Message)" -ForegroundColor Red
        }
    }
}

# ---------------------------------------------------------------
#  6. Uchinchi tomon xizmatlari (Services)
# ---------------------------------------------------------------
function Menu-Services {
    Header "Uchinchi tomon xizmatlari (avtomatik ishga tushadiganlar)"
    Write-Host "Xizmat O'CHIRILMAYDI: boshlanish turi 'Manual' ga o'zgartiriladi (kerak bo'lsa Windows o'zi ishga tushiradi)."
    Write-Host "Qaytarish: Set-Service -Name <nom> -StartupType Automatic   (nomlar log faylda saqlanadi)"

    $lockRx = 'SQL|Intel|NVIDIA|Realtek|\bAMD\b|Dell|HP|Lenovo|VMware|Hyper-V|Defender|Antimalware|Security|Firewall|Driver|Audio|Bluetooth|Wlan|Network|Remote|SSH|IIS|W3SVC|Wacom|Synaptics|Elan|Qualcomm|Broadcom|Backup|Time'
    $svcs = @(Get-CimInstance Win32_Service |
        Where-Object { $_.StartMode -eq 'Auto' -and $_.PathName -and $_.PathName -notmatch '(?i)\\Windows\\' -and $_.PathName -notmatch '(?i)Microsoft' } |
        Sort-Object DisplayName)

    if ($svcs.Count -eq 0) { Write-Host "Uchinchi tomon xizmatlari topilmadi."; return }

    Write-Host ""
    $rows = @()
    for ($i = 0; $i -lt $svcs.Count; $i++) {
        $s = $svcs[$i]
        $cls = 'OK'
        if ((("$($s.Name) $($s.DisplayName) $($s.PathName)") -replace "ProgramData", "") -match $lockRx) { $cls = 'LOCK' }
        $rows += [pscustomobject]@{ Name = $s.Name; Display = $s.DisplayName; State = $s.State; Class = $cls }
        $t = Tag-Info $cls
        Write-Host ("{0,3}. {1,-40} {2,-9} {3}" -f ($i + 1), (Cut $s.DisplayName 40), $s.State, $t.Text) -ForegroundColor $t.Color
    }
    Write-Host ""
    $in = Read-Host "Manual qilish uchun raqamlar yoki Enter = orqaga"
    if (-not $in) { return }

    $sel = @(Parse-Selection $in $rows.Count)
    $chosen = @()
    foreach ($n in $sel) {
        $x = $rows[$n - 1]
        if ($x.Class -eq 'LOCK') { Write-Host "  Himoyalangan, o'tkazib yuborildi: $($x.Display)" -ForegroundColor DarkGray; continue }
        $chosen += $x
    }
    if ($chosen.Count -eq 0) { return }
    Write-Host ("O'zgartiriladi: " + (($chosen | ForEach-Object { $_.Display }) -join ', ')) -ForegroundColor Yellow
    if (-not (Ask-YesNo "Davom etamizmi?")) { return }
    $stopNow = Ask-YesNo "Hozir ishlayotganlarini ham to'xtatamizmi?"

    foreach ($x in $chosen) {
        try {
            Set-Service -Name $x.Name -StartupType Manual -ErrorAction Stop
            if ($stopNow) { Stop-Service -Name $x.Name -Force -ErrorAction SilentlyContinue }
            Write-Host "  Manual qilindi: $($x.Display)" -ForegroundColor Green
            Write-Log "SERVICE Auto -> Manual: $($x.Name) ($($x.Display)). Qaytarish: Set-Service -Name '$($x.Name)' -StartupType Automatic"
        } catch {
            Write-Host "  Xato: $($x.Display) - $($_.Exception.Message)" -ForegroundColor Red
        }
    }
}

# ---------------------------------------------------------------
#  7. Disk joyi tahlili
# ---------------------------------------------------------------
function Menu-Space {
    Header "Disk joyi qayerga ketgan? (C: tahlili)"
    Write-Host "Hisoblanmoqda, 1-5 daqiqa olishi mumkin..."
    $sd = $env:SystemDrive
    $places = @(
        @("Windows.old (eski Windows)", "$sd\Windows.old", "Disk Cleanup -> 'Clean up system files' -> Previous Windows installation"),
        @("Windows Update yuklamalari", "$env:SystemRoot\SoftwareDistribution\Download", "1-bo'lim tozalaydi"),
        @("TEMP (siz)", $env:TEMP, "1-bo'lim tozalaydi"),
        @("TEMP (Windows)", "$env:SystemRoot\Temp", "1-bo'lim tozalaydi"),
        @("Program Files", "$sd\Program Files", "dasturlarni 3-bo'limda o'chiring"),
        @("Program Files (x86)", "$sd\Program Files (x86)", "dasturlarni 3-bo'limda o'chiring"),
        @("ProgramData", "$env:ProgramData", "qo'lda tegmang"),
        @("Telegram yuklamalari", (Join-Path $env:USERPROFILE 'Downloads\Telegram Desktop'), "keraksiz video/fayllarni o'chiring"),
        @("Telegram keshi", (Join-Path $env:APPDATA 'Telegram Desktop\tdata\user_data'), "Telegram: Settings -> Advanced -> Manage local storage")
    )
    foreach ($u in @(Get-ChildItem -LiteralPath "$sd\Users" -Directory -Force -ErrorAction SilentlyContinue | Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $_.Name -notin @('Public', 'Default') })) {
        $places += , @(("Foydalanuvchi: " + $u.Name), $u.FullName, "Desktop/Downloads/Videos ni ko'rib chiqing")
    }
    $rows = @()
    foreach ($p in $places) {
        if (-not (Test-Path -LiteralPath $p[1])) { continue }
        $sz = (Get-ChildItem -LiteralPath $p[1] -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
        $rows += [pscustomobject]@{ Name = $p[0]; Size = [double]$sz; Hint = $p[2] }
    }
    foreach ($f in @('hiberfil.sys', 'pagefile.sys', 'swapfile.sys')) {
        $it = Get-Item -LiteralPath "$sd\$f" -Force -ErrorAction SilentlyContinue
        if ($it) {
            $h = if ($f -eq 'hiberfil.sys') { "Bosh menyu 10-band, Hibernation o'chirish" } else { 'Windows boshqaradi, tegmang' }
            $rows += [pscustomobject]@{ Name = $f; Size = [double]$it.Length; Hint = $h }
        }
    }
    foreach ($r in ($rows | Sort-Object Size -Descending)) {
        $col = if ($r.Size -ge 5GB) { 'Yellow' } else { 'White' }
        Write-Host ("  {0,-34} {1,10}   {2}" -f (Cut $r.Name 34), (Fmt-Size $r.Size), $r.Hint) -ForegroundColor $col
    }
    Write-Host ""
    Write-Host "Foydalanuvchi papkalaridagi eng katta fayllar (500 MB dan katta):" -ForegroundColor Cyan
    $big = @(Get-ChildItem -LiteralPath "$sd\Users" -Recurse -Force -File -ErrorAction SilentlyContinue | Where-Object { $_.Length -gt 500MB } | Sort-Object Length -Descending | Select-Object -First 15)
    if ($big.Count -eq 0) { Write-Host "  topilmadi" }
    foreach ($b in $big) { Write-Host ("  {0,10}  {1}" -f (Fmt-Size $b.Length), (Cut $b.FullName 90)) }
    Write-Host ""
    Write-Host "To'liq vizual tahlil uchun: bosh menyu 17-band, WizTree." -ForegroundColor DarkGray
    if (Ask-YesNo "Windows Disk Cleanup (Windows.old va boshqalar uchun) ni ochaymi?") { Start-Process cleanmgr.exe -ArgumentList "/d $($sd.Substring(0, 1))" }
}

# ---------------------------------------------------------------
#  Asosiy menyu
# ---------------------------------------------------------------
while ($true) {
    Header "XAVFSIZ TOZALASH"
    Write-Host ("Hozir {0} diskda bo'sh joy: {1}" -f $env:SystemDrive, (Fmt-Size (Free-Bytes))) -ForegroundColor Green
    Write-Host ""
    Write-Host "  1. Tizim chiqindilarini tozalash (Temp, Update keshi, ...)"
    Write-Host "  2. Downloads papkasini ko'rib chiqish va tozalash"
    Write-Host "  3. O'rnatilgan dasturlarni ko'rib chiqish va o'chirish"
    Write-Host "  4. Startup: avtomatik ishga tushishni o'chirish/yoqish"
    Write-Host "  5. Hozir fonda ishlayotgan dasturlarni to'xtatish"
    Write-Host "  6. Uchinchi tomon xizmatlarini Manual qilish"
    Write-Host "  7. Disk joyi qayerga ketgan? (tahlil)"
    Write-Host "  0. Chiqish"
    Write-Host ""
    $c = Read-Host "Tanlang"
    switch ($c) {
        '1' { Menu-Junk }
        '2' { Menu-Downloads }
        '3' { Menu-Programs }
        '4' { Menu-Startup }
        '5' { Menu-Processes }
        '6' { Menu-Services }
        '7' { Menu-Space }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Write-Host ""
    Read-Host "Menyuga qaytish uchun Enter bosing"
}
