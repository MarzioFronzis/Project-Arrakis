# Screenshot M6R: tools\m6r\shots.ps1 [viste] [tag] [larghezza provino]
param([string]$Views = '1', [string]$Tag = 'w', [int]$Side = 940, [string]$Res = '1280x720', [string]$Renderer = 'mobile')
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot); Set-Location $root
Remove-Item "test-results\m6r\${Tag}_*.png" -ErrorAction SilentlyContinue
& .tools\godot\Godot_v4.8-stable_win64_console.exe --path . --rendering-method $Renderer --resolution $Res res://scenes/m6r/sandbox.tscn -- --shots=$Views --tag=$Tag 2>$null | Select-String 'SHOT|ERROR|rror:|at:' | Select-Object -First 25 | ForEach-Object { "$_" }
& .tools\venv\Scripts\python.exe tools\sheet.py .tools\work\s.jpg 2 $Side (Get-ChildItem "test-results\m6r\${Tag}_*.png" | ForEach-Object FullName)