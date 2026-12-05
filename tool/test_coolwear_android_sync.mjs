import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import assert from 'node:assert/strict';

const native = readFileSync(new URL('../android/app/src/main/java/cc/saidian/saydian_app/CoolWearRingBridge.java', import.meta.url), 'utf8');
test('history reception never rewrites SDK installation-wide device configuration', () => {
  const sync = native.slice(native.indexOf('private void startSync('), native.indexOf('private void failPendingSync('));
  assert.match(sync, /helper\.setEnableGsDataTrans\(true\)/);
  assert.match(sync, /requestRingInfo\(CoolWearReadRequests\.Kind\.MIXED_INFO\)/);
  assert.match(sync, /proxy\.sendData\(new CEDevData\(3, 4\)\)/);
  assert.doesNotMatch(native, /\.(?:sendAsynInfo|sendGetMixInfo|synDevData|startPairSynData)\s*\(/);
  assert.doesNotMatch(sync, /helper\.synDevData\(\)|sendClear|unbindDevice/);
  assert.doesNotMatch(native, /main\.post\(this::completeSync\)/);
});
test('sport reader joins health stream and the deadline follows valid packets', () => {
  assert.match(native, /sportOnly && syncWindow != null && pendingSportSync == null/);
  assert.match(native, /syncWindow == null \|\| records == null/);
  assert.match(native, /syncWindow\.received\(SystemClock\.elapsedRealtime\(\)\)/);
  assert.match(native, /syncDeadline != this \|\| syncWindow == null/);
  assert.match(native, /partial\.put\("records", partialHealth\)/);
  assert.match(native, /partial\.put\("statuses", statuses\)/);
});

test('passive records are not discarded outside explicit sync or promoted to manual', () => {
  const collect = native.slice(native.indexOf('private void collectHealth('), native.indexOf('private void collectSport('));
  assert.match(collect, /if \(healthProgressWindow == null\)/);
  assert.match(collect, /record.put\("rawVersion", 2\)/);
  assert.match(collect, /emitHealthRecordWithReceipt\(record\)/);
  assert.match(native, /payload\.put\("_nativeReceipt", connectionRecordReceipts\.get/);
  const post = native.slice(native.indexOf('private void postHistoryPacket('), native.indexOf('private void collectHealth('));
  assert.match(post, /recoveryTarget\.isCurrent\(ownerTarget\)/);
  assert.match(post, /!target.equals\(connectedId\)/);
});

test('sport HR uses real SDK stream and cannot start across active history sync', () => {
  assert.match(native, /!requiresActive && \(pendingHealthSync != null \|\| pendingSportSync != null\)/);
  assert.match(native, /updateSportHeartStream\(status == K6_SEND_APP_SPORT_STRUCT.SPORT_STATUS_START/);
  assert.match(native, /functionControl.isHr_measure_button\(\)/);
  assert.match(native, /canStart \? CEBC.OPENSTATUS.OPEN : CEBC.OPENSTATUS.CLOSE/);
});

test('重复健康回包、晚到运动与共享同步窗口按真实时钟交错', async () => {
  const {mkdtempSync, writeFileSync, rmSync} = await import('node:fs');
  const {tmpdir} = await import('node:os');
  const {join} = await import('node:path');
  const {execFileSync} = await import('node:child_process');
  const {fileURLToPath} = await import('node:url');
  const directory = mkdtempSync(join(tmpdir(), 'sayring-sync-'));
  try {
    const methods = native.slice(native.indexOf('    private void collectHealth('), native.indexOf('    private void failConnect('));
    const fixture = readFileSync(new URL('./fixtures/CoolWearVerifiedSyncTest.java', import.meta.url), 'utf8');
    const file = join(directory, 'CoolWearVerifiedSyncTest.java');
    writeFileSync(file, fixture.replace('// PRODUCTION_METHODS', methods));
    const bridgeDirectory = fileURLToPath(new URL('../android/app/src/main/java/cc/saidian/saydian_app/', import.meta.url));
    const dependencies = ['CoolWearSyncWindow.java', 'CoolWearHistoryBatch.java', 'CoolWearClockSync.java', 'CoolWearReadEvidence.java'];
    execFileSync('javac', ['-encoding', 'UTF-8', '-d', directory, file, ...dependencies.map(name => join(bridgeDirectory, name))]);
    execFileSync('java', ['-ea', '-cp', directory, 'cc.saidian.saydian_app.CoolWearVerifiedSyncTest']);
  } finally { rmSync(directory, {recursive:true, force:true}); }
});
