# Prove M6R senza finestra, in parallelo (quattro alla volta). Uso: qa.ps1 -Runs 'nome|args', ...
param([string[]]$Runs, [int]$Max = 4, [int]$Timeout = 400)
$q = [System.Collections.Queue]::new(); $Runs | ForEach-Object { $q.Enqueue($_) }
$live = @{}; $bad = 0; $t = [Diagnostics.Stopwatch]::StartNew()
while ($q.Count -or $live.Count) {
    while ($q.Count -and $live.Count -lt $Max) {
        $k = $q.Dequeue().Split('|')
        $fps = if ($k.Count -gt 2) { $k[2] } else { '60' }
        $p = Start-Process .\.tools\godot\Godot_v4.8-stable_win64_console.exe -ArgumentList (@('--headless', '--path', '.', '--fixed-fps', $fps, 'res://scenes/m6r/sandbox.tscn', '--') + $k[1].Split(' ')) -NoNewWindow -PassThru -RedirectStandardOutput ".tools\work\qa_$($k[0]).log" -RedirectStandardError ".tools\work\qa_$($k[0]).err"
        $null = $p.Handle; $live[$k[0]] = $p
    }
    Start-Sleep -Milliseconds 200
    foreach ($s in @($live.Keys)) {
        $p = $live[$s]
        if (-not $p.HasExited) { $broken = Select-String -Path ".tools\work\qa_$s.err" -Pattern 'Parse Error|Compile Error|Compilation failed' -Quiet
            if ($broken -or $t.Elapsed.TotalSeconds -gt $Timeout) {
                Get-CimInstance Win32_Process -Filter "ParentProcessId=$($p.Id)" | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
                Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; $bad++
                $(if ($broken) { "NON COMPILA $s"; $q.Clear() } else { "TIMEOUT $s" }); $p.WaitForExit(3000) | Out-Null
            } else { continue } }
        $live.Remove($s); if ($p.ExitCode) { $bad++ }
        "== $s exit $($p.ExitCode) a $([int]$t.Elapsed.TotalSeconds) s"
        Get-Content ".tools\work\qa_$s.log" | Where-Object { $_ -match '^(B0|B1|B2|C1|M6R) |^  ' }
        Get-Content ".tools\work\qa_$s.err" | Where-Object { $_ -match 'ERROR|at:' } | Select-Object -First 6
    }
}
if ($bad) { "$bad prove fallite"; exit 1 }