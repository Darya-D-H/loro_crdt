import 'dart:math';
import 'dart:typed_data';

import 'package:loro_crdt/loro_crdt.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// Recomputes the checksum of an update. An attacker can do the same.
void reseal(Uint8List u) => ByteData.sublistView(u).setUint32(
  16,
  _xxh32(Uint8List.sublistView(u, 20), 0x4f524f4c), // "LORO"
  Endian.little,
);

int _xxh32(Uint8List b, int seed) {
  const p1 = 2654435761, p2 = 2246822519, p3 = 3266489917;
  const p4 = 668265263, p5 = 374761393;
  int u(int x) => x & 0xffffffff;
  int rotl(int x, int n) => u(x << n) | (x >> (32 - n));
  final d = ByteData.sublistView(b);
  var i = 0, h = u(seed + p5);
  if (b.length >= 16) {
    final v = [u(seed + p1 + p2), u(seed + p2), seed, u(seed - p1)];
    for (; i + 16 <= b.length; i += 16) {
      for (var k = 0; k < 4; k++) {
        final word = d.getUint32(i + 4 * k, Endian.little);
        v[k] = u(rotl(u(v[k] + word * p2), 13) * p1);
      }
    }
    h = u(rotl(v[0], 1) + rotl(v[1], 7) + rotl(v[2], 12) + rotl(v[3], 18));
  }
  h = u(h + b.length);
  for (; i + 4 <= b.length; i += 4) {
    h = u(rotl(u(h + d.getUint32(i, Endian.little) * p3), 17) * p4);
  }
  for (; i < b.length; i++) {
    h = u(rotl(u(h + b[i] * p5), 11) * p1);
  }
  h = u((h ^ (h >> 15)) * p2);
  h = u((h ^ (h >> 13)) * p3);
  return h ^ (h >> 16);
}

void main() {
  setUpLoro();

  test(
    '2,000 damaged updates with valid checksums leave the document usable',
    () {
      final evil = LoroDoc()..peerId = '666';
      final elements = evil.getMap('elements');
      elements.setContainer('e1', LoroMap())
        ..set('type', 'stroke')
        ..set('points', [1, 2, 3, 4]);
      elements
          .setContainer('e2', LoroMap())
          .setContainer('text', LoroText())
          .insert(0, 'abc');
      evil.commit();
      final good = evil.exportUpdates();
      final resealed = Uint8List.fromList(good);
      reseal(resealed);
      expect(resealed, good, reason: 'wrong checksum');

      final r = Random(1);
      final failures = <String>[];
      for (var i = 0; i < 2000; i++) {
        final bad = Uint8List.fromList(good);
        for (var n = 1 + r.nextInt(3); n > 0; n--) {
          bad[20 + r.nextInt(bad.length - 20)] = r.nextInt(256);
        }
        reseal(bad);
        final doc = LoroDoc()..peerId = '2';
        try {
          doc.import(bad);
        } on LoroException {
          // Rejecting it is fine. The document must still work.
        }
        try {
          doc.getText('note').insert(0, 'hi');
          doc.commit();
          final late = LoroDoc()..import(doc.exportUpdates());
          expect(late.toJson(), doc.toJson());
        } catch (e) {
          failures.add('$i: $e');
        }
      }
      expect(failures, isEmpty);
    },
    testOn: 'vm',
  );
}
