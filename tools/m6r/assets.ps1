# Ricostruisce gli asset originali M6R: assets.ps1 [narem] [rover] [worm]. Un processo alla volta: usano gia' tutti i core.
param([string[]]$What = @('narem', 'rover', 'worm'))
$b = '.\.tools\blender\blender.exe'
function Run([string[]]$A) { & $b -b @A 2>&1 | Select-String 'HIGH|LOW|TRI|BAKE|DONE|Error|line ' | ForEach-Object { "$_".Substring(0, [Math]::Min(150, "$_".Length)) } }
if ($What -contains 'narem') { Run @('--factory-startup', '--python-exit-code', '1', '-P', 'tools\m6r\narem_build.py'); Run @('.tools\work\narem_high.blend', '--python-exit-code', '1', '-P', 'tools\m6r\narem_game.py') }
if ($What -contains 'rover') { Run @('--factory-startup', '--python-exit-code', '1', '-P', 'tools\m6r\rover_build.py', '--', 'bake') }
if ($What -contains 'worm') { Run @('--factory-startup', '--python-exit-code', '1', '-P', 'tools\m6r\worm_build.py') }