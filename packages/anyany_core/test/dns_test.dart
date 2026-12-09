import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:anyany_core/anyany_core.dart';
import 'package:test/test.dart';

/// Gerçek DNS sunucusu gibi davranan küçük UDP sunucusu. Her sorguya
/// [answer] fonksiyonunun verdiği cevabı yollar (null → hiç cevap vermez).
Future<RawDatagramSocket> fakeDns(
  Uint8List? Function(int id, Uint8List query) answer,
) async {
  final s = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  s.listen((e) {
    if (e != RawSocketEvent.read) return;
    final dg = s.receive();
    if (dg == null) return;
    final id = (dg.data[0] << 8) | dg.data[1];
    final r = answer(id, dg.data);
    if (r != null) s.send(r, dg.address, dg.port);
  });
  return s;
}

/// Sorgunun soru bölümünü kopyalayıp, sıkıştırılmış isimle cevap ekler.
Uint8List response(
  int id,
  Uint8List query, {
  int rcode = 0,
  List<(int type, List<int> rdata)> answers = const [],
}) {
  // Soru bölümü: 12. bayttan, isim + 4 bayt.
  var o = 12;
  while (query[o] != 0) {
    o += query[o] + 1;
  }
  final question = query.sublist(12, o + 5);
  final b = BytesBuilder()
    ..add([id >> 8, id & 0xFF, 0x81, 0x80 | rcode, 0, 1, 0, answers.length])
    ..add([0, 0, 0, 0])
    ..add(question);
  for (final (type, rdata) in answers) {
    b
      ..add([0xC0, 12]) // isim: sorudaki isme işaretçi
      ..add([type >> 8, type & 0xFF, 0, 1, 0, 0, 0x0E, 0x10])
      ..add([rdata.length >> 8, rdata.length & 0xFF])
      ..add(rdata);
  }
  return b.toBytes();
}

List<int> nameBytes(String name) => [
      for (final l in name.split('.')) ...[l.length, ...l.codeUnits],
      0,
    ];

