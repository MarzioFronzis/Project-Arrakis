# Ricostruisce Narem e ne rende l'anteprima (quattro viste in parallelo a coppie).
$b = '.\.tools\blender\blender.exe'
$p = Start-Process $b "-b --factory-startup --python-exit-code 1 -P tools\m6r\narem_build.py" -NoNewWindow -PassThru -RedirectStandardOutput .tools\work\nb.log -RedirectStandardError .tools\work\nb.err; $null = $p.Handle
if (-not $p.WaitForExit(110000)) { 'non finito in 110 s'; Stop-Process -Id $p.Id -Force; Get-Content .tools\work\nb.log -Tail 3; exit 1 }
Select-String -Path .tools\work\nb.log, .tools\work\nb.err -Pattern 'CLOTH|HIGH|Error|line ' | ForEach-Object { $_.Line.Substring(0, [Math]::Min(160, $_.Line.Length)) }
if ($p.ExitCode) { exit 1 }
$q = foreach ($k in @(@('a', '0,40'), @('b', '180,-90'))) { $r = Start-Process $b "-b .tools\work\narem_high.blend -P tools\m6r\preview.py -- $PWD\.tools\work\n$($k[0]).png 3.4 0.86 $($k[1]) 500 860" -NoNewWindow -PassThru -RedirectStandardOutput ".tools\work\p$($k[0]).log"; $null = $r.Handle; $r }
$q | ForEach-Object { $_.WaitForExit() }
& .tools\venv\Scripts\python.exe tools\sheet.py .tools\work\s.jpg 4 500 .tools\work\na_0.png .tools\work\na_1.png .tools\work\nb_0.png .tools\work\nb_1.png