# diag.ps1 - Yangi Windows tekshiruvi (qurilmalar, drayverlar) va Kompyuter pasporti.
#   -Mode Modullar : Ethernet, Wi-Fi, Bluetooth, ovoz, video, kamera, disk, batareya, internet,
#                    vaqt, aktivatsiya, himoya, drayveri yo'q qurilmalar + tuzatish takliflari.
#   -Mode Pasport  : yuqoridagilar + tizim ma'lumotlari, BSOD tarixi, batareya hisoboti (HTML).
$Mode = if ($env:USTA_ARG -eq 'Pasport') { 'Pasport' } else { 'Modullar' }


$Checks = New-Object System.Collections.Generic.List[object]
$Fixes = New-Object System.Collections.Generic.List[object]
$IsAdmin = Test-Admin

function Add-Check([string]$area, [string]$state, [string]$detail, [string]$hint) {
    $Checks.Add([pscustomobject]@{ Area = $area; State = $state; Detail = $detail; Hint = $hint })
    $label = switch ($state) { 'OK' { ' OK ' } 'OGOH' { 'OGOH' } 'XATO' { 'XATO' } 'YOQ' { "YO'Q" } default { 'INFO' } }
    $color = switch ($state) { 'OK' { 'Green' } 'OGOH' { 'Yellow' } 'XATO' { 'Red' } 'YOQ' { 'DarkYellow' } default { 'Gray' } }
    Write-Host ('[{0}] {1,-16} {2}' -f $label, (Cut $area 16), $detail) -ForegroundColor $color
    if ($hint) { Write-Host ('                        -> ' + $hint) -ForegroundColor DarkGray }
}

function Add-Fix([string]$text, [string]$kind, [string]$arg) {
    $Fixes.Add([pscustomobject]@{ Text = $text; Kind = $kind; Arg = $arg })
}

function Invoke-Fix($f) {
    switch ($f.Kind) {
        'service' {
            try { Set-Service -Name $f.Arg -StartupType Automatic -ErrorAction SilentlyContinue; Start-Service -Name $f.Arg -ErrorAction Stop; Show-Result $true "$($f.Arg) ishga tushdi" '' }
            catch { Show-Result $false '' ("$($f.Arg) : " + $_.Exception.Message) }
        }
        'netadapter' {
            try { Enable-NetAdapter -Name $f.Arg -Confirm:$false -ErrorAction Stop; Show-Result $true "$($f.Arg) yoqildi" '' }
            catch { Show-Result $false '' ("$($f.Arg) : " + $_.Exception.Message) }
        }
        'pnpenable' {
            try { Enable-PnpDevice -InstanceId $f.Arg -Confirm:$false -ErrorAction Stop; Show-Result $true 'Qurilma yoqildi' '' }
            catch { Show-Result $false '' $_.Exception.Message }
        }
        'time' {
            Start-Service w32time -ErrorAction SilentlyContinue
            & w32tm /config /syncfromflags:manual /manualpeerlist:"time.windows.com,0x9 pool.ntp.org,0x9" /update | Out-Host
            & w32tm /resync /force | Out-Host
        }
        'scan' { & pnputil /scan-devices | Out-Host }
        'drvdir' { Install-DriverDir $f.Arg }
        'optupd' { Start-Process 'ms-settings:windowsupdate-optionalupdates' }
        'devmgmt' { Start-Process devmgmt.msc }
    }
}

function Get-Vendor([string]$ids) {
    $v = ''
    if ($ids -match '(?:VEN|VID)_([0-9A-Fa-f]{4})') { $v = $Matches[1].ToUpper() }
    $map = @{
        '8086' = 'Intel'; '8087' = 'Intel'; '10EC' = 'Realtek'; '0BDA' = 'Realtek'; '14E4' = 'Broadcom'; '0A5C' = 'Broadcom'
        '168C' = 'Qualcomm Atheros'; '17CB' = 'Qualcomm'; '0CF3' = 'Qualcomm Atheros'; '14C3' = 'MediaTek'; '0E8D' = 'MediaTek'
        '1814' = 'Ralink/MediaTek'; '10DE' = 'NVIDIA'; '1002' = 'AMD'; '1022' = 'AMD'; '1B21' = 'ASMedia'; '1969' = 'Qualcomm Atheros (Killer)'
        '13D3' = 'AzureWave'; '04CA' = 'Lite-On'; '0489' = 'Foxconn'; '1217' = 'O2Micro'; '1180' = 'Ricoh'
        '1106' = 'VIA'; '1912' = 'Renesas'; '104C' = 'Texas Instruments'; '1039' = 'SiS'; '1283' = 'ITE'; '04F2' = 'Chicony'; '5986' = 'Bison'
        '0C45' = 'Microdia/Sonix'; '06CB' = 'Synaptics'; '04F3' = 'Elan'; '1C7A' = 'LighTuning'; '27C6' = 'Goodix'; '138A' = 'Validity/Synaptics'
    }
    if ($v -and $map.ContainsKey($v)) { return "$($map[$v]) ($v)" }
    if ($v) { return "ishlab chiqaruvchi kodi $v" }
    return ''
}

function Get-DeviceKind($d) {
    $ids = ((@($d.HardwareID) + @($d.CompatibleID)) -join ' ')
    $ids = "$ids $($d.DeviceID)"
    if ($ids -match 'CC_0200') { return 'Ethernet' }
    if ($ids -match 'CC_0280') { return 'Wi-Fi' }
    if ($ids -match 'Class_E0&SubClass_01|CC_0D11|^BTH') { return 'Bluetooth' }
    if ($ids -match 'CC_040[13]|HDAUDIO\\') { return 'Ovoz' }
    if ($ids -match 'CC_03') { return 'Videokarta' }
    if ($ids -match 'USB\\Class_0E') { return 'Kamera' }
    if ($ids -match 'CC_0C05') { return 'Chipset (SMBus)' }
    if ($ids -match 'CC_0C03') { return 'USB kontroller' }
    if ($ids -match 'CC_080[5]|CC_0880|SD\\') { return 'Karta o''quvchi' }
    if ($ids -match 'CC_0780|CC_1180|CC_1101|CC_0B40') { return 'Chipset/sensor' }
    if ($ids -match 'CC_01') { return 'Disk kontroller' }
    if ($ids -match 'HID|USB\\Class_03') { return 'HID (klav/sichq)' }
    if ($ids -match 'ACPI\\') { return 'ACPI (chipset)' }
    return 'Noma''lum'
}