void main() {
  test('sorgu paketi doğru kurulur', () {
    final q = buildDnsQuery(0x1234, 'ornek.com', DnsType.a);
    expect(q.sublist(0, 2), [0x12, 0x34]);
    expect(q.sublist(12, 12 + 11), nameBytes('ornek.com'));
    expect(() => buildDnsQuery(1, 'a..b', DnsType.a), throwsFormatException);
  });

  test('ters sorgu adı', () {
    expect(
      reverseName(InternetAddress('192.168.1.10')),
      '10.1.168.192.in-addr.arpa',
    );
    expect(reverseName(InternetAddress('::1')), startsWith('1.0.0.0.'));
  });

  test('A, CNAME, MX, TXT cevapları çözülür', () async {
    final server = await fakeDns(
      (id, q) => response(
        id,
        q,
        answers: [
          (5, nameBytes('cdn.ornek.net')),
          (1, [10, 0, 0, 7]),
          (1, [10, 0, 0, 5]),
          (15, [0, 10, ...nameBytes('mail.ornek.com')]),
          (16, [5, ...'v=spf'.codeUnits, 3, ...'1 a'.codeUnits]),
        ],
      ),
    );
    addTearDown(server.close);
    final m = await dnsQuery(
      InternetAddress.loopbackIPv4,
      'ornek.com',
      DnsType.a,
      port: server.port,
    );
    expect(m.rcode, DnsRcode.noError);
    expect(m.answers.map((r) => r.value), [
      'cdn.ornek.net',
      '10.0.0.7',
      '10.0.0.5',
      '10 mail.ornek.com',
      'v=spf1 a',
    ]);
    expect(m.answers.first.name, 'ornek.com');
    expect(m.answers.first.ttl, 3600);
  });

  test('cevap vermeyen sunucu zaman aşımına düşer', () async {
    final server = await fakeDns((_, __) => null);
    addTearDown(server.close);
    await expectLater(
      dnsQuery(
        InternetAddress.loopbackIPv4,
        'ornek.com',
        DnsType.a,
        port: server.port,
        timeout: const Duration(milliseconds: 100),
      ),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('DoH JSON cevabı çözülür', () {
    final m = parseDohJson(
      '{"Status":0,"TC":false,"Answer":['
      '{"name":"ornek.com.","type":5,"TTL":60,"data":"cdn.ornek.net."},'
      '{"name":"cdn.ornek.net.","type":1,"TTL":60,"data":"10.0.0.1"},'
      '{"name":"ornek.com.","type":16,"TTL":60,"data":"\\"v=spf1\\" \\" -all\\""}]}',
    );
    expect(m.answers.map((r) => r.value), [
      'cdn.ornek.net',
      '10.0.0.1',
      'v=spf1 -all',
    ]);
    expect(parseDohJson('{"Status":3}').rcode, DnsRcode.nxDomain);
  });

  test('cevaplar gruplanır; ulaşılamayanlar ayrı', () {
    DnsAnswer a(String n, DnsStatus s, [List<String> v = const []]) =>
        DnsAnswer(server: DnsServer(n, 'X', '1.1.1.1'), status: s, values: v);
    final same = summarizeDns([
      a('a', DnsStatus.ok, ['1.1.1.1', '2.2.2.2']),
      a('b', DnsStatus.ok, ['1.1.1.1', '2.2.2.2']),
      a('c', DnsStatus.unreachable),
    ]);
    expect(same.consistent, isTrue);
    expect(same.groups.single.answers, hasLength(2));
    expect(same.failed, hasLength(1));

    final diff = summarizeDns([
      a('a', DnsStatus.ok, ['1.1.1.1']),
      a('b', DnsStatus.notFound),
      a('c', DnsStatus.ok, ['1.1.1.1']),
      a('d', DnsStatus.ok, ['9.9.9.9']),
    ]);
    expect(diff.consistent, isFalse);
    expect(diff.groups.map((g) => g.answers.length), [2, 1, 1]);
    expect(diff.groups.last.status, DnsStatus.notFound);
  });

  test('checkDns: farklı cevap veren sunucuları ayırır', () async {
    final good = await fakeDns(
      (id, q) => response(
        id,
        q,
        answers: [
          (1, [10, 0, 0, 1]),
        ],
      ),
    );
    final nx = await fakeDns((id, q) => response(id, q, rcode: 3));
    addTearDown(good.close);
    addTearDown(nx.close);
    // Sunucu portu sabit 53 olduğundan checkDns'i değil, aynı mantığı
    // dnsQuery üzerinden doğrularız.
    final a = await dnsQuery(
      InternetAddress.loopbackIPv4,
      'x.com',
      DnsType.a,
      port: good.port,
    );
    final b = await dnsQuery(
      InternetAddress.loopbackIPv4,
      'x.com',
      DnsType.a,
      port: nx.port,
    );
    expect(a.answers.single.value, '10.0.0.1');
    expect(b.rcode, DnsRcode.nxDomain);
  });

  test('cihaz DNS\'i localhost\'u çözer, MX soramaz', () async {
    final answers = await checkDns(
      'localhost',
      DnsType.a,
      servers: const [systemDnsServer],
    ).toList();
    expect(answers.single.status, DnsStatus.ok);
    expect(answers.single.values, contains('127.0.0.1'));

    final mx = await checkDns(
      'localhost',
      DnsType.mx,
      servers: const [systemDnsServer],
    ).toList();
    expect(mx.single.status, DnsStatus.unsupported);
  });

  group('Boş IP', () {
    test('ARP çıktıları (macOS, Linux, Windows) okunur', () {
      const mac = '''
? (192.168.1.1) at 0:11:22:33:44:55 on en0 ifscope [ethernet]
? (192.168.1.7) at (incomplete) on en0 ifscope [ethernet]
? (192.168.1.255) at ff:ff:ff:ff:ff:ff on en0 ifscope [ethernet]
? (224.0.0.251) at 1:0:5e:0:0:fb on en0 ifscope permanent [ethernet]
''';
      const linux = '''
192.168.1.20 dev eth0 lladdr aa:bb:cc:dd:ee:01 REACHABLE
192.168.1.21 dev eth0  FAILED
192.168.1.22 dev eth0 lladdr aa:bb:cc:dd:ee:02 STALE
''';
      const windows = '''
Interface: 192.168.1.50 --- 0x5
  Internet Address      Physical Address      Type
  192.168.1.1           00-11-22-33-44-55     dynamic
  192.168.1.255         ff-ff-ff-ff-ff-ff     static
''';
      expect(parseArpTable(mac), {'192.168.1.1'});
      expect(parseArpTable(linux), {'192.168.1.20', '192.168.1.22'});
      expect(parseArpTable(windows), {'192.168.1.1'});
    });

    test('yanıt verenler ve ARP\'takiler boş sayılmaz; aralıklar toplanır', () {
      final spec = TargetSpec.parse('10.0.0.0/28'); // .1 – .14
      final r = computeFreeIps(
        addresses: spec.addresses,
        responding: ['10.0.0.1', '10.0.0.5'],
        arpTable: {'10.0.0.6', '192.168.9.9'},
        answeredByName: {'10.0.0.9'},
        names: {'10.0.0.9': const DeviceName('yazici.local', NameSource.mdns)},
      );
      expect(r.checked, 14);
      expect(r.responding.map((a) => '$a'), ['10.0.0.1', '10.0.0.5']);
      expect(r.silent.map((a) => '$a'), ['10.0.0.6', '10.0.0.9']);
      expect(r.free, hasLength(10));
      expect(r.freeRanges.map((x) => '$x'), [
        '10.0.0.2 – 10.0.0.4',
        '10.0.0.7 – 10.0.0.8',
        '10.0.0.10 – 10.0.0.14',
      ]);
      expect(r.names['10.0.0.9']!.name, 'yazici.local');
      expect(r.arpChecked, isTrue);
    });
  });
}
