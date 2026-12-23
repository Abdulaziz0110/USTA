# printer.ps1 - Printer muammolari: navbatni tozalash, Spooler, test sahifa, standart printer.

function List-Printers {
    $p = @()
    try { $p = @(Get-CimInstance Win32_Printer -ErrorAction Stop) } catch {}
    if ($p.Count -eq 0) { Write-Host "  Printer o'rnatilmagan."; return @() }
    for ($i = 0; $i -lt $p.Count; $i++) {
        $x = $p[$i]
        $def = ''; if ($x.Default) { $def = '[STANDART]' }
        $st = if ($x.WorkOffline) { 'OFFLINE' } else { 'ishlaydi' }
        $jobs = @(Get-CimInstance Win32_PrintJob -ErrorAction SilentlyContinue | Where-Object { $_.Name -like ($x.Name + ',*') }).Count
        Write-Host ('{0,3}. {1,-40} {2,-9} navbat: {3,-3} {4}' -f ($i + 1), (Cut $x.Name 40), $st, $jobs, $def)
    }
    return $p
}

function Clear-Queue {
    if (-not (Require-Admin)) { return }
    Header 'Chop etish navbatini tozalash'
    Write-Host "Hamma printerlardagi kutayotgan hujjatlar o'chiriladi."
    if (-not (Ask-YesNo 'Davom etamizmi?')) { return }
    Stop-Service -Name Spooler -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    $dir = Join-Path $env:SystemRoot 'System32\spool\PRINTERS'
    $n = @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue).Count
    Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue | Remove-Item -Force -Recurse -ErrorAction SilentlyContinue
    Set-Service -Name Spooler -StartupType Automatic -ErrorAction SilentlyContinue
    try { Start-Service -Name Spooler -ErrorAction Stop; Show-Result $true "Navbat tozalandi ($n fayl), Spooler qayta ishga tushdi" '' }
    catch { Show-Result $false '' ('Spooler ishga tushmadi: ' + $_.Exception.Message) }
}

function Restart-Spooler {
    if (-not (Require-Admin)) { return }
    try { Restart-Service -Name Spooler -Force -ErrorAction Stop; Show-Result $true 'Spooler qayta ishga tushdi' '' }
    catch { Show-Result $false '' $_.Exception.Message }
}

function Pick-Printer {
    $p = @(List-Printers)
    if ($p.Count -eq 0) { return $null }
    $in = Read-Host 'Printer raqami (Enter = orqaga)'
    if (-not $in) { return $null }
    $sel = Parse-Selection $in $p.Count
    if ($sel.Count -eq 0) { return $null }
    return $p[$sel[0] - 1]
}

function Test-Page {
    $x = Pick-Printer
    if (-not $x) { return }
    try { $r = Invoke-CimMethod -InputObject $x -MethodName PrintTestPage -ErrorAction Stop; Show-Result ($r.ReturnValue -eq 0) "Test sahifa yuborildi: $($x.Name)" ("Xato kodi " + $r.ReturnValue) }
    catch { Show-Result $false '' $_.Exception.Message }
}

function Set-DefaultPrinter {
    $x = Pick-Printer
    if (-not $x) { return }
    try {
        Set-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Windows' -Name LegacyDefaultPrinterMode -Value 1 -ErrorAction SilentlyContinue
        $r = Invoke-CimMethod -InputObject $x -MethodName SetDefaultPrinter -ErrorAction Stop
        Show-Result ($r.ReturnValue -eq 0) "Standart printer: $($x.Name) (Windows endi o'zi almashtirmaydi)" ("Xato kodi " + $r.ReturnValue)
    } catch { Show-Result $false '' $_.Exception.Message }
}

function Set-Online {
    $x = Pick-Printer
    if (-not $x) { return }
    try { Set-CimInstance -InputObject $x -Property @{ WorkOffline = $false } -ErrorAction Stop; Show-Result $true "$($x.Name) ONLINE qilindi" '' }
    catch { Show-Result $false '' $_.Exception.Message }
}

while ($true) {
    Header 'PRINTER'
    $null = List-Printers
    Write-Host ''
    Write-Host '  1. Tiqilib qolgan navbatni tozalash (eng ko''p uchraydigan muammo)'
    Write-Host '  2. Spooler xizmatini qayta ishga tushirish'
    Write-Host '  3. Test sahifa chiqarish'
    Write-Host '  4. Standart printerni tanlash'
    Write-Host "  5. OFFLINE printerni ONLINE qilish"
    Write-Host "  6. 'Printers & scanners' oynasini ochish (yangi printer qo'shish)"
    Write-Host '  0. Orqaga'
    $c = Read-Host 'Tanlang'
    switch ($c) {
        '1' { Clear-Queue }
        '2' { Restart-Spooler }
        '3' { Test-Page }
        '4' { Set-DefaultPrinter }
        '5' { Set-Online }
        '6' { Start-Process control.exe -ArgumentList 'printers' }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
