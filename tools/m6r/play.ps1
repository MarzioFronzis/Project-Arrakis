# Avvia la prova artistica M6R-A dal sorgente.
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
& "$root\.tools\godot\Godot_v4.8-stable_win64_console.exe" --path $root --rendering-method mobile res://scenes/m6r/sandbox.tscn