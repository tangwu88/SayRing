import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' as hashes;
import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saydian_app/services/ring_firmware.dart';

const _device = RingFirmwareIdentity(
  platform: 'ios',
  transport: 'qring',
  model: 'R8',
  hardware: 'labA',
  version: '1.0',
  battery: 80,
);
const _id = 'synthetic-id';
const _channel = MethodChannel('cc.saidian.ring/qring/commands');
const _transport = QringIosFirmwareTransport();
const _tick = Duration(milliseconds: 400);
final _bytes = Uint8List.fromList([3, 1, 4]);

Future<RingFirmwarePackage> _signedFixture() async {
  final ed = Ed25519();
  final key = await ed.newKeyPair();
  final now = DateTime.utc(2026, 12, 13);
  final body = utf8.encode(
    jsonEncode({
      ..._device.query(1377),
      'product': 'say-ring',
      'id': '24d0b7d2-0214-4131-953f-c2e389dbd101',
      'version': '1.1',
      'sha256': hashes.sha256.convert(_bytes).toString(),
      'bytes': _bytes.length,
      'minBattery': 30,
      'minBuild': 1377,
      'expiresAt': now.add(const Duration(minutes: 5)).toIso8601String(),
    }),
  );
  final signature = await ed.sign(body, keyPair: key);
  final result = await RingFirmwarePackage.verify(
    envelope: {
      'available': true,
      'payload': base64Url.encode(body),
      'signature': base64Url.encode(signature.bytes),
    },
    device: _device,
    build: 1377,
    encodedPublicKey: base64Url.encode((await key.extractPublicKey()).bytes),
    now: now,
  );
  return result!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late RingFirmwarePackage release;
  setUpAll(() async {
    release = await _signedFixture();
  });
  tearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  test('fresh identity must agree with the device package family', () async {
    final calls = <MethodCall>[];
    final response = <String, Object>{..._device.query(1377), 'battery': 80};
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      return response;
    });
    final result = await _transport.identify(_id, fresh: true);
    expect(result?.packageModel, 'R21');
    expect(calls.single.method, 'ringFirmwareIdentity');
    expect(calls.single.arguments, {'expectedDeviceId': _id, 'fresh': true});
    response['packageModel'] = 'HR05';
    expect(await _transport.identify(_id), isNull);
    response['packageModel'] = 'R21';
    response.remove('hardware');
    expect(await _transport.identify(_id), isNull);
    expect(release.accepts(_bytes), isTrue);
    expect(release.accepts(Uint8List.fromList([3, 1, 5])), isFalse);
    expect(release.accepts(Uint8List.fromList([3, 1])), isFalse);
  });

  testWidgets('progress is scoped and cannot complete the SDK transfer', (
    tester,
  ) async {
    final terminal = Completer<void>();
    final transfers = <Map>[];
    final polls = <Map>[];
    final readings = [-1, 0, 46, 46, 12, 101, 100];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      if (call.method == 'ringFirmwareTransfer') {
        transfers.add(call.arguments as Map);
        await terminal.future;
        return null;
      }
      polls.add(call.arguments as Map);
      return readings[polls.length - 1];
    });
    final progress = <int>[];
    var finished = false;
    final transfer = _transport
        .send(_id, release, _bytes, onProgress: progress.add)
        .whenComplete(() => finished = true);
    for (final _ in readings) {
      await tester.pump(_tick);
    }
    final request = transfers.single;
    expect(request['data'], _bytes);
    expect(request['sha256'], release.sha256);
    expect(request['minBattery'], 30);
    expect(request['packageModel'], 'R21');
    expect(request['expectedDeviceId'], _id);
    expect(request['operationId'], isNotEmpty);
    expect(polls, hasLength(readings.length));
    expect(
      polls,
      everyElement(
        equals({
          'expectedDeviceId': _id,
          'operationId': request['operationId'],
        }),
      ),
    );
    expect(progress, [0, 46, 100]);
    expect(finished, isFalse);
    terminal.complete();
    await tester.pump();
    await transfer;
    await tester.pump(_tick);
    expect(polls, hasLength(readings.length));
  });

  testWidgets(
    'interruption cancels polling and a late reply cannot affect retry',
    (tester) async {
      final first = Completer<void>();
      final lateProgress = Completer<int>();
      final attempts = <String>[];
      var polls = 0;
      messenger.setMockMethodCallHandler(_channel, (call) async {
        if (call.method == 'ringFirmwareTransfer') {
          attempts.add(call.arguments['operationId'] as String);
          if (attempts.length == 1) {
            await first.future;
            throw PlatformException(code: 'LINK_LOST');
          }
          return null;
        }
        polls++;
        return lateProgress.future;
      });
      final progress = <int>[];
      final failure = expectLater(
        _transport.send(_id, release, _bytes, onProgress: progress.add),
        throwsA(
          isA<PlatformException>().having((e) => e.code, 'code', 'LINK_LOST'),
        ),
      );
      await tester.pump(_tick);
      await tester.pump(_tick);
      expect(polls, 1);
      first.complete();
      await tester.pump();
      await failure;
      await tester.pump(_tick);
      expect(attempts, hasLength(1));
      final retry = _transport.send(
        _id,
        release,
        _bytes,
        onProgress: progress.add,
      );
      await tester.pump();
      await retry;
      lateProgress.complete(99);
      await tester.pump(const Duration(seconds: 3));
      expect(progress, isEmpty);
      expect(polls, 1);
      expect(attempts.toSet(), hasLength(2));
    },
  );

  testWidgets('a stalled transfer times out without replaying the payload', (
    tester,
  ) async {
    final stalled = Completer<void>();
    var requests = 0;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      requests++;
      return stalled.future;
    });
    final failure = expectLater(
      _transport.send(_id, release, _bytes),
      throwsA(isA<TimeoutException>()),
    );
    await tester.pump(const Duration(minutes: 7));
    await failure;
    stalled.complete();
    await tester.pump(const Duration(minutes: 1));
    expect(requests, 1);
  });
}
