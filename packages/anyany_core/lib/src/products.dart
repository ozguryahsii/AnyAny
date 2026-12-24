/// AnyAny ile VulneMobil'in ortak ürün listesi.
///
/// contracts/anyany-products.json dosyasından üretildi; ikisi aynı kalmalı
/// (test/products_test.dart kontrol eder). Liste VulneMobil'deki
/// contracts/anyany-products.json ile aynıdır.
library;

class KnownProduct {
  const KnownProduct(this.id, this.name, this.aliases, this.cpe);

  /// VulneMobil bağlantısındaki `urun` değeri.
  final String id;

  /// Ekranda gösterilecek ad.
  final String name;
  final List<String> aliases;
  final String cpe;
}

const productListVersion = 1;

const knownProducts = <KnownProduct>[
  KnownProduct('nginx', 'nginx', ['nginx', 'openresty', 'nginx open source'],
      'cpe:2.3:a:f5:nginx'),
  KnownProduct(
      'apache-httpd',
      'Apache HTTP Server',
      ['apache-httpd', 'apache', 'httpd', 'apache2', 'apache http server'],
      'cpe:2.3:a:apache:http_server'),
  KnownProduct(
      'microsoft-iis',
      'Microsoft IIS',
      ['microsoft-iis', 'iis server', 'iis', 'internet information services'],
      'cpe:2.3:a:microsoft:internet_information_services'),
  KnownProduct('apache-tomcat', 'Apache Tomcat',
      ['apache-tomcat', 'tomcat', 'apache-coyote'], 'cpe:2.3:a:apache:tomcat'),
  KnownProduct(
      'lighttpd', 'lighttpd', ['lighttpd'], 'cpe:2.3:a:lighttpd:lighttpd'),
  KnownProduct('caddy', 'Caddy', ['caddy'], 'cpe:2.3:a:caddyserver:caddy'),
  KnownProduct('openssh', 'OpenSSH', ['openssh', 'openssh_for_windows'],
      'cpe:2.3:a:openbsd:openssh'),
  KnownProduct('dropbear', 'Dropbear SSH', ['dropbear', 'dropbear_ssh'],
      'cpe:2.3:a:dropbear_ssh_project:dropbear_ssh'),
  KnownProduct(
      'vsftpd', 'vsftpd', ['vsftpd'], 'cpe:2.3:a:vsftpd_project:vsftpd'),
  KnownProduct('proftpd', 'ProFTPD', ['proftpd'], 'cpe:2.3:a:proftpd:proftpd'),
  KnownProduct('pure-ftpd', 'Pure-FTPd', ['pure-ftpd', 'pureftpd'],
      'cpe:2.3:a:pureftpd:pure-ftpd'),
  KnownProduct('exim', 'Exim', ['exim'], 'cpe:2.3:a:exim:exim'),
  KnownProduct('postfix', 'Postfix', ['postfix', 'postfix smtpd'],
      'cpe:2.3:a:postfix:postfix'),
  KnownProduct('dovecot', 'Dovecot', ['dovecot'], 'cpe:2.3:a:dovecot:dovecot'),
  KnownProduct(
      'mysql',
      'MySQL',
      ['mysql', 'mysql server', 'mysql community server'],
      'cpe:2.3:a:oracle:mysql'),
  KnownProduct('mariadb', 'MariaDB', ['mariadb', 'mariadb server'],
      'cpe:2.3:a:mariadb:mariadb'),
  KnownProduct('postgresql', 'PostgreSQL', ['postgresql', 'postgres'],
      'cpe:2.3:a:postgresql:postgresql'),
  KnownProduct(
      'redis',
      'Redis',
      ['redis', 'redis key-value store', 'redis server'],
      'cpe:2.3:a:redis:redis'),
  KnownProduct('mongodb', 'MongoDB', ['mongodb', 'mongod', 'mongodb server'],
      'cpe:2.3:a:mongodb:mongodb'),
  KnownProduct('elasticsearch', 'Elasticsearch', ['elasticsearch', 'elastic'],
      'cpe:2.3:a:elastic:elasticsearch'),
  KnownProduct(
      'memcached', 'Memcached', ['memcached'], 'cpe:2.3:a:memcached:memcached'),
  KnownProduct('rabbitmq', 'RabbitMQ', ['rabbitmq', 'rabbitmq-server'],
      'cpe:2.3:a:vmware:rabbitmq'),
  KnownProduct('php', 'PHP', ['php', 'php-fpm'], 'cpe:2.3:a:php:php'),
  KnownProduct('asp.net', 'ASP.NET', ['asp.net', 'asp.net core', 'aspnet'],
      'cpe:2.3:a:microsoft:asp.net_core'),
  KnownProduct('express', 'Express', ['express', 'expressjs', 'express.js'],
      'cpe:2.3:a:openjsf:express'),
  KnownProduct('node.js', 'Node.js', ['node.js', 'node', 'nodejs'],
      'cpe:2.3:a:nodejs:node.js'),
  KnownProduct('wordpress', 'WordPress', ['wordpress', 'wp'],
      'cpe:2.3:a:wordpress:wordpress'),
  KnownProduct(
      'drupal', 'Drupal', ['drupal', 'drupal core'], 'cpe:2.3:a:drupal:drupal'),
  KnownProduct('joomla', 'Joomla', ['joomla', 'joomla cms'],
      'cpe:2.3:a:joomla:joomla\\!'),
  KnownProduct('jquery', 'jQuery', ['jquery'], 'cpe:2.3:a:jquery:jquery'),
  KnownProduct('bootstrap', 'Bootstrap', ['bootstrap', 'twitter bootstrap'],
      'cpe:2.3:a:getbootstrap:bootstrap'),
  KnownProduct('openssl', 'OpenSSL', ['openssl'], 'cpe:2.3:a:openssl:openssl'),
  KnownProduct('grafana', 'Grafana', ['grafana'], 'cpe:2.3:a:grafana:grafana'),
  KnownProduct('jenkins', 'Jenkins', ['jenkins'], 'cpe:2.3:a:jenkins:jenkins'),
  KnownProduct('gitlab', 'GitLab', ['gitlab', 'gitlab-ce', 'gitlab-ee'],
      'cpe:2.3:a:gitlab:gitlab'),
  KnownProduct('vmware-esxi', 'VMware ESXi', ['vmware-esxi', 'esxi', 'esx'],
      'cpe:2.3:o:vmware:esxi'),
  KnownProduct('fortios', 'FortiOS', ['fortios', 'fortigate', 'fortinet'],
      'cpe:2.3:o:fortinet:fortios'),
  KnownProduct(
      'mikrotik-routeros',
      'MikroTik RouterOS',
      ['mikrotik-routeros', 'routeros', 'mikrotik'],
      'cpe:2.3:o:mikrotik:routeros'),
  KnownProduct('samba', 'Samba', ['samba', 'smbd'], 'cpe:2.3:a:samba:samba'),
  KnownProduct('microsoft-rdp', 'Microsoft RDP',
      ['microsoft-rdp', 'rdp', 'ms-wbt-server', 'remote desktop services'], ''),
];
