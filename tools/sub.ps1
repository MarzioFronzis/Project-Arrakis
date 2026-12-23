# Sostituzioni testuali con verifica: . tools\sub.ps1; Sub file @(vecchio, nuovo, ...)
function Sub($f, $pairs) {
    $t = [IO.File]::ReadAllText("$PWD\$f").Replace("`r`n", "`n")
    for ($i = 0; $i -lt $pairs.Count; $i += 2) {
        $a = $pairs[$i].Replace("`r`n", "`n")
        if (-not $t.Contains($a)) { "MANCA in ${f}: $a" }
        $t = $t.Replace($a, $pairs[$i + 1].Replace("`r`n", "`n"))
    }
    [IO.File]::WriteAllText("$PWD\$f", $t, (New-Object Text.UTF8Encoding $false))
}