function Get-ErrMeaning([int]$code) {
    switch ($code) {
        1 { return "noto'g'ri sozlangan" }
        3 { return "drayver buzilgan" }
        10 { return "ishga tushmadi (10)" }
        12 { return "resurs yetmadi (12)" }
        14 { return "qayta yuklash kerak" }
        18 { return "drayverni qayta o'rnatish kerak" }
        19 { return "registry xatosi (19)" }
        22 { return "O'CHIRILGAN (Disabled)" }
        24 { return "ishlamayapti (24)" }
        28 { return "DRAYVER O'RNATILMAGAN" }
        31 { return "drayver yuklanmadi (31)" }
        32 { return "drayver xizmati o'chirilgan" }
        37 { return "drayver ishga tushmadi (37)" }
        39 { return "drayver buzilgan yoki yo'q (39)" }
        43 { return "qurilma xato berdi (43)" }
        52 { return "drayver imzosi tasdiqlanmadi (52)" }
        default { return "xato kodi $code" }
    }
}

function Svc-State([string]$name) {
    try { return [string](Get-Service -Name $name -ErrorAction Stop).Status } catch { return '' }
}

function Need-Service([string]$name, [string]$title) {
    $st = Svc-State $name
    if ($st -and $st -ne 'Running') {
        Add-Check 'Xizmat' 'OGOH' "$title ($name) ishlamayapti: $st" "Tuzatish ro'yxatida ishga tushirish bor"
        Add-Fix "$title xizmatini ishga tushirish" 'service' $name
    }
}

# ---------------------------------------------------------------
Header ("Tekshiruv: {0}  ({1})" -f $env:COMPUTERNAME, (Get-Date -Format 'yyyy-MM-dd HH:mm'))
if (-not $IsAdmin) { Write-Host "Eslatma: admin huquqisiz ba'zi tekshiruvlar (SMART, batareya, BitLocker) to'liq bo'lmaydi." -ForegroundColor Yellow }
Write-Host 'Ma''lumot yig''ilmoqda, 10-40 soniya kuting...' -ForegroundColor Gray
Write-Host ''

$OS = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
$CS = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
$Build = 0; if ($OS) { $Build = [int]$OS.BuildNumber }
$AllDev = @(Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue)
$ProblemDev = @($AllDev | Where-Object { $_.ConfigManagerErrorCode -and [int]$_.ConfigManagerErrorCode -ne 0 -and [int]$_.ConfigManagerErrorCode -ne 45 })
$ProblemKinds = @($ProblemDev | ForEach-Object { Get-DeviceKind $_ })

$NetAd = @()
try { $NetAd = @(Get-NetAdapter -Physical -ErrorAction Stop) } catch {}

function Describe-Adapter($a) {
    $st = [string]$a.Status
    $txt = switch ($st) { 'Up' { 'ulangan' } 'Disconnected' { 'ishlaydi, ulanmagan' } 'Disabled' { "O'CHIRILGAN" } default { $st } }
    $sp = ''; if ($st -eq 'Up' -and $a.LinkSpeed) { $sp = ", $($a.LinkSpeed)" }
    return ('{0} | {1}{2}' -f (Cut $a.InterfaceDescription 40), $txt, $sp)
}

function Check-NetKind([string]$area, $list, [string]$kindName, [string]$noneHint) {
    if ($list.Count -eq 0) {
        $bad = @($ProblemDev | Where-Object { (Get-DeviceKind $_) -eq $kindName })
        if ($bad.Count -gt 0) {
            $ids = ((@($bad[0].HardwareID) + @($bad[0].DeviceID)) -join ' ')
            Add-Check $area 'XATO' ("Karta bor, lekin drayver yo'q: " + (Get-Vendor $ids)) 'Drayver o''rnating (pastdagi tuzatishlar yoki ishlab chiqaruvchi sayti)'
        } else {
            Add-Check $area 'YOQ' "$area adapteri topilmadi" $noneHint
        }
        return
    }
    foreach ($a in $list) {
        $st = [string]$a.Status
        if ($st -eq 'Disabled') {
            Add-Check $area 'OGOH' (Describe-Adapter $a) 'Adapter o''chirib qo''yilgan - tuzatish ro''yxatida yoqish bor'
            Add-Fix ("$area adapterini yoqish (" + $a.Name + ")") 'netadapter' $a.Name
        } else {
            Add-Check $area 'OK' (Describe-Adapter $a) ''
        }
    }
}

