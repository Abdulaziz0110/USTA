# Bitta modulni oldindan berilgan javoblar bilan yuritadi (tests/run.ps1 chaqiradi)
param([string]$Bat, [string]$Mod, [string]$Arg, [string]$AnswerFile)
$env:USTA_BAT = $Bat; $env:USTA_HOME = (Split-Path $Bat -Parent) + '\'; $env:USTA_MOD = $Mod; $env:USTA_ARG = $Arg; $env:USTA_NOUPDATE = '1'
$global:Ans = New-Object System.Collections.Queue
if ($AnswerFile) { foreach ($x in (Get-Content -LiteralPath $AnswerFile -Encoding UTF8)) { $global:Ans.Enqueue($x) } }
function global:Read-Host { param($p) if ($global:Ans.Count -eq 0) { Write-Host "JAVOB TUGADI: $p"; exit 99 }; $a = $global:Ans.Dequeue(); Write-Host "$p >> $a"; return $a }
$boot = (Get-Content -LiteralPath $Bat | Where-Object { $_ -like 'set "USTA_BOOT=*' } | Select-Object -First 1)
$env:USTA_BOOT = $boot.Substring('set "USTA_BOOT='.Length).TrimEnd('"')
# powershell -Command kabi global doirada ishlatiladi
. ([scriptblock]::Create($env:USTA_BOOT))
