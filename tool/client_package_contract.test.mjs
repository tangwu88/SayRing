import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import crypto from 'node:crypto';

const read = path => fs.readFileSync(path, 'utf8');
const sha = path => crypto.createHash('sha256').update(fs.readFileSync(path)).digest('hex');

test('CoolWear uses the reviewed official Android SDK 1.4.1 artifact', () => {
  assert.equal(sha('android/app/libs/coolwear_bluesdk-release.aar'),
    'f9181033fc25c0eed3c5efc42aede2726b4017b4f5758037b1bc0d1121da13a1');
});

test('QRing mapping outputs are removed only in a build-local SDK copy', () => {
  assert.equal(sha('android/app/libs/qring_sdk_1.0.0.86.aar'), '1c89c4ae657e61d646669651e03d7fce4aea1e2adaf70288f9e0ecdc907927fa');
  const gradle = read('android/app/build.gradle.kts');
  assert.match(gradle, /tasks\.registering\(Zip::class\)/);
  assert.match(gradle, /filteringCharset\s*=\s*"UTF-8"/);
  assert.match(gradle, /layout\.buildDirectory\.dir\("generated\/qring-sdk"\)/);
  assert.match(gradle, /rules\.count \{ it\.trim\(\) == "-printmapping map\.txt" \} != 2/);
  assert.match(gradle, /filesMatching\("proguard\.txt"\)/);
  assert.match(gradle, /if \(line\.trim\(\) == "-printmapping map\.txt"\) "" else line/);
  assert.match(gradle, /implementation\(files\(prepareQRingSdk\.flatMap \{ it\.archiveFile \}\)\)/);
  assert.doesNotMatch(gradle, /qringSdkFile\.(write|delete)|disable.*[Ii]mmutable/);
});

test('packaging does not alter the supplied branding originals', () => {
  assert.equal(sha('assets/branding/ai-health-manager-doctor.png'), 'd57f2b5edb7ce3bed6d31cca21f47d2d2f464da9e7db19a7c36d8423219e7f3c');
  assert.equal(sha('assets/branding/saidian-brand-lockup.png'), '376bc24d9f7ea1d49f1e9b8896bc8bbd5b209d969305db480f715d181a121ebc');
  const manifest = read('pubspec.yaml');
  assert.doesNotMatch(manifest, /- assets\/branding\/saidian-brand-lockup\.png/);
  assert.doesNotMatch(manifest, /- assets\/branding\/ai-health-manager-doctor\.png/);
  assert.match(manifest, /- assets\/branding\/ai-health-manager-doctor-optimized\.png/);
  assert.ok(fs.statSync('assets/branding/ai-health-manager-doctor-optimized.png').size < fs.statSync('assets/branding/ai-health-manager-doctor.png').size);
  assert.match(read('lib/ui/pages/dashboard.dart'), /\bSaydianBrandMark\(/);
  const brandMark = 'assets/branding/saidian-brand-mark.png';
  assert.ok(read('lib/ui/brand_assets.dart').includes(`'${brandMark}'`));
  assert.ok(manifest.split('\n').some(line => line.trim() === `- ${brandMark}`));
  assert.ok(fs.statSync(brandMark).size > 0);
});

test('non-Debug packaging strips only local symbols and keeps dSYM', () => {
  const project = read('ios/Runner.xcodeproj/project.pbxproj');
  for (const id of ['249021D4217E4FDB00AE95B9', '97C147071CF9000F007C117D']) {
    const start = project.indexOf(id + ' /*');
    const block = project.slice(start, project.indexOf('\n\t\t};', start));
    assert.match(block, /ENABLE_TESTABILITY = NO;/);
    assert.match(block, /DEPLOYMENT_POSTPROCESSING = YES;/);
    assert.match(block, /STRIP_INSTALLED_PRODUCT = YES;/);
    assert.match(block, /STRIP_STYLE = "non-global";/);
  }
  const debugStart = project.indexOf('97C147061CF9000F007C117D /* Debug */ =');
  const debug = project.slice(debugStart, project.indexOf('\n\t\t};', debugStart));
  assert.doesNotMatch(debug, /DEPLOYMENT_POSTPROCESSING = YES;/);
  assert.doesNotMatch(debug, /ENABLE_TESTABILITY = NO;/);
  assert.match(project, /DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";/);
  assert.match(read('.github/workflows/ci.yml'), /-configuration Debug/);
  assert.match(read('ios/RunnerTests/RunnerTests.swift'), /@testable import Runner/);
});