# --- Tarmoq ---
$Eth = @($NetAd | Where-Object { $_.NdisPhysicalMedium -eq 14 -or ($_.NdisPhysicalMedium -eq 0 -and $_.MediaType -eq '802.3' -and $_.InterfaceDescription -notmatch 'Wireless|Wi-?Fi|802\.11|WLAN|Bluetooth') })
$Wifi = @($NetAd | Where-Object { $_.NdisPhysicalMedium -eq 9 -or ($_.InterfaceDescription -match 'Wireless|Wi-?Fi|802\.11|WLAN' -and $_.NdisPhysicalMedium -ne 10) })
Check-NetKind 'Ethernet' $Eth 'Ethernet' 'Yupqa noutbuklarda port bo''lmasligi mumkin; USB-Ethernet adapter ishlatiladi'
Check-NetKind 'Wi-Fi' $Wifi 'Wi-Fi' 'Stol kompyuterida Wi-Fi karta bo''lmasligi mumkin (USB Wi-Fi adapter)'
if ($Wifi.Count -gt 0) {
    Need-Service 'WlanSvc' 'WLAN AutoConfig'
    $upWifi = @($Wifi | Where-Object { [string]$_.Status -ne 'Disabled' })
    if ($upWifi.Count -gt 0) {
        $raw = @(netsh wlan show networks 2>$null)
        $cnt = @($raw | Where-Object { $_ -match '^\s*SSID\s+\d+\s*:' }).Count
        if ($cnt -gt 0) { Add-Check 'Wi-Fi tarmoqlar' 'OK' "Atrofda $cnt ta tarmoq ko'rinmoqda" '' }
        else { Add-Check 'Wi-Fi tarmoqlar' 'OGOH' "Birorta tarmoq ko'rinmayapti" 'Wi-Fi tugmasi (Fn), Airplane mode yoki antenna. Atrofda tarmoq bo''lmasligi ham mumkin' }
    }
}

# --- Bluetooth ---
$BtAll = @($AllDev | Where-Object { $_.PNPClass -eq 'Bluetooth' })
$BtRadio = @($BtAll | Where-Object { $_.DeviceID -notmatch '^(BTH|BTHENUM|BTHLE|BTHLEDEVICE|SWD|ROOT|{)' })
if ($BtRadio.Count -gt 0) {
    foreach ($r in $BtRadio) {
        if ($r.Status -eq 'OK') { Add-Check 'Bluetooth' 'OK' (Cut $r.Name 60) '' }
        else { Add-Check 'Bluetooth' 'XATO' ("{0} | {1}" -f (Cut $r.Name 40), (Get-ErrMeaning ([int]$r.ConfigManagerErrorCode))) '' }
    }
    $paired = @($BtAll | Where-Object { $_.DeviceID -match '^(BTHENUM|BTHLE)\\' -and $_.DeviceID -match '_[0-9A-Fa-f]{12}' }).Count
    if ($paired -gt 0) { Add-Check 'Bluetooth' 'INFO' "Ulangan/eslab qolingan qurilma yozuvlari: $paired" '' }
    Need-Service 'bthserv' 'Bluetooth Support'
} elseif ($ProblemKinds -contains 'Bluetooth') {
    Add-Check 'Bluetooth' 'XATO' "Bluetooth moduli bor, drayver yo'q" 'Ko''pincha Wi-Fi drayveri bilan birga keladi (Intel/Realtek/MediaTek)'
} else {
    Add-Check 'Bluetooth' 'YOQ' 'Bluetooth moduli topilmadi' 'Stol kompyuterlarida odatda bo''lmaydi; USB Bluetooth adapter ishlatiladi'
}

# --- Ovoz ---
$Snd = @($AllDev | Where-Object { $_.PNPClass -eq 'MEDIA' })
$Ep = @($AllDev | Where-Object { $_.PNPClass -eq 'AudioEndpoint' -and $_.Status -eq 'OK' })
$Out = @($Ep | Where-Object { $_.DeviceID -match '\{0\.0\.0\.00000000\}' })
$In = @($Ep | Where-Object { $_.DeviceID -match '\{0\.0\.1\.00000000\}' })
if ($Snd.Count -eq 0 -and -not ($ProblemKinds -contains 'Ovoz')) { Add-Check 'Ovoz karta' 'YOQ' 'Ovoz qurilmasi topilmadi' '' }
foreach ($s in $Snd) {
    if ($s.Status -ne 'OK') { Add-Check 'Ovoz karta' 'XATO' ("{0} | {1}" -f (Cut $s.Name 40), (Get-ErrMeaning ([int]$s.ConfigManagerErrorCode))) '' }
    elseif ($s.Name -match '^High Definition Audio Device$') { Add-Check 'Ovoz karta' 'OGOH' $s.Name 'Standart Microsoft drayveri: ishlaydi, lekin Realtek drayveri o''rnatilsa mikrofon/naushnik yaxshi ishlaydi' }
    else { Add-Check 'Ovoz karta' 'OK' (Cut $s.Name 60) '' }
}
if ($Out.Count -gt 0) { Add-Check 'Ovoz chiqishi' 'OK' ("{0} ta: {1}" -f $Out.Count, (Cut (($Out | ForEach-Object { $_.Name }) -join '; ') 55)) '' }
else { Add-Check 'Ovoz chiqishi' 'XATO' "Karnay/naushnik chiqishi yo'q" 'Ovoz drayverini o''rnating; HDMI monitor ovozi ham shu yerda chiqadi' }
if ($In.Count -gt 0) { Add-Check 'Mikrofon' 'OK' ("{0} ta: {1}" -f $In.Count, (Cut (($In | ForEach-Object { $_.Name }) -join '; ') 55)) '' }
else { Add-Check 'Mikrofon' 'OGOH' 'Mikrofon topilmadi' 'Stol kompyuterida mikrofon ulanmagan bo''lishi mumkin' }
Need-Service 'Audiosrv' 'Windows Audio'

# --- Video ---
$Vid = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)
foreach ($v in $Vid) {
    $res = ''
    if ($v.CurrentHorizontalResolution) { $res = " | {0}x{1}" -f $v.CurrentHorizontalResolution, $v.CurrentVerticalResolution }
    if ($v.Name -match 'Microsoft Basic (Display|Render)') { Add-Check 'Videokarta' 'XATO' ("Drayver o'rnatilmagan ({0}){1}" -f $v.Name, $res) 'Intel/AMD/NVIDIA drayverini o''rnating: ekran o''lchami, yorqinlik, tezlik shunga bog''liq' }
    elseif ($v.ConfigManagerErrorCode -and [int]$v.ConfigManagerErrorCode -ne 0) { Add-Check 'Videokarta' 'XATO' ("{0} | {1}" -f $v.Name, (Get-ErrMeaning ([int]$v.ConfigManagerErrorCode))) '' }
    else { Add-Check 'Videokarta' 'OK' ("{0}{1} | drayver {2}" -f (Cut $v.Name 38), $res, $v.DriverVersion) '' }
}

