param([Parameter(Mandatory=$true)][string] $BackendRoot, [string] $PhpBinary = 'php', [switch] $ReuseFixture)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$backend = (Resolve-Path -LiteralPath $BackendRoot).Path
if (-not (Test-Path -LiteralPath (Join-Path $backend 'architecture/PHASE7_REPORT_AR.md')) -or (Test-Path -LiteralPath (Join-Path $backend '.env')) -or (Test-Path -LiteralPath (Join-Path $backend 'bootstrap/cache/config.php'))) { throw 'An isolated Phase 7 backend without .env/config cache is required.' }
if (Get-NetTCPConnection -LocalPort 8757 -State Listen -ErrorAction SilentlyContinue) { throw 'Preview port 8757 is occupied. Stop only your verified previous preview server first.' }
$artifacts = Join-Path $root '.phase7'
New-Item -ItemType Directory -Path $artifacts -Force | Out-Null
if (-not $ReuseFixture) {
    & $PhpBinary (Join-Path $root 'tool/phase7/create-http-fixtures.php') $backend
    if ($LASTEXITCODE -ne 0) { throw 'Synthetic fixture preparation failed.' }
}
$fixture = Get-Content -LiteralPath (Join-Path $backend '.phase5/phase7-http-fixture.json') -Raw | ConvertFrom-Json
$central = (Resolve-Path -LiteralPath $fixture.central).Path
$fixtureRoot = [IO.Path]::GetFullPath((Join-Path $backend '.phase5')) + [IO.Path]::DirectorySeparatorChar
if (-not $central.StartsWith($fixtureRoot, [StringComparison]::OrdinalIgnoreCase) -or (Split-Path $central -Leaf) -ne 'central.sqlite' -or (Split-Path (Split-Path $central -Parent) -Leaf) -notlike 'http-phase7-*') { throw 'Only a synthetic Phase 7 central fixture can be used.' }
$settings = @{APP_ENV='testing'; APP_DEBUG='false'; PLATFORM_MODE='platform';
    APP_KEY='base64:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';
    PLATFORM_DB_DRIVER='sqlite'; PLATFORM_DB_DATABASE=$fixture.central;
    DB_CONNECTION='mysql'; DB_DATABASE='phase7_default_must_not_open';
    CACHE_DRIVER='array'; SESSION_DRIVER='array'; MAIL_MAILER='array'; BROADCAST_DRIVER='null';
    SECURITY_CENTER_GEOLOCATION_ENABLED='false'}
$original = @{}
try {
    foreach ($key in $settings.Keys) {
        $original[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
        [Environment]::SetEnvironmentVariable($key, $settings[$key], 'Process')
    }
    $router = Join-Path $backend 'vendor/laravel/framework/src/Illuminate/Foundation/resources/server.php'
    $server = Start-Process -FilePath $PhpBinary -ArgumentList @('-S','127.0.0.1:8757',$router) -WorkingDirectory (Join-Path $backend 'public') -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $artifacts 'preview.stdout.log') -RedirectStandardError (Join-Path $artifacts 'preview.stderr.log')
    @{Pid=$server.Id; Port=8757; Central=$fixture.central; Stores=$fixture.stores} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $artifacts 'preview.json') -Encoding utf8
    Write-Output "Synthetic branding preview started on 127.0.0.1:8757; PID=$($server.Id). Metadata: .phase7/preview.json"
} finally {
    foreach ($key in $original.Keys) { [Environment]::SetEnvironmentVariable($key, $original[$key], 'Process') }
}
