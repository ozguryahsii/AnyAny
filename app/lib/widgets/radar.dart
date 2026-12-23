import 'dart:math' as math;

import 'package:anyany_core/anyany_core.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Radar üzerindeki bir nokta.
///
/// [angle] tam turun kesridir (0–1, saat 12'den saat yönünde),
/// [radius] merkezden kenara uzaklıktır (0–1).
class RadarBlip {
  const RadarBlip({
    required this.id,
    required this.angle,
    required this.radius,
    required this.color,
    this.large = false,
  });

  final String id;
  final double angle;
  final double radius;
  final Color color;

  /// Riskli/önemli noktalar biraz daha büyük çizilir.
  final bool large;
}

/// Tarama sırasında dönen, bulunanları nokta olarak gösteren radar.
///
/// Tarama yokken durağandır: hiçbir şey kendiliğinden hareket etmez.
/// Yeni bir nokta geldiğinde bir kez halka yayar. "Hareketi azalt"
/// açıksa tarama çizgisi ve halkalar çizilmez, noktalar sadece belirir.
class RadarView extends StatefulWidget {
  const RadarView({
    super.key,
    required this.blips,
    required this.sweeping,
    this.center,
    this.size = 300,
  });

  final List<RadarBlip> blips;
  final bool sweeping;
  final Widget? center;
  final double size;

  @override
  State<RadarView> createState() => _RadarViewState();
}

class _RadarViewState extends State<RadarView>
    with SingleTickerProviderStateMixin {
  static const _turn = Duration(milliseconds: 2600);
  static const _ripple = Duration(milliseconds: 1100);

  late final Ticker _ticker = createTicker(_tick);
  final _clock = ValueNotifier<Duration>(Duration.zero);

  /// Tarama çizgisinin açısı (tur kesri). Durunca kaldığı yerde kalır.
  double _sweepAngle = 0;
  Duration _last = Duration.zero;
  final Map<String, Duration> _bornAt = {};

  bool get _reduceMotion => MediaQuery.of(context).disableAnimations;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTicker();
  }

  @override
  void didUpdateWidget(RadarView old) {
    super.didUpdateWidget(old);
    if (widget.blips.isEmpty) _bornAt.clear();
    for (final b in widget.blips) {
      _bornAt.putIfAbsent(b.id, () => _clock.value);
    }
    _syncTicker();
  }

  bool get _ripplesActive =>
      _bornAt.values.any((t) => _clock.value - t < _ripple);

  void _syncTicker() {
    final want = !_reduceMotion && (widget.sweeping || _ripplesActive);
    if (want && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!want && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration elapsed) {
    final dt = elapsed - _last;
    _last = elapsed;
    if (widget.sweeping) {
      _sweepAngle =
          (_sweepAngle + dt.inMicroseconds / _turn.inMicroseconds) % 1.0;
    }
    _clock.value += dt;
    if (!widget.sweeping && !_ripplesActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = RadarColors.of(context);
    for (final b in widget.blips) {
      _bornAt.putIfAbsent(b.id, () => _clock.value);
    }
    return Semantics(
      label: 'Radar: ${widget.blips.length} nokta',
      child: SizedBox.square(
        dimension: widget.size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _RadarPainter(
                  clock: _clock,
                  state: this,
                  colors: colors,
                  blips: widget.blips,
                  sweeping: widget.sweeping && !_reduceMotion,
                  reduceMotion: _reduceMotion,
                ),
              ),
            ),
            if (widget.center != null) widget.center!,
          ],
        ),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  _RadarPainter({
    required this.clock,
    required this.state,
    required this.colors,
    required this.blips,
    required this.sweeping,
    required this.reduceMotion,
  }) : super(repaint: clock);

  final ValueNotifier<Duration> clock;
  final _RadarViewState state;
  final RadarColors colors;
  final List<RadarBlip> blips;
  final bool sweeping;
  final bool reduceMotion;

  static const _tau = math.pi * 2;

  Offset _point(Offset c, double r, double angle, double radius) {
    final a = angle * _tau - math.pi / 2;
    return c + Offset(math.cos(a), math.sin(a)) * (r * radius);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 6;
    final now = clock.value;

    // Zemin: hafif dolu disk.
    canvas.drawCircle(
      c,
      r,
      Paint()..color = colors.ring.withValues(alpha: 0.18),
    );

    // Halkalar ve artı işareti.
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = colors.ring;
    for (final f in [1 / 3, 2 / 3, 1.0]) {
      canvas.drawCircle(c, r * f, ring);
    }
    canvas
      ..drawLine(c - Offset(r, 0), c + Offset(r, 0), ring)
      ..drawLine(c - Offset(0, r), c + Offset(0, r), ring);

    // Dış kenarda saat gibi çentikler.
    final tick = Paint()
      ..color = colors.ring
      ..strokeWidth = 1.5;
    for (var i = 0; i < 48; i++) {
      final long = i % 4 == 0;
      final a = i / 48 * _tau;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + dir * (r - (long ? 8 : 4)), c + dir * r, tick);
    }

    // Tarama yelpazesi: arkasında sönen bir iz bırakan dönen çizgi.
    final sweepAngle = state._sweepAngle;
    if (sweeping) {
      final start = sweepAngle * _tau - math.pi / 2;
      const trail = math.pi * 0.55;
      final rect = Rect.fromCircle(center: c, radius: r);
      final shader = SweepGradient(
        startAngle: 0,
        endAngle: trail,
        colors: [
          colors.sweep.withValues(alpha: 0),
          colors.sweep.withValues(alpha: 0.32),
        ],
        transform: GradientRotation(start - trail),
      ).createShader(rect);
      canvas.drawArc(
        rect,
        start - trail,
        trail,
        true,
        Paint()..shader = shader,
      );
      canvas.drawLine(
        c,
        _point(c, r, sweepAngle, 1),
        Paint()
          ..color = colors.sweep
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }

    // Noktalar.
    for (final b in blips) {
      final p = _point(c, r, b.angle, b.radius.clamp(0.08, 0.96));
      final age = now - (state._bornAt[b.id] ?? now);

      // Doğuşta bir kez yayılan halka.
      if (!reduceMotion && age < _RadarViewState._ripple) {
        final t = age.inMicroseconds / _RadarViewState._ripple.inMicroseconds;
        final eased = Curves.easeOutCubic.transform(t);
        canvas.drawCircle(
          p,
          5 + eased * 22,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * (1 - t) + 0.5
            ..color = b.color.withValues(alpha: (1 - t) * 0.9),
        );
      }

      // Tarama çizgisi geçince kısa süre parlar.
      var glow = 0.0;
      if (sweeping) {
        final behind = (sweepAngle - b.angle) % 1.0;
        glow = math.max(0, 1 - behind / 0.35);
      }
      final dot = b.large ? 6.0 : 4.5;
      if (glow > 0) {
        canvas.drawCircle(
          p,
          dot + 7 * glow,
          Paint()..color = b.color.withValues(alpha: 0.28 * glow),
        );
      }
      canvas.drawCircle(p, dot, Paint()..color = b.color);
    }
  }

  @override
  bool shouldRepaint(_RadarPainter old) =>
      old.blips != blips ||
      old.sweeping != sweeping ||
      old.colors != colors ||
      old.reduceMotion != reduceMotion;
}