# --- Kamera ---
$Cam = @($AllDev | Where-Object { $_.PNPClass -eq 'Camera' -or ($_.PNPClass -eq 'Image' -and $_.Name -match 'cam|Camera|Webcam|Integrated|UVC|IR') })
if ($Cam.Count -gt 0) {
    foreach ($c in $Cam) {
        if ($c.Status -eq 'OK') { Add-Check 'Kamera' 'OK' (Cut $c.Name 60) '' }
        else { Add-Check 'Kamera' 'XATO' ("{0} | {1}" -f (Cut $c.Name 40), (Get-ErrMeaning ([int]$c.ConfigManagerErrorCode))) '' }
    }
} elseif ($ProblemKinds -contains 'Kamera') { Add-Check 'Kamera' 'XATO' "Kamera bor, drayver yo'q" '' }
else { Add-Check 'Kamera' 'YOQ' 'Kamera topilmadi' 'Noutbukda: Fn+kamera tugmasi, shtorka yoki BIOS da o''chirilgan bo''lishi mumkin' }

# --- Kiritish qurilmalari ---
$Kb = @($AllDev | Where-Object { $_.PNPClass -eq 'Keyboard' -and $_.Status -eq 'OK' }).Count
$Ms = @($AllDev | Where-Object { $_.PNPClass -eq 'Mouse' -and $_.Status -eq 'OK' }).Count
$Tp = @($AllDev | Where-Object { $_.PNPClass -eq 'Mouse' -and $_.Name -match 'touch|Synaptics|Elan|Precision|I2C' }).Count
$kbState = 'OK'; if ($Kb -eq 0) { $kbState = 'OGOH' }
Add-Check 'Klaviatura/sichq' $kbState ("Klaviatura: $Kb, sichqoncha/touchpad: $Ms" + $(if ($Tp -gt 0) { " (touchpad bor)" } else { '' })) ''
$Bio = @($AllDev | Where-Object { $_.PNPClass -eq 'Biometric' })
if ($Bio.Count -gt 0) { Add-Check 'Barmoq izi' $(if (@($Bio | Where-Object { $_.Status -ne 'OK' }).Count) { 'XATO' } else { 'OK' }) (Cut $Bio[0].Name 60) '' }

# --- Disklar ---
try {
    $pd = @(Get-PhysicalDisk -ErrorAction Stop)
    foreach ($d in $pd) {
        $mt = [string]$d.MediaType; if ($mt -eq 'Unspecified' -or -not $mt) { $mt = 'disk' }
        $extra = ''
        try {
            $rc = $d | Get-StorageReliabilityCounter -ErrorAction Stop
            if ($rc.Temperature) { $extra += " | {0} C" -f $rc.Temperature }
            if ($rc.Wear -ne $null -and $rc.Wear -gt 0) { $extra += " | eskirish {0}%" -f $rc.Wear }
        } catch {}
        $txt = "{0} | {1} {2} {3}{4}" -f (Cut $d.FriendlyName 32), $mt, $d.BusType, (Fmt-Size $d.Size), $extra
        $hs = [string]$d.HealthStatus
        if ($hs -eq 'Healthy') { Add-Check 'Disk' 'OK' $txt '' }
        elseif ($hs -eq 'Warning') { Add-Check 'Disk' 'OGOH' $txt 'Disk ogohlantirmoqda - zaxira oling, CrystalDiskInfo bilan tekshiring' }
        else { Add-Check 'Disk' 'XATO' "$txt | holat: $hs" 'DARHOL ZAXIRA OLING (8-bo''lim)' }
    }
} catch { Add-Check 'Disk' 'INFO' 'Get-PhysicalDisk ishlamadi' '' }
try {
    $smart = @(Get-CimInstance -Namespace root\wmi -ClassName MSStorageDriver_FailurePredictStatus -ErrorAction Stop | Where-Object { $_.PredictFailure })
    if ($smart.Count -gt 0) { Add-Check 'Disk SMART' 'XATO' 'SMART: disk tez orada buzilishi mumkin!' 'Darhol muhim fayllarni zaxiralang' }
} catch {}
$Ld = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue)
foreach ($l in $Ld) {
    if (-not $l.Size) { continue }
    $pct = [math]::Round(100 * $l.FreeSpace / $l.Size)
    $t = "{0} bo'sh {1} / {2} ({3}%)" -f $l.DeviceID, (Fmt-Size $l.FreeSpace), (Fmt-Size $l.Size), $pct
    if ($pct -lt 10 -or $l.FreeSpace -lt 5GB) { Add-Check "Disk joyi" 'OGOH' $t 'Tozalash bo''limidan foydalaning (10)' } else { Add-Check 'Disk joyi' 'OK' $t '' }
}

