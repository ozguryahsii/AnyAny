import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anyany_core/anyany_core.dart';
import 'package:test/test.dart';

String http(String headers, [String body = '']) =>
    'HTTP/1.1 200 OK\r\n$headers\r\n\r\n$body';

Tech? find(List<Tech> l, String id) =>
    l.where((t) => t.product == id).firstOrNull;

void main() {
  group('ortak ürün listesi', () {
    test('contracts/anyany-products.json ile aynı', () {
      final file = File('../../contracts/anyany-products.json');
      final j = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      expect(j['version'], productListVersion);
      final list = (j['products']! as List).cast<Map<String, Object?>>();
      expect(list.map((p) => p['id']), knownProducts.map((p) => p.id));
      for (var i = 0; i < list.length; i++) {
        expect(list[i]['name'], knownProducts[i].name);
        expect(list[i]['aliases'], knownProducts[i].aliases);
        expect(list[i]['cpe'], knownProducts[i].cpe);
      }
    });

    test('takma adlar büyük küçük harf ve noktalamadan bağımsız', () {
      expect(matchProduct('Apache')!.id, 'apache-httpd');
      expect(matchProduct('Microsoft-IIS')!.id, 'microsoft-iis');
      expect(matchProduct('OpenSSH for Windows')!.id, 'openssh');
      expect(matchProduct('Node.JS')!.id, 'node.js');
      expect(matchProduct('cloudflare'), isNull);
    });
  });

  group('SSH', () {
    test('OpenSSH ve Ubuntu', () {
      final t = detectTechs('SSH-2.0-OpenSSH_9.6p1 Ubuntu-3ubuntu13.5\r\n');
      expect(t, [
        const Tech(
            product: 'openssh',
            name: 'OpenSSH',
            version: '9.6p1',
            distro: 'ubuntu')
      ]);
    });
    test('Debian yaması', () {
      final t = detectTechs('SSH-2.0-OpenSSH_9.2p1 Debian-2+deb12u3');
      expect(t.single.distro, 'debian');
    });
    test('Windows ve Dropbear', () {
      expect(
          detectTechs('SSH-2.0-OpenSSH_for_Windows_8.1').single.version, '8.1');
      expect(
          detectTechs('SSH-2.0-dropbear_2022.83').single,
          const Tech(
              product: 'dropbear', name: 'Dropbear SSH', version: '2022.83'));
    });
    test('MikroTik', () {
      expect(detectTechs('SSH-2.0-ROSSSH').single.product, 'mikrotik-routeros');
    });
  });

  group('HTTP başlıkları', () {
    test('Server: birden çok ürün ve dağıtım', () {
      final t =
          detectTechs(http('Server: Apache/2.4.41 (Ubuntu) OpenSSL/1.1.1f'));
      expect(find(t, 'apache-httpd')!.version, '2.4.41');
      expect(find(t, 'apache-httpd')!.distro, 'ubuntu');
      expect(find(t, 'openssl')!.version, '1.1.1f');
    });
    test('sürüm gizliyse yalnız ad', () {
      final t = detectTechs(http('Server: nginx'));
      expect(t.single, const Tech(product: 'nginx', name: 'nginx'));
    });
    test('bilinmeyen ve sürümsüz ad eklenmez', () {
      expect(detectTechs(http('Server: cloudflare')), isEmpty);
    });
    test('bilinmeyen ama sürümlü ad ham haliyle eklenir', () {
      final t = detectTechs(http('Server: Kestrel/2.1'));
      expect(t.single.product, 'Kestrel');
      expect(t.single.known, isFalse);
    });
    test('IIS, X-Powered-By, PHP dağıtım soneki', () {
      final t = detectTechs(http(
          'Server: Microsoft-IIS/10.0\r\nX-Powered-By: PHP/8.1.2-1ubuntu2.14, ASP.NET'));
      expect(find(t, 'microsoft-iis')!.version, '10.0');
      expect(find(t, 'php')!.version, '8.1.2');
      expect(find(t, 'php')!.distro, 'ubuntu');
      expect(find(t, 'asp.net')!.version, isNull);
    });
    test('Apache-Coyote sürümü Tomcat sürümü sayılmaz', () {
      final t = detectTechs(http('Server: Apache-Coyote/1.1'));
      expect(t.single,
          const Tech(product: 'apache-tomcat', name: 'Apache Tomcat'));
    });
    test('çerezler ve özel başlıklar', () {
      final t = detectTechs(http(
          'Set-Cookie: PHPSESSID=abc; path=/\r\nX-Jenkins: 2.414.3\r\nX-AspNet-Version: 4.0.30319'));
      expect(find(t, 'php'), isNotNull);
      expect(find(t, 'jenkins')!.version, '2.414.3');
      expect(find(t, 'asp.net')!.version, isNull);
    });
  });

  group('sayfa içeriği', () {
    test('WordPress, jQuery, Bootstrap', () {
      const body = '''
<html><head><title>Blog</title>
<meta name="generator" content="WordPress 6.4.2" />
<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.2/dist/css/bootstrap.min.css">
<script src="/wp-includes/js/jquery/jquery.min.js?ver=3.7.1"></script>
</head></html>''';
      final t = detectTechs(http('Server: nginx/1.24.0', body));
      expect(find(t, 'wordpress')!.version, '6.4.2');
      expect(find(t, 'jquery')!.version, '3.7.1');
      expect(find(t, 'bootstrap')!.version, '5.3.2');
      expect(find(t, 'nginx')!.version, '1.24.0');
    });
    test('ters sıralı generator ve Joomla', () {
      final t = detectTechs(http('',
          '<meta content="Joomla! - Open Source Content Management" name="generator">'));
      expect(t.single, const Tech(product: 'joomla', name: 'Joomla'));
    });
    test('Drupal sürümü', () {
      final t =
          detectTechs(http('X-Generator: Drupal 10 (https://www.drupal.org)'));
      expect(t.single.version, '10');
    });
    test('Tomcat, Elasticsearch, Grafana', () {
      expect(
          find(detectTechs(http('', '<h3>Apache Tomcat/9.0.41</h3>')),
                  'apache-tomcat')!
              .version,
          '9.0.41');
      expect(
          find(
                  detectTechs(http('',
                      '{"version" : {"number" : "7.10.2", "lucene_version":"8.7.0"}, "tagline" : "You Know, for Search"}')),
                  'elasticsearch')!
              .version,
          '7.10.2');
      expect(
          find(
                  detectTechs(http('',
                      '<title>Grafana</title><script>window.grafanaBootData = {"settings":{"buildInfo":{"version":"10.2.3"}}}</script>')),
                  'grafana')!
              .version,
          '10.2.3');
    });
    test('kelimenin geçmesi yetmez', () {
      final t = detectTechs(http('',
          '<title>MikroTik ve Grafana üzerine notlar</title><p>jquery kullanmayın</p>'));
      expect(t, isEmpty);
    });
  });

  group('karşılama satırları', () {
    test('FTP ve SMTP', () {
      expect(detectTechs('220 (vsFTPd 3.0.3)\r\n').single.version, '3.0.3');
      expect(
          detectTechs('220 ProFTPD 1.3.5e Server (Debian)').single,
          const Tech(
              product: 'proftpd',
              name: 'ProFTPD',
              version: '1.3.5e',
              distro: 'debian'));
      expect(
          detectTechs('220 mx.ornek.com ESMTP Exim 4.94.2 Ubuntu')
              .single
              .version,
          '4.94.2');
      expect(detectTechs('220 mx ESMTP Postfix (Ubuntu)').single,
          const Tech(product: 'postfix', name: 'Postfix', distro: 'ubuntu'));
      expect(
          detectTechs('220 MikroTik FTP server (MikroTik 6.48.6) ready')
              .single
              .version,
          '6.48.6');
    });
    test('IMAP/POP3 Dovecot ve Redis', () {
      expect(
          detectTechs('* OK [CAPABILITY IMAP4rev1] Dovecot (Ubuntu) ready.')
              .single
              .product,
          'dovecot');
      expect(detectTechs('-NOAUTH Authentication required.').single.product,
          'redis');
    });
  });

  group('MySQL el sıkışması', () {
    List<int> packet(String version) =>
        [0x4a, 0, 0, 0, 0x0a, ...latin1.encode(version), 0, 1, 2, 3];
    test('MariaDB ön eki atılır', () {
      final info =
          identify(3306, packet('5.5.5-10.6.12-MariaDB-0ubuntu0.22.04.1'));
      expect(
          info.techs.single,
          const Tech(
              product: 'mariadb',
              name: 'MariaDB',
              version: '10.6.12',
              distro: 'ubuntu'));
    });
    test('MySQL 8', () {
      final info = identify(3306, packet('8.0.35'));
      expect(info.name, 'mysql');
      expect(info.techs.single.version, '8.0.35');
    });
  });

  test('cleanVersion ve detectDistro', () {
    expect(cleanVersion('9.6p1'), '9.6p1');
    expect(cleanVersion('8.1.2-1ubuntu2.14'), '8.1.2');
    expect(cleanVersion('abc'), isNull);
    expect(detectDistro('el8_9'), isNull);
    expect(detectDistro('2.4.37 (Red Hat Enterprise Linux)'), 'rhel');
    expect(detectDistro('1.2.3.el8'), 'rhel');
  });

  test('JSON ile kaydedip geri okuma', () {
    const s = ServiceInfo(name: 'ssh', techs: [
      Tech(
          product: 'openssh',
          name: 'OpenSSH',
          version: '9.6p1',
          distro: 'ubuntu'),
    ]);
    final back = ServiceInfo.fromJson(
        jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>);
    expect(back.techs, s.techs);
    expect(const ServiceInfo(name: 'x').toJson().containsKey('techs'), isFalse);
  });

  group('yönlendirme izleme', () {
    String r(String loc, [String code = '301']) =>
        'HTTP/1.1 $code Moved\r\nLocation: $loc\r\n\r\n';
    final home = Uri.parse('https://ornek.com:443/');
    String? t(String loc, {Uri? from, String origin = 'ornek.com'}) =>
        redirectTarget(r(loc), from ?? home, origin: origin)?.toString();

    test('aynı host, göreli yol', () {
      expect(t('/tr/'), 'https://ornek.com/tr/');
      expect(t('https://ornek.com/giris?x=1'), 'https://ornek.com/giris?x=1');
    });
    test('www eşi ve http -> https izlenir', () {
      expect(t('https://www.ornek.com/'), 'https://www.ornek.com/');
      expect(
          t('https://ornek.com/',
              origin: 'www.ornek.com',
              from: Uri.parse('https://www.ornek.com/')),
          'https://ornek.com/');
      expect(t('https://ornek.com/', from: Uri.parse('http://ornek.com/')),
          'https://ornek.com/');
    });
    test('başka site, aynı adres ve 3xx olmayan yanıt izlenmez', () {
      expect(t('https://kotu.example/'), isNull);
      expect(t('https://cdn.ornek.com/'), isNull);
      expect(t('https://ornek.com.kotu.example/'), isNull);
      expect(t('/'), isNull);
      expect(t('ftp://ornek.com/'), isNull);
      expect(
          redirectTarget('HTTP/1.1 200 OK\r\nLocation: /x\r\n\r\n', home,
              origin: 'ornek.com'),
          isNull);
    });
  });

  test('BIG-IP sürümsüz de gösterilir', () {
    final t = detectTechs(http('Server: BigIP'));
    expect(t.single, const Tech(product: 'F5 BIG-IP', name: 'F5 BIG-IP'));
  });

  group('web adresi hedefi', () {
    test('şema ve yol atılır', () {
      final s = TargetSpec.parse('https://ornek.com/blog/yazi?id=3');
      expect(s.kind, TargetKind.singleHost);
      expect(s.host, 'ornek.com');
      expect(TargetSpec.parse('ornek.com/sayfa').host, 'ornek.com');
    });
    test('açık port tek port kontrolü olur', () {
      final s = TargetSpec.parse('https://ornek.com:8443/x');
      expect(s.kind, TargetKind.singlePort);
      expect(s.port, 8443);
      expect(TargetSpec.parse('ornek.com:8080/a').port, 8080);
      expect(TargetSpec.parse('http://10.0.0.5').host, '10.0.0.5');
    });
    test('CIDR bozulmaz', () {
      expect(TargetSpec.parse('192.168.1.0/30').kind, TargetKind.network);
    });
  });

  test('gerçek bağlantı: GET, yönlendirme ve sayfa içeriği', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <String>[];
    server.listen((s) {
      s.listen((d) {
        final req = latin1.decode(d);
        requests.add(req.split('\r\n').first);
        if (req.startsWith('GET / ')) {
          s.add(latin1.encode(
              'HTTP/1.1 302 Found\r\nServer: nginx/1.18.0\r\nLocation: /site/\r\nContent-Length: 0\r\n\r\n'));
        } else {
          s.add(latin1.encode('HTTP/1.1 200 OK\r\nServer: nginx/1.18.0\r\n\r\n'
              '<meta name="generator" content="WordPress 6.2">${'x' * 20000}'));
        }
        unawaited(s.close());
      });
    });
    // Rastgele port httpPorts'ta olmadığı için sessiz kalma yolundan GET gider.
    final info = await grabService(InternetAddress.loopbackIPv4, server.port,
        timeout: const Duration(milliseconds: 600));
    await server.close();
    expect(requests, ['GET / HTTP/1.0', 'GET /site/ HTTP/1.0']);
    expect(info.name, 'http');
    expect(find(info.techs, 'nginx')!.version, '1.18.0');
    expect(find(info.techs, 'wordpress')!.version, '6.2');
  });
}
