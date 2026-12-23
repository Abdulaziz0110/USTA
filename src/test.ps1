# test.ps1 - Qurilma testlari: ekran (o'lik piksel), klaviatura, sichqoncha, kamera, ovoz.
# Ishlatilgan/yangi PC ni tekshirganda yoki do'st kompyuteridagi muammoni aniqlaganda.

$GuiOk = $true
try {
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
    Add-Type -AssemblyName System.Drawing -ErrorAction Stop
} catch { $GuiOk = $false }

function Need-Gui {
    if (-not $GuiOk) { Write-Host "Bu test grafik oyna talab qiladi (Server Core da ishlamaydi)." -ForegroundColor Yellow; return $false }
    return $true
}

function Screen-Test {
    if (-not (Need-Gui)) { return }
    Header 'Ekran testi (o''lik piksel va rang)'
    Write-Host "To'liq ekran ranglar ketma-ket ko'rsatiladi. O'lik piksel - rangi o'zgarmaydigan nuqta."
    Write-Host "SICHQONCHA bosish yoki BO'SHLIQ (Space) = keyingi rang.  ESC = chiqish." -ForegroundColor Cyan
    Pause-Enter
    try {
        $colors = @('Black', 'White', 'Red', 'Lime', 'Blue', 'Yellow', 'Cyan', 'Magenta', 'Gray')
        $script:ix = 0
        $f = New-Object System.Windows.Forms.Form
        $f.FormBorderStyle = 'None'; $f.WindowState = 'Maximized'; $f.TopMost = $true
        $f.BackColor = [System.Drawing.Color]::Black
        $f.Cursor = [System.Windows.Forms.Cursors]::Cross
        $lbl = New-Object System.Windows.Forms.Label
        $lbl.AutoSize = $false; $lbl.Dock = 'Top'; $lbl.Height = 30; $lbl.TextAlign = 'MiddleCenter'
        $lbl.ForeColor = [System.Drawing.Color]::Gray; $lbl.Text = 'Black  (1/' + $colors.Count + ')   Space/klik = keyingi, ESC = chiqish'
        $f.Controls.Add($lbl)
        $next = {
            $script:ix = ($script:ix + 1) % $colors.Count
            $f.BackColor = [System.Drawing.Color]::FromName($colors[$script:ix])
            $lbl.Text = ('{0}  ({1}/{2})' -f $colors[$script:ix], ($script:ix + 1), $colors.Count)
        }
        $f.Add_KeyDown({ if ($_.KeyCode -eq 'Escape') { $f.Close() } elseif ($_.KeyCode -eq 'Space') { & $next } })
        $f.Add_MouseDown({ & $next })
        [void]$f.ShowDialog()
        $f.Dispose()
    } catch { Write-Host ('Xato: ' + $_.Exception.Message) -ForegroundColor Red }
}

function Keyboard-Test {
    if (-not (Need-Gui)) { return }
    Header 'Klaviatura testi'
    Write-Host "Har bir tugmani bosing - bosilgani yashil bo'lib belgilanadi. Oynadagi tugma bilan yopasiz."
    Pause-Enter
    try {
        $f = New-Object System.Windows.Forms.Form
        $f.Text = 'Klaviatura testi - har tugmani bosib ko''ring'
        $f.Size = New-Object System.Drawing.Size(640, 420); $f.StartPosition = 'CenterScreen'; $f.KeyPreview = $true
        $big = New-Object System.Windows.Forms.Label
        $big.Dock = 'Top'; $big.Height = 90; $big.TextAlign = 'MiddleCenter'
        $big.Font = New-Object System.Drawing.Font('Consolas', 28, [System.Drawing.FontStyle]::Bold)
        $big.Text = 'Tugma bosing...'
        $box = New-Object System.Windows.Forms.TextBox
        $box.Multiline = $true; $box.ReadOnly = $true; $box.Dock = 'Fill'; $box.ScrollBars = 'Vertical'
        $box.Font = New-Object System.Drawing.Font('Consolas', 11)
        $btn = New-Object System.Windows.Forms.Button
        $btn.Dock = 'Bottom'; $btn.Height = 36; $btn.Text = 'Yopish'
        $btn.Add_Click({ $f.Close() })
        $script:seen = New-Object System.Collections.Generic.HashSet[string]
        $f.Add_KeyDown({
                $k = [string]$_.KeyCode
                $big.Text = $k
                if ($script:seen.Add($k)) { $box.AppendText(("{0}  (kod {1})`r`n" -f $k, [int]$_.KeyValue)) }
                $_.Handled = $true; $_.SuppressKeyPress = $true
            })
        $f.Controls.Add($box); $f.Controls.Add($big); $f.Controls.Add($btn)
        [void]$f.ShowDialog(); $f.Dispose()
        Write-Host ("Bosilgan har xil tugmalar soni: {0}" -f $script:seen.Count) -ForegroundColor Green
    } catch { Write-Host ('Xato: ' + $_.Exception.Message) -ForegroundColor Red }
}