# --- Xotira va protsessor ---
$Ram = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction SilentlyContinue)
$RamTotal = ($Ram | Measure-Object Capacity -Sum).Sum
if (-not $RamTotal -and $CS) { $RamTotal = $CS.TotalPhysicalMemory }
$slots = 0; try { $slots = (Get-CimInstance Win32_PhysicalMemoryArray -ErrorAction Stop | Measure-Object MemoryDevices -Sum).Sum } catch {}
$sp = ($Ram | Where-Object { $_.Speed } | Select-Object -First 1).Speed
$ramTxt = "{0} ({1} ta plata{2}{3})" -f (Fmt-Size $RamTotal), $Ram.Count, $(if ($slots) { ", slot $($Ram.Count)/$slots" } else { '' }), $(if ($sp) { ", $sp MHz" } else { '' })
if ($RamTotal -lt 3.5GB) { Add-Check 'RAM' 'OGOH' $ramTxt 'Windows 10/11 uchun kamida 8 GB tavsiya etiladi' } else { Add-Check 'RAM' 'OK' $ramTxt '' }
$Cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
if ($Cpu) { Add-Check 'Protsessor' 'INFO' ("{0} | {1} yadro / {2} oqim" -f ($Cpu.Name -replace '\s+', ' ').Trim(), $Cpu.NumberOfCores, $Cpu.NumberOfLogicalProcessors) '' }

# --- Batareya ---
$Bat = @(Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue)
if ($Bat.Count -eq 0) { Add-Check 'Batareya' 'INFO' "Batareya yo'q (stol kompyuteri yoki ajratilgan)" '' }
else {
    $bt = "Zaryad {0}%" -f $Bat[0].EstimatedChargeRemaining
    $wearTxt = ''; $st = 'OK'; $hint = ''
    try {
        $des = (Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData -ErrorAction Stop | Select-Object -First 1).DesignedCapacity
        $full = (Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity -ErrorAction Stop | Select-Object -First 1).FullChargedCapacity
        if ($des -gt 0 -and $full -gt 0) {
            $h = [math]::Round(100 * $full / $des)
            $wearTxt = " | sog'ligi {0}% ({1}/{2} mWh)" -f $h, $full, $des
            if ($h -lt 50) { $st = 'XATO'; $hint = 'Batareya juda eskirgan, almashtirish kerak' }
            elseif ($h -lt 75) { $st = 'OGOH'; $hint = 'Batareya sezilarli eskirgan' }
        }
    } catch {}
    Add-Check 'Batareya' $st ($bt + $wearTxt) $hint
}

# --- Internet va vaqt ---
$gw = $null
try { $gw = (Get-NetIPConfiguration -ErrorAction Stop | Where-Object { $_.IPv4DefaultGateway } | Select-Object -First 1) } catch {}
if (-not $gw) { Add-Check 'Tarmoq' 'XATO' "Hech qaysi tarmoqqa ulanmagan (shlyuz yo'q)" 'Kabel/Wi-Fi ni ulang yoki 3-bo''lim (Internet)' }
else {
    $ip = ($gw.IPv4Address | Select-Object -First 1).IPAddress
    $g = ($gw.IPv4DefaultGateway | Select-Object -First 1).NextHop
    $gOk = Test-Connection -ComputerName $g -Count 1 -Quiet -ErrorAction SilentlyContinue
    Add-Check 'Tarmoq' $(if ($gOk) { 'OK' } else { 'OGOH' }) ("{0} | IP {1} | router {2} {3}" -f $gw.InterfaceAlias, $ip, $g, $(if ($gOk) { 'javob berdi' } else { 'javob bermadi' })) ''
}
$pingOk = (Test-Connection -ComputerName 1.1.1.1 -Count 1 -Quiet -ErrorAction SilentlyContinue) -or (Test-Connection -ComputerName 8.8.8.8 -Count 1 -Quiet -ErrorAction SilentlyContinue)
$dnsOk = $false; try { [void][System.Net.Dns]::GetHostAddresses('www.microsoft.com'); $dnsOk = $true } catch {}
$http = $null; $httpOk = $false
try { $http = Invoke-WebRequest -Uri 'http://www.msftconnecttest.com/connecttest.txt' -UseBasicParsing -TimeoutSec 8 -ErrorAction Stop; $httpOk = ($http.Content -match 'Microsoft Connect Test') } catch {}
if ($httpOk) { Add-Check 'Internet' 'OK' 'Internet ishlayapti' '' }
elseif ($http) { Add-Check 'Internet' 'OGOH' 'Javob boshqa sahifadan keldi' 'Mehmonxona/ofis Wi-Fi: brauzerda login sahifasini oching' }
elseif ($pingOk -and -not $dnsOk) { Add-Check 'Internet' 'XATO' 'Ping bor, lekin DNS ishlamayapti' '3-bo''lim -> DNS ni 1.1.1.1 ga o''rnatish' }
elseif ($pingOk) { Add-Check 'Internet' 'OGOH' 'Ping bor, lekin sayt ochilmadi' 'Proxy yoki firewall. 3-bo''lim -> tarmoqni tiklash' }
else { Add-Check 'Internet' 'XATO' "Internet yo'q" '' }

