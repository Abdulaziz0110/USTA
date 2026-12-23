# shaxsiy.ps1 - tools\shaxsiy papkasidagi o'zingizning vositalaringiz (kassa, recorder, PultServer va h.k.).
# Yangi fayl qo'shsangiz (.bat .cmd .exe .vbs .ps1 .pyw .py) shu ro'yxatda o'zi chiqadi.

$Dir = Join-Path $UstaRoot 'tools\shaxsiy'
$Notes = @{
    'start_recorder.vbs' = "Action Recorder (tray). DIQQAT: klaviaturani yozadi - faqat egasi roziligi bilan!"
    'action_recorder_tray.pyw' = 'Recorder manbasi (Python + pynput/pywin32/pystray kerak)'
    'PultServer.exe' = "Pult server (PyInstaller). Antivirus xato qilib bloklashi mumkin"
}

while ($true) {
    Header 'SHAXSIY VOSITALAR'
    $files = @(Get-ChildItem -LiteralPath $Dir -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -match '(?i)^\.(bat|cmd|exe|vbs|ps1|pyw|py)$' } | Sort-Object Name)
    if ($files.Count -eq 0) { Write-Host "Shaxsiy fayllar topilmadi. USTA.bat yonida tools\shaxsiy papkasini oching va ichiga .bat, .exe, .py fayllaringizni qo'ying."; Pause-Enter; exit 0 }
    for ($i = 0; $i -lt $files.Count; $i++) {
        $n = ''; if ($Notes.ContainsKey($files[$i].Name)) { $n = $Notes[$files[$i].Name] }
        Write-Host ('{0,3}. {1,-28} {2}' -f ($i + 1), (Cut $files[$i].Name 28), $n)
    }
    Write-Host '  99. Papkani ochish     0. Orqaga'
    $c = Read-Host 'Tanlang'
    if (-not $c -or $c -eq '0') { exit 0 }
    if ($c -eq '99') { Open-Path $Dir; continue }
    $s = Parse-Selection $c $files.Count
    if ($s.Count -eq 0) { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red; continue }
    $f = $files[$s[0] - 1]
    if ($f.Name -match '(?i)recorder' -and -not (Ask-YesNo 'Recorder klaviatura va sichqonchani yozadi. Kompyuter egasi rozimi?')) { continue }
    Unblock-File -LiteralPath $f.FullName -ErrorAction SilentlyContinue
    Write-Log "SHAXSIY run: $($f.Name)"
    try {
        switch -Regex ($f.Extension.ToLower()) {
            '^\.(bat|cmd)$' { Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -ArgumentList ('/c "' + $f.FullName + '"') -WorkingDirectory $Dir }
            '^\.vbs$' { Start-Process -FilePath "$env:SystemRoot\System32\wscript.exe" -ArgumentList ('"' + $f.FullName + '"') -WorkingDirectory $Dir }
            '^\.ps1$' { Start-Process -FilePath 'powershell.exe' -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + $f.FullName + '"') -WorkingDirectory $Dir }
            '^\.(pyw|py)$' {
                $py = Get-Command pyw, pythonw, py, python -ErrorAction SilentlyContinue | Select-Object -First 1
                if (-not $py) { throw 'Python topilmadi (python.org dan o''rnating)' }
                Start-Process -FilePath $py.Source -ArgumentList ('"' + $f.FullName + '"') -WorkingDirectory $Dir
            }
            default { Start-Process -FilePath $f.FullName -WorkingDirectory $Dir }
        }
        Write-Host "Ishga tushirildi: $($f.Name)" -ForegroundColor Green
    } catch { Write-Host ('Xato: ' + $_.Exception.Message) -ForegroundColor Red }
    Pause-Enter
}
