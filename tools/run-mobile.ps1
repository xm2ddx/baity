param(
    [string]$Device,
    [string]$FlutterPath = (Join-Path $env:USERPROFILE 'develop\flutter-bayti\bin\flutter.bat')
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$configurationPath = Join-Path $projectRoot '.env.mobile.json'
if (-not (Test-Path -LiteralPath $configurationPath)) {
    throw 'Missing .env.mobile.json: configure SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY locally.'
}
if (-not (Test-Path -LiteralPath $FlutterPath)) {
    throw 'Flutter was not found. Supply -FlutterPath with the path to flutter.bat.'
}
$flutterArguments = @('run', "--dart-define-from-file=$configurationPath")
if ($Device) { $flutterArguments += @('-d', $Device) }
Push-Location (Join-Path $projectRoot 'apps\mobile')
try {
    & $FlutterPath @flutterArguments
    $runExitCode = $LASTEXITCODE
} finally {
    Pop-Location
}
exit $runExitCode