$tz = ''; try { $tz = (Get-TimeZone).Id } catch {}
if ($http -and $http.Headers['Date']) {
    try {
        $srv = [DateTimeOffset]::ParseExact(([string]$http.Headers['Date']), 'r', [Globalization.CultureInfo]::InvariantCulture).UtcDateTime
        $diff = [math]::Round(((Get-Date).ToUniversalTime() - $srv).TotalMinutes, 1)
        if ([math]::Abs($diff) -gt 2) {
            Add-Check 'Soat' 'XATO' ("Soat {0} daqiqa farq qiladi | zona: {1}" -f $diff, $tz) 'Noto''g''ri soat sabab saytlar "xavfsiz emas" deb ochilmaydi'
            Add-Fix 'Soatni internet bo''yicha to''g''rilash' 'time' ''
        } else { Add-Check 'Soat' 'OK' ("To'g'ri | zona: {0}" -f $tz) '' }
    } catch {}
} else { Add-Check 'Soat' 'INFO' ("Internetsiz tekshirib bo'lmadi | hozir: {0} | zona: {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm'), $tz) '' }
if ($tz -and $tz -notmatch 'West Asia|Ekaterinburg|Pakistan') { Add-Check 'Vaqt zonasi' 'OGOH' "Zona: $tz" "O'zbekiston uchun (UTC+05:00) Tashkent. 8-bandda o'rnatish bor" }

# --- Windows ---
if ($OS) {
    Add-Check 'Windows' 'INFO' ("{0} | {1} | build {2} | o'rnatilgan {3:yyyy-MM-dd}" -f $OS.Caption, $OS.OSArchitecture, $OS.BuildNumber, $OS.InstallDate) ''
}
try {
    $lic = Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL" -ErrorAction Stop | Select-Object -First 1
    if ($lic) {
        if ([int]$lic.LicenseStatus -eq 1) { Add-Check 'Aktivatsiya' 'OK' 'Windows faollashtirilgan' '' }
        else { Add-Check 'Aktivatsiya' 'OGOH' ("Faollashtirilmagan (holat {0})" -f $lic.LicenseStatus) 'Sozlamalar -> Activation. Litsenziya kaliti kerak' }
    }
} catch {}
try {
    $hf = Get-HotFix -ErrorAction Stop | Where-Object { $_.InstalledOn } | Sort-Object InstalledOn -Descending | Select-Object -First 1
    if ($hf) {
        $days = [int]((Get-Date) - $hf.InstalledOn).TotalDays
        $s = 'OK'; $h = ''
        if ($days -gt 60) { $s = 'OGOH'; $h = 'Windows Update ni tekshiring (6-bo''limda Update ni tiklash bor)' }
        Add-Check 'Yangilanish' $s ("Oxirgi yangilanish {0} kun oldin ({1})" -f $days, $hf.HotFixID) $h
    }
} catch {}
$pend = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
if ($pend) { Add-Check 'Qayta yuklash' 'OGOH' 'Yangilanishlar qayta yuklashni kutmoqda' 'Kompyuterni qayta yoqing' }
if ($OS -and $OS.LastBootUpTime) {
    $up = (Get-Date) - $OS.LastBootUpTime
    if ($up.TotalDays -gt 7) { Add-Check 'Ishlash vaqti' 'OGOH' ("{0} kundan beri qayta yoqilmagan" -f [int]$up.TotalDays) 'Fast Startup yoqiq bo''lsa "o''chirish" ham hisoblanmaydi (7-bo''lim)' }
}

# --- Himoya ---
try {
    $av = @(Get-CimInstance -Namespace root\SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction Stop)
    if ($av.Count -gt 0) { Add-Check 'Antivirus' 'INFO' ((($av | ForEach-Object { $_.displayName }) | Select-Object -Unique) -join ', ') '' }
    else { Add-Check 'Antivirus' 'XATO' 'Antivirus topilmadi' '' }
} catch {}
try {
    $mp = Get-MpComputerStatus -ErrorAction Stop
    if ($mp.RealTimeProtectionEnabled) {
        if ($mp.AntivirusSignatureAge -gt 7) { Add-Check 'Defender' 'OGOH' ("Bazasi {0} kun eski" -f $mp.AntivirusSignatureAge) 'Internetga ulab Windows Update qiling' }
        else { Add-Check 'Defender' 'OK' "Real vaqt himoyasi yoqiq" '' }
    } elseif ($av.Count -le 1) { Add-Check 'Defender' 'OGOH' "Real vaqt himoyasi o'chiq" 'Windows Security -> Virus protection' }
} catch {}
try {
    $fw = @(Get-NetFirewallProfile -ErrorAction Stop | Where-Object { -not $_.Enabled })
    if ($fw.Count -gt 0) { Add-Check 'Firewall' 'OGOH' ("O'chiq profillar: " + (($fw | ForEach-Object { $_.Name }) -join ', ')) '' }
} catch {}
if ($IsAdmin) {
    try {
        $bl = Get-BitLockerVolume -MountPoint 'C:' -ErrorAction Stop
        if ([string]$bl.ProtectionStatus -eq 'On') { Add-Check 'BitLocker' 'INFO' 'C: shifrlangan (BitLocker)' 'Recovery kalitini egasi saqlab qo''ygani tekshirilsin: account.microsoft.com/devices/recoverykey' }
    } catch {}
}

# --- Muammoli qurilmalar ---
if ($ProblemDev.Count -eq 0) { Add-Check 'Drayverlar' 'OK' "Drayveri yo'q yoki xato beruvchi qurilma yo'q" '' }
else {
    foreach ($d in $ProblemDev) {
        $ids = ((@($d.HardwareID) + @($d.DeviceID)) -join ' ')
        $first = (@($d.HardwareID) + @($d.DeviceID) | Select-Object -First 1)
        $code = [int]$d.ConfigManagerErrorCode
        $nm = $d.Name; if (-not $nm) { $nm = '(nomsiz qurilma)' }
        Add-Check ('! ' + (Get-DeviceKind $d)) 'XATO' ("{0} | {1} | {2}" -f (Cut $nm 34), (Get-ErrMeaning $code), (Get-Vendor $ids)) ("ID: " + (Cut $first 70))
        if ($code -eq 22) {
            Add-Fix ("O'chirilgan qurilmani yoqish: " + $nm) 'pnpenable' $d.DeviceID
        }
    }
    $needDrv = @($ProblemDev | Where-Object { [int]$_.ConfigManagerErrorCode -ne 22 })
    if ($needDrv.Count -gt 0) {
        if ($Build -ge 19041) {
            Add-Fix 'Windows o''zidagi drayverlarni qayta qidirish (pnputil /scan-devices)' 'scan' ''
        }
        $drvDir = Join-Path $UstaRoot 'drivers'
        $infs = @()
        if (Test-Path -LiteralPath $drvDir) { $infs = @(Get-ChildItem -LiteralPath $drvDir -Recurse -Filter *.inf -File -ErrorAction SilentlyContinue | Select-Object -First 1) }
        if ($infs.Count -gt 0) {
            Add-Fix "Fleshkadagi drivers papkasidan drayver o'rnatish" 'drvdir' $drvDir
        }
        Add-Fix 'Windows Update -> Optional updates (drayverlar) oynasini ochish' 'optupd' ''
        Add-Fix 'Device Manager ni ochish' 'devmgmt' ''
    }
}

# ---------------------------------------------------------------
#  Pasport uchun qo'shimcha ma'lumotlar
# ---------------------------------------------------------------
$Extra = New-Object System.Collections.Generic.List[object]
function Add-Extra([string]$title, $rows) { $Extra.Add([pscustomobject]@{ Title = $title; Rows = @($rows) }) }

if ($Mode -eq 'Pasport') {
    Write-Host ''
    Write-Host 'Pasport uchun qo''shimcha ma''lumotlar yig''ilmoqda...' -ForegroundColor Gray
    $bios = Get-CimInstance Win32_BIOS -ErrorAction SilentlyContinue
    $bb = Get-CimInstance Win32_BaseBoard -ErrorAction SilentlyContinue
    $rows = @(
        @('Kompyuter nomi', $env:COMPUTERNAME), @('Foydalanuvchi', "$env:USERDOMAIN\$env:USERNAME"),
        @('Ishlab chiqaruvchi / model', ("{0} {1}" -f $CS.Manufacturer, $CS.Model)),
        @('Seriya raqami', $bios.SerialNumber),
        @('Ona plata', ("{0} {1}" -f $bb.Manufacturer, $bb.Product)),
        @('BIOS', ("{0} {1} ({2:yyyy-MM-dd})" -f $bios.Manufacturer, $bios.SMBIOSBIOSVersion, $bios.ReleaseDate)),
        @('Windows', ("{0} {1} build {2}" -f $OS.Caption, $OS.OSArchitecture, $OS.BuildNumber)),
        @('Oxirgi yoqilgan', ("{0:yyyy-MM-dd HH:mm}" -f $OS.LastBootUpTime))
    )
    try { $fw2 = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' -ErrorAction Stop).UEFISecureBootEnabled; $rows += , @('Secure Boot', $(if ($fw2 -eq 1) { 'yoqiq (UEFI)' } else { "o'chiq" })) } catch { $rows += , @('Secure Boot', "aniqlanmadi (Legacy BIOS bo'lishi mumkin)") }
    try { $tpm = Get-CimInstance -Namespace root\cimv2\Security\MicrosoftTpm -ClassName Win32_Tpm -ErrorAction Stop; if ($tpm) { $rows += , @('TPM', ("bor, versiya {0}" -f (($tpm.SpecVersion -split ',')[0]))) } } catch {}
    Add-Extra 'Tizim' $rows

    $rows = @()
    foreach ($a in @(Get-NetAdapter -ErrorAction SilentlyContinue)) {
        $ips = ''
        try { $ips = ((Get-NetIPAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -ErrorAction Stop).IPAddress -join ', ') } catch {}
        $rows += , @($a.Name, ("{0} | {1} | MAC {2} | {3}" -f $a.InterfaceDescription, $a.Status, $a.MacAddress, $ips))
    }
    Add-Extra 'Tarmoq adapterlari' $rows

    $rows = @()
    try {
        $bs = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WER-SystemErrorReporting'; Id = 1001 } -MaxEvents 10 -ErrorAction Stop)
        foreach ($e in $bs) { $rows += , @(('{0:yyyy-MM-dd HH:mm}' -f $e.TimeCreated), (Cut (($e.Message -replace '\s+', ' ')) 160)) }
    } catch {}
    if ($rows.Count -eq 0) { $rows = @(, @('BSOD', "Ko'k ekran yozuvlari topilmadi")) }
    try {
        $kp = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 41; StartTime = (Get-Date).AddDays(-30) } -ErrorAction Stop).Count
        $rows += , @('Kutilmagan o''chishlar (30 kun)', "$kp marta (svet o'chishi, qotib qolish, BSOD)")
    } catch { $rows += , @('Kutilmagan o''chishlar (30 kun)', '0') }
    $md = @(Get-ChildItem "$env:SystemRoot\Minidump" -Filter *.dmp -ErrorAction SilentlyContinue)
    $rows += , @('Minidump fayllar', ("{0} ta ({1}\Minidump)" -f $md.Count, $env:SystemRoot))
    Add-Extra "Barqarorlik (ko'k ekran va o'chishlar)" $rows

    $rows = @()
    foreach ($r in $Ram) { $rows += , @(("{0}" -f $r.DeviceLocator), ("{0} | {1} MHz | {2} {3}" -f (Fmt-Size $r.Capacity), $r.Speed, $r.Manufacturer, ([string]$r.PartNumber).Trim())) }
    Add-Extra 'RAM platalari' $rows

    $rows = @()
    foreach ($d in @($AllDev | Where-Object { $_.PNPClass -in @('Net', 'Bluetooth', 'MEDIA', 'Display', 'Camera', 'DiskDrive', 'Biometric') -and $_.Status -eq 'OK' } | Sort-Object PNPClass, Name)) {
        $rows += , @($d.PNPClass, $d.Name)
    }
    Add-Extra 'Asosiy qurilmalar' $rows

    if ($Bat.Count -gt 0) {
        $bp = Join-Path (Get-UstaDir 'reports') ("{0}_batareya_{1}.html" -f $PcTag, (Get-Date -Format 'yyyyMMdd_HHmm'))
        & powercfg /batteryreport /output "$bp" | Out-Null
        if (Test-Path -LiteralPath $bp) { Add-Extra 'Batareya hisoboti' @(, @('Fayl', $bp)) }
    }
}

# ---------------------------------------------------------------
#  Hisobot (HTML)
# ---------------------------------------------------------------
$cOk = @($Checks | Where-Object State -eq 'OK').Count
$cWarn = @($Checks | Where-Object State -eq 'OGOH').Count
$cErr = @($Checks | Where-Object State -eq 'XATO').Count
$cNo = @($Checks | Where-Object State -eq 'YOQ').Count

$sb = New-Object System.Text.StringBuilder
$title = if ($Mode -eq 'Pasport') { 'Kompyuter pasporti' } else { 'Qurilmalar tekshiruvi' }
[void]$sb.Append('<!DOCTYPE html><html><head><meta charset="utf-8"><title>' + (Html-Enc "$title - $env:COMPUTERNAME") + '</title><style>')
[void]$sb.Append('body{font-family:Segoe UI,Arial,sans-serif;margin:24px;color:#222;background:#fafafa}h1{margin:0 0 4px}h2{margin-top:28px;border-bottom:2px solid #ddd;padding-bottom:4px}')
[void]$sb.Append('table{border-collapse:collapse;width:100%;background:#fff}td,th{border:1px solid #e3e3e3;padding:6px 8px;text-align:left;vertical-align:top;font-size:14px}th{background:#f0f0f0}')
[void]$sb.Append('.OK{background:#e7f6e7}.OGOH{background:#fff6d6}.XATO{background:#fde2e2}.YOQ{background:#f1f1f1;color:#666}.INFO{background:#fff}.h{color:#666;font-size:12px}.sum span{display:inline-block;margin-right:14px;font-weight:600}')
[void]$sb.Append('</style></head><body>')
[void]$sb.Append('<h1>' + (Html-Enc $title) + ': ' + (Html-Enc $env:COMPUTERNAME) + '</h1>')
[void]$sb.Append('<div class="h">' + (Html-Enc ("{0} {1} | {2:yyyy-MM-dd HH:mm} | USTA" -f $CS.Manufacturer, $CS.Model, (Get-Date))) + '</div>')
[void]$sb.Append('<p class="sum"><span style="color:#1a7f1a">OK: ' + $cOk + '</span><span style="color:#a07000">Ogohlantirish: ' + $cWarn + '</span><span style="color:#c00">Xato: ' + $cErr + '</span><span style="color:#666">Yo''q: ' + $cNo + '</span></p>')
[void]$sb.Append('<h2>Tekshiruv natijalari</h2><table><tr><th>Bo''lim</th><th>Holat</th><th>Tafsilot</th></tr>')
foreach ($c in $Checks) {
    $lbl = if ($c.State -eq 'YOQ') { "YO'Q" } else { $c.State }
    $h = ''; if ($c.Hint) { $h = '<div class="h">' + (Html-Enc $c.Hint) + '</div>' }
    [void]$sb.Append('<tr class="' + $c.State + '"><td>' + (Html-Enc $c.Area) + '</td><td>' + (Html-Enc $lbl) + '</td><td>' + (Html-Enc $c.Detail) + $h + '</td></tr>')
}
[void]$sb.Append('</table>')
foreach ($x in $Extra) {
    [void]$sb.Append('<h2>' + (Html-Enc $x.Title) + '</h2><table>')
    foreach ($r in $x.Rows) { [void]$sb.Append('<tr><td style="width:28%">' + (Html-Enc $r[0]) + '</td><td>' + (Html-Enc $r[1]) + '</td></tr>') }
    [void]$sb.Append('</table>')
}
[void]$sb.Append('</body></html>')

$repName = if ($Mode -eq 'Pasport') { 'pasport' } else { 'qurilmalar' }
$RepFile = Join-Path (Get-UstaDir 'reports') ("{0}_{1}_{2}.html" -f $PcTag, $repName, (Get-Date -Format 'yyyyMMdd_HHmm'))
try { [System.IO.File]::WriteAllText($RepFile, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false))) } catch {}
Write-Log ("DIAG {0}: OK={1} OGOH={2} XATO={3} YOQ={4} -> {5}" -f $Mode, $cOk, $cWarn, $cErr, $cNo, $RepFile)

