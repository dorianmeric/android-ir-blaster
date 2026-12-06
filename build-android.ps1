# Builds the signed Android release APK.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$env:JAVA_HOME = 'C:\Program Files\Java\jdk-21'

if (-not (Test-Path 'assets/db/irblaster.sqlite')) {
    py tools/build_ir_db.py
}

flutter build apk --release --no-tree-shake-icons
