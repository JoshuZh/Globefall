# Downloads the GodotSteam GDExtension (gitignored) into addons/godotsteam.
$version = "4.24"
$url = "https://codeberg.org/godotsteam/godotsteam/releases/download/v$version-gde/godotsteam-$version-gdextension-plugin-4.4.zip"
$root = Split-Path $PSScriptRoot -Parent
$tmp = Join-Path $env:TEMP "godotsteam-$version"
New-Item -ItemType Directory -Force $tmp | Out-Null
Invoke-WebRequest -UseBasicParsing $url -OutFile "$tmp\gs.zip"
Expand-Archive -Force "$tmp\gs.zip" "$tmp\x"
New-Item -ItemType Directory -Force "$root\addons" | Out-Null
Copy-Item -Recurse -Force "$tmp\x\addons\godotsteam" "$root\addons\"
Write-Host "GodotSteam $version installed to addons/godotsteam"
