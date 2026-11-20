<?php
declare(strict_types=1);

// Synthetic, disposable branding fixture. Does not load .env or import SQL.
$root = realpath($argv[1] ?? '') ?: '';
if ($root === '' || !is_file($root.'/architecture/PHASE5_REPORT_AR.md')
    || is_file($root.'/.env') || is_file($root.'/bootstrap/cache/config.php')) {
    throw new RuntimeException('An isolated retail-platform backend without .env/config cache is required.');
}
foreach (['APP_ENV' => 'testing', 'PLATFORM_MODE' => 'platform', 'APP_DEBUG' => 'false',
    'APP_KEY' => 'base64:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=', 'DB_CONNECTION' => 'mysql',
    'DB_DATABASE' => 'phase7_default_must_not_open', 'CACHE_DRIVER' => 'array', 'SESSION_DRIVER' => 'array',
    'MAIL_MAILER' => 'array', 'BROADCAST_DRIVER' => 'null', 'BCRYPT_ROUNDS' => '4',
    'SECURITY_CENTER_GEOLOCATION_ENABLED' => 'false'] as $key => $value) { putenv($key.'='.$value); }
putenv('PHASE3_MYSQL_CONFIG');
require $root.'/vendor/autoload.php';
class Phase7HttpFixture extends Tests\Feature\Phase3\TenantRuntimeTest
{
    public function prepare(): array
    {
        parent::setUp();
        $this->memberships['b']->update(['role' => 'manager']);
        App\Models\Platform\PlatformUser::create(['name' => 'Fixture support', 'email' => 'support@example.test',
            'password' => 'disposable-password', 'status' => 'active', 'is_super_admin' => true]);
        $image = imagecreatetruecolor(96, 96);
        $green = imagecolorallocate($image, 0, 121, 107);
        imagefill($image, 0, 0, $green);
        imagestring($image, 5, 44, 40, 'B', imagecolorallocate($image, 255, 255, 255));
        ob_start(); imagepng($image); $logo = base64_encode(ob_get_clean()); imagedestroy($image);
        App\Models\Platform\StoreBranding::create(['store_id' => $this->stores['a']->id,
            'display_name' => 'Doctor Bike', 'customized' => false, 'primary_color' => '#6B65BD', 'secondary_color' => '#0F0F31']);
        App\Models\Platform\StoreBranding::create(['store_id' => $this->stores['b']->id,
            'display_name' => 'متجر تجريبي B', 'customized' => true, 'primary_color' => '#00796B',
            'secondary_color' => '#172B4D', 'logo_base64' => $logo, 'invoice_label' => 'متجر B - اسم الفاتورة']);
        $directory = base_path('.phase5/http-phase7-'.Illuminate\Support\Str::uuid());
        mkdir($directory, 0700, true);
        $pdo = Illuminate\Support\Facades\DB::connection('platform')->getPdo();
        $central = str_replace('\\', '/', $directory.'/central.sqlite');
        $pdo->exec('VACUUM INTO '.$pdo->quote($central));
        return ['central' => $central, 'tenants' => $this->paths,
            'stores' => array_map(fn ($store) => $store->id, $this->stores)];
    }
}
$fixture = new Phase7HttpFixture('test_colliding_product_and_user_ids_are_isolated_for_reads_and_writes');
file_put_contents($root.'/.phase5/phase7-http-fixture.json', json_encode($fixture->prepare(), JSON_THROW_ON_ERROR));
echo "Prepared disposable Phase 7 SQLite branding fixtures.\n";
