# Registra piu' provini in parallelo e ne monta un foglio. Uso: film.ps1 -Runs 'nome|args', ... -From s -To s -N fotogrammi
param([string[]]$Runs, [double]$From = 1.5, [double]$To = 12, [int]$N = 24, [string]$Res = '960x540', [int]$W = 320, [int]$Fps = 30, [switch]$Sheet)
$ps = foreach ($r in $(if ($Sheet) { @() } else { $Runs })) {
    $k = $r.Split('|')
    $p = Start-Process .\.tools\godot\Godot_v4.8-stable_win64_console.exe -ArgumentList (@('--path', '.', '--rendering-method', 'mobile', '--resolution', $Res, '--write-movie', ".tools/work/film/$($k[0]).avi", '--fixed-fps', $Fps, 'res://scenes/m6r/sandbox.tscn', '--') + $k[1].Split(' ')) -NoNewWindow -PassThru -RedirectStandardOutput ".tools\work\$($k[0]).log" -RedirectStandardError ".tools\work\$($k[0]).err"
    $null = $p.Handle; $p
}
$names = @($Runs | ForEach-Object { $_.Split('|')[0] }); $t = [Diagnostics.Stopwatch]::StartNew(); $j = 0
foreach ($p in $ps) {
    $s = $names[$j++]
    while (-not $p.WaitForExit(300)) {
        $broken = Select-String -Path ".tools\work\$s.err" -Pattern 'Parse Error|Compile Error|Compilation failed' -Quiet
        if ($broken -or $t.Elapsed.TotalSeconds -gt 200) {
            Get-CimInstance Win32_Process -Filter "ParentProcessId=$($p.Id)" | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
            Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
            $(if ($broken) { "NON COMPILA $s" } else { "TIMEOUT $s" })
        }
    }
}
$py = '.\.tools\venv\Scripts\python.exe'
foreach ($r in $Runs) {
    $name = $r.Split('|')[0]
    Get-Content ".tools\work\$name.err" | Where-Object { $_ -match 'ERROR|at:' } | Select-Object -First 8
    & $py .tools\work\fr2.py ".tools\work\film\$name.avi" $From $To $N
    & $py tools\sheet.py ".tools\work\s_$name.jpg" 6 $W (Get-ChildItem .tools\work\film\q*.jpg | ForEach-Object FullName)
}