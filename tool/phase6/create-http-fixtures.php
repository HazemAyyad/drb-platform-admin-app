<?php
declare(strict_types=1);

// Synthetic local HTTP fixtures only. Never loads a real .env or imports SQL.
$root = realpath($argv[1] ?? '') ?: '';
if ($root === '' || ! is_file($root.'/architecture/PHASE5_REPORT_AR.md')
    || is_file($root.'/.env') || is_file($root.'/bootstrap/cache/config.php')) {
    throw new RuntimeException('An isolated retail-platform backend checkout without .env/config cache is required.');
}
foreach (['APP_ENV' => 'testing', 'PLATFORM_MODE' => 'platform', 'APP_DEBUG' => 'false',
    'APP_KEY' => 'base64:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=', 'DB_CONNECTION' => 'mysql',
    'DB_DATABASE' => 'phase6_default_must_not_open', 'CACHE_DRIVER' => 'array', 'SESSION_DRIVER' => 'array',
    'MAIL_MAILER' => 'array', 'BROADCAST_DRIVER' => 'null', 'BCRYPT_ROUNDS' => '4',
    'SECURITY_CENTER_GEOLOCATION_ENABLED' => 'false'] as $key => $value) { putenv($key.'='.$value); }
putenv('PHASE3_MYSQL_CONFIG');
require $root.'/vendor/autoload.php';
class Phase6HttpFixture extends Tests\Feature\Phase3\TenantRuntimeTest
{
    public function prepare(): array
    {
        parent::setUp();
        $this->memberships['b']->update(['role' => 'manager']);
        App\Models\Platform\PlatformUser::create(['name' => 'Fixture support', 'email' => 'support@example.test',
            'password' => 'disposable-password', 'status' => 'active', 'is_super_admin' => true]);
        $directory = base_path('.phase5/http-phase6-'.Illuminate\Support\Str::uuid());
        mkdir($directory, 0700, true);
        $pdo = Illuminate\Support\Facades\DB::connection('platform')->getPdo();
        $central = str_replace('\\', '/', $directory.'/central.sqlite');
        $pdo->exec('VACUUM INTO '.$pdo->quote($central));
        return ['central' => $central, 'tenants' => $this->paths,
            'stores' => array_map(fn ($store) => $store->id, $this->stores)];
    }
}
$fixture = new Phase6HttpFixture('test_colliding_product_and_user_ids_are_isolated_for_reads_and_writes');
file_put_contents($root.'/.phase5/phase6-http-fixture.json', json_encode($fixture->prepare(), JSON_THROW_ON_ERROR));
echo "Prepared disposable SQLite fixtures for local HTTP verification.\n";