/// Radarın ortasındaki büyük sayı ve altındaki kısa açıklama.
class RadarReadout extends StatelessWidget {
  const RadarReadout({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.35),
                    end: Offset.zero,
                  ).animate(a),
                  child: child,
                ),
              ),
              child: Text(
                value,
                key: ValueKey(value),
                style: TextStyle(
                  fontFamily: wideFont,
                  fontWeight: FontWeight.w700,
                  fontSize: 30,
                  height: 1.1,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// DNS cevap gruplarının renkleri: radar ve liste aynı rengi kullanır.
List<Color> radarGroupColors(RadarColors rc) => [
  rc.blip,
  rc.sweep,
  const Color(0xFFE879F9),
  const Color(0xFF5B8CFF),
  const Color(0xFFFF8A5B),
];

/// DNS sunucularını radara yerleştirir: her sunucu çemberde sabit yerde,
/// hızlı cevap veren merkeze yakın, renk hangi cevabı verdiğini gösterir.
/// Ulaşılamayanlar en dışta gri.
List<RadarBlip> dnsRadarBlips({
  required List<DnsAnswer> answers,
  required List<DnsServer> servers,
  required RadarColors rc,
  required ColorScheme scheme,
}) {
  final summary = summarizeDns(answers);
  final palette = radarGroupColors(rc);
  final colorOf = <DnsAnswer, Color>{
    for (final (i, g) in summary.groups.indexed)
      for (final a in g.answers) a: palette[i % palette.length],
  };
  final n = math.max(servers.length, 1);
  return [
    for (final (i, a) in answers.indexed)
      RadarBlip(
        id: a.server.name,
        angle:
            ((servers.contains(a.server) ? servers.indexOf(a.server) : i) +
                0.5) /
            n,
        radius: colorOf.containsKey(a)
            ? 0.45 +
                  0.47 * math.min((a.elapsed?.inMilliseconds ?? 400) / 400, 1)
            : 0.96,
        color: colorOf[a] ?? scheme.outline,
      ),
  ];
}