Write-Host ''
Write-Host ("Natija:  OK {0}   Ogohlantirish {1}   Xato {2}   Yo'q {3}" -f $cOk, $cWarn, $cErr, $cNo) -ForegroundColor Cyan
Write-Host "Hisobot: $RepFile" -ForegroundColor Cyan
if ($Mode -eq 'Pasport' -or (Ask-YesNo 'HTML hisobotni brauzerda ochaymi?')) { Open-Path $RepFile }

# ---------------------------------------------------------------
#  Tuzatishlar
# ---------------------------------------------------------------
if ($Fixes.Count -gt 0) {
    Header 'Taklif qilinadigan tuzatishlar'
    for ($i = 0; $i -lt $Fixes.Count; $i++) { Write-Host ('{0,3}. {1}' -f ($i + 1), $Fixes[$i].Text) }
    Write-Host ''
    $in = Read-Host 'Bajarish uchun raqamlar (1,3; 999 = hammasi), Enter = o''tkazib yuborish'
    if ($in) {
        if (-not (Test-Admin)) { Write-Host "Diqqat: admin huquqi yo'q, ko'p tuzatishlar ishlamaydi." -ForegroundColor Yellow }
        foreach ($n in (Parse-Selection $in $Fixes.Count)) {
            $f = $Fixes[$n - 1]
            Write-Host ''
            Write-Host ('>> ' + $f.Text) -ForegroundColor Cyan
            Write-Log ('FIX: ' + $f.Text)
            try { Invoke-Fix $f } catch { Write-Host ('  Xato: ' + $_.Exception.Message) -ForegroundColor Red }
        }
        Write-Host ''
        Write-Host 'Tuzatishdan keyin tekshiruvni qayta ishga tushirib natijani ko''ring.' -ForegroundColor Cyan
    }
}
Pause-Enter
exit 0
