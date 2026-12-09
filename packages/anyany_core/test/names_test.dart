import 'dart:io';
import 'dart:typed_data';

import 'package:anyany_core/anyany_core.dart';
import 'package:test/test.dart';

/// Windows bilgisayarın NBSTAT cevabı: grup adı, iş istasyonu adı, sunucu.
Uint8List nbstatReply(int id, List<(String, int, bool)> names) {
  final b = BytesBuilder()
    ..add([id >> 8, id & 0xFF, 0x84, 0x00, 0, 0, 0, 1, 0, 0, 0, 0])
    ..add(buildNbstatQuery(id).sublist(12, 12 + 34)) // ad
    ..add([0x00, 0x21, 0x00, 0x01, 0, 0, 0, 0]);
  final rdata = BytesBuilder()..addByte(names.length);
  for (final (name, suffix, group) in names) {
    rdata
      ..add(name.padRight(15).codeUnits)
      ..addByte(suffix)
      ..add([group ? 0x84 : 0x04, 0x00]);
  }
  rdata.add(List.filled(46, 0)); // istatistik alanı
  final r = rdata.toBytes();
  b
    ..add([r.length >> 8, r.length & 0xFF])
    ..add(r);
  return b.toBytes();
}

void main() {
  test('NBSTAT sorgusu "*" adını kodlar', () {
    final q = buildNbstatQuery(0x0102);
    expect(q.sublist(0, 2), [1, 2]);
    expect(q[12], 32);
    expect(String.fromCharCodes(q.sublist(13, 15)), 'CK'); // '*' = 0x2A
    expect(q.sublist(q.length - 4), [0, 0x21, 0, 1]);
  });

  test('NBSTAT cevabından bilgisayar adı seçilir (grup değil)', () {
    final r = nbstatReply(7, [
      ('WORKGROUP', 0x00, true),
      ('MUHASEBE-PC', 0x00, false),
      ('MUHASEBE-PC', 0x20, false),
    ]);
    expect(parseNbstatResponse(r), 'MUHASEBE-PC');
    expect(parseNbstatResponse(Uint8List(4)), isNull);
  });

  test('netbiosName gerçek UDP üzerinden çalışır', () async {
    final s = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(s.close);
    s.listen((e) {
      final dg = s.receive();
      if (dg == null) return;
      final id = (dg.data[0] << 8) | dg.data[1];
      s.send(nbstatReply(id, [('NAS', 0x00, false)]), dg.address, dg.port);
    });
    expect(await netbiosName('127.0.0.1', port: s.port), 'NAS');
    // Cevap vermeyen adres: null, takılmadan.
    final silent =
        await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(silent.close);
    expect(
      await netbiosName(
        '127.0.0.1',
        port: silent.port,
        timeout: const Duration(milliseconds: 200),
      ),
      isNull,
    );
  });

  test('forEachLimited eşzamanlılığı sınırlar', () async {
    var active = 0, peak = 0;
    await forEachLimited(List.generate(40, (i) => i), 5, (_) async {
      active++;
      if (active > peak) peak = active;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      active--;
    });
    expect(peak, 5);
  });

  test('HostResult adın kaynağını JSON\'da saklar', () {
    final h = HostResult(address: '10.0.0.2', hostname: 'nas.local')
      ..nameSource = 'mDNS';
    final back = HostResult.fromJson(h.toJson());
    expect(back.hostname, 'nas.local');
    expect(back.nameSource, 'mDNS');
  });
}
