# Comando unico del progetto.
# Uso: powershell -ExecutionPolicy Bypass -File tools\godot.ps1 <setup|import|play|editor|test|shots|bench|export|check>
param([Parameter(Position = 0)][string]$Cmd = 'play', [Parameter(Position = 1)][string]$Arg = '')
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Ver = '4.8'
$Dir = Join-Path $Root '.tools\godot'
$Exe = Join-Path $Dir "Godot_v$Ver-stable_win64_console.exe"
$Rel = "https://github.com/godotengine/godot-builds/releases/download/$Ver-stable"
$ShaExe = '77434f7784af1cdec189904028a8ba1fe491c101d95eed480f9fe09d960eb33c06bd1115b03f5ad70a644315973b869296eb1cc9b8be45940b0acce4a0dd9b7a'

function Install-Engine {
    New-Item -ItemType Directory -Force $Dir | Out-Null
    New-Item -ItemType File -Force (Join-Path $Root '.tools\.gdignore'), (Join-Path $Dir '._sc_') | Out-Null
    $zip = Join-Path $Dir 'godot.zip'
    curl.exe -sSL --fail --retry 5 -o $zip "$Rel/Godot_v$Ver-stable_win64.exe.zip"
    if ($LASTEXITCODE -ne 0) { throw 'Download di Godot non riuscito' }
    if ((Get-FileHash $zip -Algorithm SHA512).Hash.ToLower() -ne $ShaExe) { throw 'Checksum di Godot non valida' }
    Expand-Archive $zip $Dir -Force
    Remove-Item $zip
}

# Avvia Godot con log su file; restituisce il processo.
function Start-Godot([string[]]$A, [string]$Log) {
    New-Item -ItemType Directory -Force (Join-Path $Root 'test-results') | Out-Null
    $p = Start-Process -FilePath $Exe -ArgumentList (@('--path', "`"$Root`"") + $A) -WorkingDirectory $Root -NoNewWindow -PassThru `
        -RedirectStandardOutput (Join-Path $Root "test-results\$Log.log") -RedirectStandardError (Join-Path $Root "test-results\$Log.err.log")
    $null = $p.Handle
    return $p
}

# Errori dello script o del motore fanno fallire la prova anche con exit code zero.
function Test-Log([string]$Log) {
    $f = @("$Root\test-results\$Log.log", "$Root\test-results\$Log.err.log") | Where-Object { Test-Path $_ }
    return @(Select-String -Path $f -Pattern 'SCRIPT ERROR|Parse Error|^ERROR:' | Select-Object -First 8)
}

function Import-Project {
    $p = Start-Godot @('--headless', '--import') 'import'
    $p.WaitForExit()
    $e = Test-Log 'import'
    if ($p.ExitCode -ne 0 -or $e.Count) { $e | ForEach-Object { $_.Line }; Write-Host "FAIL import (exit $($p.ExitCode))"; exit 1 }
    Write-Host 'PASS import'
}

if (-not (Test-Path $Exe)) { Install-Engine }

switch ($Cmd) {
    'setup' { & $Exe --version; Import-Project }
    'import' { Import-Project }
    'play' { if (-not (Test-Path "$Root\.godot")) { Import-Project }; & $Exe --path $Root }
    'editor' { & $Exe --path $Root --editor }
    'test' {
        # Le suite non condividono stato: girano in parallelo, cinque alla volta. Arg: elenco separato da virgole.
        $all = @('story', 'replay', 'worm', 'ride1', 'ride2', 'ride3', 'rideedge', 'walk10', 'vehicle', 'ui', 'streaming', 'player', 'core', 'negative')
        $run = if ($Arg) { $Arg.Split(',') } else { $all }
        $q = [System.Collections.Queue]::new(); $run | ForEach-Object { $q.Enqueue($_) }
        $live = @{}; $bad = 0; $clock = [Diagnostics.Stopwatch]::StartNew()
        while ($q.Count -or $live.Count) {
            while ($q.Count -and $live.Count -lt 5) {
                $s = $q.Dequeue()
                $live[$s] = Start-Godot @('--headless', '--fixed-fps', '60', '--', '--qa=test', "--suite=$s", "--tag=$s") "test-$s"
            }
            Start-Sleep -Milliseconds 200
            foreach ($s in @($live.Keys)) {
                if (-not $live[$s].HasExited) { continue }
                $code = $live[$s].ExitCode; $live.Remove($s)
                $e = Test-Log "test-$s"
                # La fixture negativa DEVE fallire: prova che il runner segnala gli errori.
                $ok = if ($s -eq 'negative') { $code -ne 0 } else { $code -eq 0 -and $e.Count -eq 0 }
                if (-not $ok) { $bad++ }
                Write-Host ("{0} {1} (exit {2}, {3:n0}s)" -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $s, $code, $clock.Elapsed.TotalSeconds)
                Select-String -Path "$Root\test-results\test-$s.log" -Pattern '^\s+(FAIL|INFO)' | ForEach-Object { $_.Line }
                if ($s -ne 'negative') { $e | ForEach-Object { '    ' + $_.Line } }
            }
        }
        if ($bad) { Write-Host "$bad suite fallite"; exit 1 }
        Write-Host 'Tutte le suite superate'
    }
    'shots' {
        $p = Start-Godot @('--resolution', '1280x720', '--', '--qa=shots', '--tag=shots', "--only=$Arg") 'shots'
        $p.WaitForExit(); Get-Content "$Root\test-results\shots.log" | Select-String 'SHOT|FAIL'; Test-Log 'shots' | ForEach-Object { $_.Line }
        exit $p.ExitCode
    }
    'bench' {
        # Arg: rapido (30 s per percorso) oppure vuoto (protocollo completo di docs/TESTING.md).
        $a = @('--resolution', '1280x720', '--', '--qa=bench', '--tag=bench')
        if ($Arg -eq 'rapido') { $a += '--quick=1' }
        $p = Start-Godot $a 'bench'
        $p.WaitForExit(); Get-Content "$Root\test-results\bench.log" | Select-String 'BENCH'; Test-Log 'bench' | ForEach-Object { $_.Line }
        exit $p.ExitCode
    }
    'check' {
        & (Join-Path $Root '.tools\venv\Scripts\python.exe') (Join-Path $PSScriptRoot 'check_assets.py'); exit $LASTEXITCODE
    }
    'export' {
        New-Item -ItemType Directory -Force "$Root\builds\Windows", "$Root\builds\macOS" | Out-Null
        foreach ($x in @(@('Windows Desktop', 'builds/Windows/ProjectArrakis.exe', 'export-win'), @('macOS', 'builds/macOS/ProjectArrakis.zip', 'export-mac'))) {
            $p = Start-Godot @('--headless', '--export-release', "`"$($x[0])`"", $x[1]) $x[2]
            $p.WaitForExit(); $e = Test-Log $x[2]
            $ok = $p.ExitCode -eq 0 -and $e.Count -eq 0 -and (Test-Path (Join-Path $Root $x[1]))
            Write-Host ("{0} export {1}" -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $x[0]); $e | ForEach-Object { $_.Line }
            if (-not $ok) { $script:fail = 1 }
        }
        if ($script:fail) { exit 1 }
    }
    default { Write-Host "Comando sconosciuto: $Cmd"; exit 2 }
}
