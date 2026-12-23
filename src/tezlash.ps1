# tezlash - kuchsiz kompyuter uchun sozlamalar. Eski holat yozib qo'yiladi va qaytarsa bo'ladi.
if (-not (Require-Admin)) { Pause-Enter; exit 0 }
$Save = Join-Path (Get-UstaDir 'backup') ('tezlash_{0}.txt' -f $PcTag)
$FxKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects'
function Get-Plan { if ((& powercfg.exe /getactivescheme | Out-String) -match '([0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12})') { return $Matches[1] } return '' }

function Apply-Speed {
    Header 'TEZLASHTIRISH'
    if (Ask-YesNo 'Avval tiklash nuqtasi yarataymi? (tavsiya)') { New-RestorePoint }
    # Birinchi eski qiymat saqlanib qoladi: ikki marta bosilsa ham asl holat yo'qolmaydi.
    $keep = { param($k, $v) if (-not (@(Get-Content -LiteralPath $Save -ErrorAction SilentlyContinue) -match ('^' + $k + '='))) { Add-Content -LiteralPath $Save -Value "$k=$v" -Encoding ASCII } }
    if (Ask-YesNo 'Animatsiya va soyalarni kamaytiraymi?') {
        $cur = (Get-ItemProperty -Path $FxKey -ErrorAction SilentlyContinue).VisualFXSetting
        & $keep 'FX' $cur
        if (-not (Test-Path $FxKey)) { New-Item -Path $FxKey -Force | Out-Null }
        Set-ItemProperty -Path $FxKey -Name VisualFXSetting -Value 2 -Type DWord
        Show-Result $true "Tayyor (Windows'dan chiqib kirganda seziladi)" ''
    }
    foreach ($s in @(@('WSearch', "Qidiruv indeksini to'xtataymi? (eski HDD da yengillashadi, qidiruv sekinroq bo'ladi)"), @('SysMain', "Superfetch (SysMain) ni to'xtataymi? (HDD doim 100% band bo'lsa)"))) {
        $sv = Get-CimInstance Win32_Service -Filter "Name='$($s[0])'" -ErrorAction SilentlyContinue
        if (-not $sv -or $sv.StartMode -eq 'Disabled') { continue }
        if (-not (Ask-YesNo $s[1])) { continue }
        & $keep $s[0] $sv.StartMode
        try { Set-Service -Name $s[0] -StartupType Disabled -ErrorAction Stop; Stop-Service -Name $s[0] -Force -ErrorAction SilentlyContinue; Show-Result $true "$($s[0]) to'xtatildi" '' } catch { Show-Result $false '' $_.Exception.Message }
    }
    if (Ask-YesNo "Quvvat rejasini 'Yuqori unumdorlik' qilaymi? (noutbuk batareyada tezroq o'tiradi)") {
        & $keep 'PLAN' (Get-Plan)
        & powercfg.exe /setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c 2>$null
        Show-Result ($LASTEXITCODE -eq 0) 'Tayyor' "Bu kompyuterda bunday reja yo'q"
    }
    Write-Host "Avtozagruzkani tozalash eng ko'p foyda beradi: bosh menyu, 11-band, keyin 4." -ForegroundColor Cyan
}
function Undo-Speed {
    if (-not (Test-Path -LiteralPath $Save)) { Write-Host "Bu kompyuterda saqlangan eski holat yo'q." -ForegroundColor Yellow; return }
    foreach ($l in (Get-Content -LiteralPath $Save)) {
        $k, $v = $l -split '=', 2
        switch ($k) {
            'FX' { if ($v -eq '') { Remove-ItemProperty -Path $FxKey -Name VisualFXSetting -ErrorAction SilentlyContinue } else { Set-ItemProperty -Path $FxKey -Name VisualFXSetting -Value ([int]$v) -Type DWord } }
            'PLAN' { if ($v) { & powercfg.exe /setactive $v } }
            default {
                $m = if ($v -eq 'Manual') { 'Manual' } else { 'Automatic' }
                Set-Service -Name $k -StartupType $m -ErrorAction SilentlyContinue
                if ($m -eq 'Automatic') { Start-Service -Name $k -ErrorAction SilentlyContinue }
            }
        }
    }
    Remove-Item -LiteralPath $Save -Force
    Show-Result $true 'Eski holat qaytarildi' ''
}
while ($true) {
    Header 'ESKI KOMPYUTERNI TEZLASHTIRISH'
    Write-Host '  1. Tezlashtirish (har bir qadamni alohida so''raydi)'
    Write-Host '  2. Hammasini avvalgi holatga qaytarish'
    Write-Host '  0. Orqaga'
    switch (([string](Read-Host 'Tanlang')).Trim()) {
        '1' { Apply-Speed }
        '2' { Undo-Speed }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
