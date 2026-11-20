param([Parameter(Mandatory=$true)][string] $BackendRoot, [string] $PhpBinary = 'php')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$backend = (Resolve-Path -LiteralPath $BackendRoot).Path
if (Get-NetTCPConnection -LocalPort 8757 -State Listen -ErrorAction SilentlyContinue) { throw 'Local test port 8757 is occupied.' }
& $PhpBinary (Join-Path $root 'tool/phase6/create-http-fixtures.php') $backend
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$fixture = Get-Content -LiteralPath (Join-Path $backend '.phase5/phase6-http-fixture.json') -Raw | ConvertFrom-Json
$settings = @{
    APP_ENV='testing'; APP_DEBUG='false'; PLATFORM_MODE='platform';
    APP_KEY='base64:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';
    PLATFORM_DB_DRIVER='sqlite'; PLATFORM_DB_DATABASE=$fixture.central;
    DB_CONNECTION='mysql'; DB_DATABASE='phase6_default_must_not_open';
    CACHE_DRIVER='array'; SESSION_DRIVER='array'; MAIL_MAILER='array'; BROADCAST_DRIVER='null';
    SECURITY_CENTER_GEOLOCATION_ENABLED='false'
}
$original = @{}
$server = $null
$router = Join-Path $backend 'vendor/laravel/framework/src/Illuminate/Foundation/resources/server.php'
Push-Location $root
try {
    foreach ($key in $settings.Keys) {
        $original[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
        [Environment]::SetEnvironmentVariable($key, $settings[$key], 'Process')
    }
    $server = Start-Process -FilePath $PhpBinary -ArgumentList @('-S','127.0.0.1:8757',$router) -WorkingDirectory (Join-Path $backend 'public') -WindowStyle Hidden -PassThru
    for ($attempt=0; $attempt -lt 30; $attempt++) {
        if (Get-NetTCPConnection -LocalPort 8757 -State Listen -ErrorAction SilentlyContinue) { break }
        Start-Sleep -Milliseconds 100
    }
    & flutter test --no-pub test/platform/laravel_http_contract_test.dart --dart-define=RETAIL_LIVE_HTTP_TEST=true --reporter expanded
    $code = $LASTEXITCODE
} finally {
    if ($server -and -not $server.HasExited) {
        $process = Get-CimInstance Win32_Process -Filter ('ProcessId = '+$server.Id)
        if ($process.CommandLine.Contains('127.0.0.1:8757') -and $process.CommandLine.Contains('server.php')) { Stop-Process -Id $server.Id }
    }
    foreach ($key in $original.Keys) { [Environment]::SetEnvironmentVariable($key, $original[$key], 'Process') }
    Pop-Location
}
exit $code
