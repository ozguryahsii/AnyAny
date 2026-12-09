import 'dart:io';

import 'package:anyany_core/anyany_core.dart';
import 'package:flutter/foundation.dart';

/// "DNS sorgula" düğmesinin durumu: tüm sunuculara sorar, cevaplar
/// geldikçe ekranı günceller.
class DnsController extends ChangeNotifier {
  DnsController({this.servers = const [systemDnsServer, ...publicDnsServers]});

  final List<DnsServer> servers;

  String? name;
  DnsType type = DnsType.a;
  bool running = false;
  final List<DnsAnswer> answers = [];
  int _generation = 0;

  int get total => servers.length;

  /// IP yazıldıysa ters (PTR) sorgu yapılır.
  bool get isReverse => name != null && InternetAddress.tryParse(name!) != null;

  DnsSummary get summary => summarizeDns(answers);

  Future<void> start(String name, {DnsType? type}) async {
    final gen = ++_generation;
    this.name = name;
    if (type != null) this.type = type;
    answers.clear();
    running = true;
    notifyListeners();
    await for (final a in checkDns(name, this.type, servers: servers)) {
      if (gen != _generation) return;
      answers.add(a);
      notifyListeners();
    }
    if (gen != _generation) return;
    running = false;
    notifyListeners();
  }

  /// Bekleyen cevapları yok sayar.
  void cancel() {
    _generation++;
    running = false;
    notifyListeners();
  }
}