function Mouse-Test {
    if (-not (Need-Gui)) { return }
    Header 'Sichqoncha testi'
    Write-Host "Chap/o'ng/o'rta tugma, g'ildirak va ikki marta bosishni sinang. Esc = chiqish."
    Pause-Enter
    try {
        $f = New-Object System.Windows.Forms.Form
        $f.Text = 'Sichqoncha testi - Esc = chiqish'
        $f.Size = New-Object System.Drawing.Size(560, 360); $f.StartPosition = 'CenterScreen'; $f.KeyPreview = $true
        $lbl = New-Object System.Windows.Forms.Label
        $lbl.Dock = 'Fill'; $lbl.TextAlign = 'MiddleCenter'
        $lbl.Font = New-Object System.Drawing.Font('Consolas', 14)
        $script:wheel = 0; $script:dbl = 0
        $upd = {
            $lbl.Text = ("Oxirgi: {0}`r`nG'ildirak qadami: {1}`r`nIkki marta bosish: {2}" -f $script:last, $script:wheel, $script:dbl)
        }
        $script:last = '(hali yo''q)'; & $upd
        $f.Add_MouseDown({ $script:last = ('Bosildi: ' + [string]$_.Button); & $upd })
        $f.Add_MouseDoubleClick({ $script:dbl++; $script:last = ('Ikki marta: ' + [string]$_.Button); & $upd })
        $f.Add_MouseWheel({ $script:wheel++; $script:last = ('G''ildirak ' + $(if ($_.Delta -gt 0) { 'tepaga' } else { 'pastga' })); & $upd })
        $f.Add_KeyDown({ if ($_.KeyCode -eq 'Escape') { $f.Close() } })
        $f.Controls.Add($lbl)
        [void]$f.ShowDialog(); $f.Dispose()
    } catch { Write-Host ('Xato: ' + $_.Exception.Message) -ForegroundColor Red }
}

function Launch-Builtin {
    Header "Boshqa testlar (Windows o'zining vositalari)"
    $t = @(
        @('Kamera (Windows Camera)', 'start microsoft.windows.camera:'),
        @('Ovoz yozish (mikrofon)', 'start ms-voicerecorder:'),
        @('Ovoz sozlamalari (karnay/mikrofon)', 'mmsys.cpl'),
        @('Ekran klaviaturasi (fizik klaviatura buzuq bo''lsa)', 'osk.exe'),
        @('Displey sozlamalari', 'ms-settings:display'),
        @('Bluetooth qurilmalar', 'ms-settings:bluetooth')
    )
    for ($i = 0; $i -lt $t.Count; $i++) { Write-Host ('{0,3}. {1}' -f ($i + 1), $t[$i][0]) }
    $in = Read-Host 'Raqam (Enter = orqaga)'
    if (-not $in) { return }
    foreach ($n in (Parse-Selection $in $t.Count)) {
        $cmd = $t[$n - 1][1]
        try {
            if ($cmd -like 'start *') { Start-Process ($cmd.Substring(6)) } else { Start-Process $cmd }
        } catch { Write-Host ('  Ochilmadi: ' + $t[$n - 1][0]) -ForegroundColor Red }
    }
}

while ($true) {
    Header 'QURILMA TESTLARI'
    Write-Host "  1. Ekran testi (o'lik piksel, rang)"
    Write-Host '  2. Klaviatura testi'
    Write-Host '  3. Sichqoncha testi (tugma, g''ildirak)'
    Write-Host '  4. Kamera / mikrofon / ovoz / ekran klaviaturasi'
    Write-Host '  0. Orqaga'
    $c = Read-Host 'Tanlang'
    switch ($c) {
        '1' { Screen-Test }
        '2' { Keyboard-Test }
        '3' { Mouse-Test }
        '4' { Launch-Builtin }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
