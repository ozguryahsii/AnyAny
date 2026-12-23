import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Açılışta tüm pencereyi kaplayan, kendiliğinden kaybolan maskot ekranı.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  static const taglines = [
    'Kapıları tek tek tıklatıyorum… tık tık! 🚪',
    'Telnet açık mı? Lütfen hayır de. 😬',
    '65535 kapı, bir büyüteç, sıfır korku.',
    'Port 23\'ü görürsem bağıracağım. 📢',
    'Sadece yetkili olduğun ağlar, söz mü? 🤞',
    'Büyüteci sildim, gözlüğü taktım. Hazırım! 🔍',
  ];

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _main = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  late final AnimationController _radar = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  /// Maskotun arkasında dönen tarama çizgisi.
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat();

  bool _rasterized = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    // Animasyon, pencere gerçekten boyut alıp ekrana çizildikten sonra
    // başlasın; yoksa yavaş açılışta maskot görünmeden biter.
    WidgetsBinding.instance.waitUntilFirstFrameRasterized
        .timeout(const Duration(seconds: 6), onTimeout: () {})
        .then((_) {
          _rasterized = true;
          _tryStart();
        });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tryStart();
  }

  void _tryStart() {
    if (_started || !_rasterized || !mounted) return;
    if (MediaQuery.sizeOf(context).isEmpty) return;
    _started = true;
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      if (mounted) _main.forward().whenComplete(_finish);
    });
  }

  final String _tagline = SplashScreen
      .taglines[math.Random().nextInt(SplashScreen.taglines.length)];
  bool _done = false;

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    widget.onDone();
  }

  @override
  void dispose() {
    _main.dispose();
    _radar.dispose();
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Koyu arka planda durum çubuğu simgeleri beyaz olsun (iPhone).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: GestureDetector(
        onTap: _finish,
        child: Scaffold(
          body: Container(
            // Tüm ekranı kapla; yoksa içerik kadar küçülüp sol üste yapışır.
            width: double.infinity,
            height: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [brandIndigo, brandNight],
              ),
            ),
            child: LayoutBuilder(
              builder: (context, c) {
                final size = math.min(c.maxWidth, c.maxHeight);
                final mascot = (size * 0.42).clamp(140.0, 360.0);
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _RadarPainter(_radar, _sweep, _main),
                      ),
                    ),
                    AnimatedBuilder(
                      animation: _main,
                      builder: (context, _) {
                        final t = _main.value;
                        // 0-0.35: zıplayarak gir, sonra sallan, sonda küçül.
                        final enter = Curves.elasticOut.transform(
                          (t / 0.35).clamp(0.0, 1.0),
                        );
                        final exit = Curves.easeIn.transform(
                          ((t - 0.88) / 0.12).clamp(0.0, 1.0),
                        );
                        final wobble = t > 0.3
                            ? math.sin((t - 0.3) * math.pi * 7) *
                                  0.09 *
                                  (1 - exit)
                            : 0.0;
                        final hop = t > 0.3
                            ? -(math.sin((t - 0.3) * math.pi * 3.5).abs()) * 18
                            : 0.0;
                        // Yere değince basılır, havada uzar.
                        final air = t > 0.3
                            ? math.sin((t - 0.3) * math.pi * 3.5).abs()
                            : 0.0;
                        final ground = t > 0.3 ? (1 - air) : 0.0;
                        final squash =
                            math.pow(ground, 6).toDouble() * (1 - exit);
                        final sx = 1 + 0.08 * squash - 0.03 * air;
                        final sy = 1 - 0.08 * squash + 0.04 * air;
                        final tagIn = ((t - 0.42) / 0.3).clamp(0.0, 1.0);
                        return Opacity(
                          opacity: 1 - exit,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Stack(
                                alignment: Alignment.bottomCenter,
                                clipBehavior: Clip.none,
                                children: [
                                  // Zıpladıkça küçülen gölge.
                                  Positioned(
                                    bottom: -6,
                                    child: Opacity(
                                      opacity:
                                          (enter.clamp(0.0, 1.0) *
                                                  (1 - exit) *
                                                  (0.35 - 0.2 * air))
                                              .clamp(0.0, 1.0),
                                      child: Container(
                                        width: mascot * (0.5 - 0.15 * air),
                                        height: mascot * 0.07,
                                        decoration: BoxDecoration(
                                          color: Colors.black,
                                          borderRadius: BorderRadius.all(
                                            Radius.elliptical(
                                              mascot * 0.25,
                                              mascot * 0.035,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Transform.translate(
                                    offset: Offset(0, hop),
                                    child: Transform.rotate(
                                      angle: wobble,
                                      child: Transform(
                                        alignment: Alignment.bottomCenter,
                                        transform: Matrix4.diagonal3Values(
                                          sx,
                                          sy,
                                          1,
                                        ),
                                        child: Transform.scale(
                                          scale: enter * (1 + exit * 0.3),
                                          child: Image.asset(
                                            'assets/mascot.png',
                                            width: mascot,
                                            height: mascot,
                                            filterQuality: FilterQuality.medium,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),
                              _Title(
                                size: (size * 0.11).clamp(36.0, 84.0),
                                t: t,
                              ),
                              const SizedBox(height: 14),
                              Opacity(
                                opacity: tagIn > 0 ? 1 : 0,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                  child: _Typewriter(
                                    text: _tagline,
                                    progress: tagIn,
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.85,
                                      ),
                                      fontSize: (size * 0.028).clamp(
                                        15.0,
                                        22.0,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    Positioned(
                      bottom: 24,
                      child: Text(
                        'geçmek için tıkla',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.35),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// "AnyAny": harfler sırayla düşer, sonra üstünden bir parıltı geçer.
class _Title extends StatelessWidget {
  const _Title({required this.size, required this.t});
  final double size;

  /// Açılış animasyonunun ilerleyişi (0–1).
  final double t;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w900,
      letterSpacing: 1.5,
      height: 1,
    );
    const letters = 'AnyAny';
    final shine = ((t - 0.55) / 0.22).clamp(0.0, 1.0);
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < letters.length; i++)
          Builder(
            builder: (context) {
              final p = ((t - 0.2 - i * 0.035) / 0.18).clamp(0.0, 1.0);
              final drop = Curves.easeOutBack.transform(p);
              return Transform.translate(
                offset: Offset(0, (1 - drop) * -size * 0.9),
                child: Transform.rotate(
                  angle: (1 - drop) * (i.isEven ? -0.4 : 0.4),
                  child: Opacity(
                    opacity: p,
                    child: Text(
                      letters[i],
                      style: style.copyWith(
                        color: i < 3 ? Colors.white : brandYellow,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
    if (shine <= 0 || shine >= 1) return row;
    return ShaderMask(
      blendMode: BlendMode.srcATop,
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: 0.85),
          Colors.white.withValues(alpha: 0),
        ],
        stops: [
          (shine * 1.4 - 0.4).clamp(0.0, 1.0),
          (shine * 1.4 - 0.2).clamp(0.0, 1.0),
          (shine * 1.4).clamp(0.0, 1.0),
        ],
      ).createShader(rect),
      child: row,
    );
  }
}

/// Metni harf harf yazar; yazılmamış kısım yer tutar, satır kaymaz.
class _Typewriter extends StatelessWidget {
  const _Typewriter({
    required this.text,
    required this.progress,
    required this.style,
  });

  final String text;
  final double progress;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final runes = text.runes.toList();
    final n = (runes.length * progress).round();
    final shown = String.fromCharCodes(runes.take(n));
    final rest = String.fromCharCodes(runes.skip(n));
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(text: shown),
          TextSpan(
            text: rest,
            style: const TextStyle(color: Colors.transparent),
          ),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}

/// Merkezden dışarı yayılan radar halkaları, dönen tarama çizgisi ve
/// çizgi geçince beliren "cihaz" noktaları.
class _RadarPainter extends CustomPainter {
  _RadarPainter(this.animation, this.sweep, this.main)
    : super(repaint: Listenable.merge([animation, sweep, main]));
  final Animation<double> animation;
  final Animation<double> sweep;
  final Animation<double> main;

  /// Noktaların yeri: (açı, merkezden uzaklık oranı).
  static const _blips = [
    (0.08, 0.62),
    (0.21, 0.88),
    (0.37, 0.7),
    (0.52, 0.95),
    (0.66, 0.58),
    (0.79, 0.82),
    (0.92, 0.74),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.42);
    final maxR = size.longestSide * 0.75;
    final t = main.value;
    final fadeOut = 1 - ((t - 0.88) / 0.12).clamp(0.0, 1.0);

    // Tarama yelpazesi (girişten sonra belirir).
    final sweepIn = ((t - 0.1) / 0.2).clamp(0.0, 1.0) * fadeOut;
    final r = size.shortestSide * 0.48;
    final a = sweep.value * math.pi * 2 - math.pi / 2;
    if (sweepIn > 0) {
      const trail = math.pi * 0.5;
      final rect = Rect.fromCircle(center: center, radius: r);
      canvas.drawArc(
        rect,
        a - trail,
        trail,
        true,
        Paint()
          ..shader = SweepGradient(
            endAngle: trail,
            colors: [
              brandYellow.withValues(alpha: 0),
              brandYellow.withValues(alpha: 0.22 * sweepIn),
            ],
            transform: GradientRotation(a - trail),
          ).createShader(rect),
      );
      canvas.drawLine(
        center,
        center + Offset(math.cos(a), math.sin(a)) * r,
        Paint()
          ..color = brandYellow.withValues(alpha: 0.7 * sweepIn)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }

    for (var i = 0; i < 4; i++) {
      final p = (animation.value + i / 4) % 1.0;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = brandMint.withValues(alpha: 0.28 * (1 - p));
      canvas.drawCircle(center, 40 + p * maxR, paint);
    }

    // Çizgi bir noktanın üstünden geçince o nokta parlar, sonra söner.
    if (sweepIn > 0) {
      for (final (i, (angle, dist)) in _blips.indexed) {
        // Her nokta biraz daha geç "bulunur".
        if (t < 0.28 + i * 0.05) continue;
        final behind = (sweep.value - angle) % 1.0;
        final glow = math.max(0.0, 1 - behind / 0.45);
        final pa = angle * math.pi * 2 - math.pi / 2;
        final pos = center + Offset(math.cos(pa), math.sin(pa)) * (r * dist);
        final alpha = (0.35 + 0.65 * glow) * sweepIn;
        if (glow > 0) {
          canvas.drawCircle(
            pos,
            5 + 14 * (1 - glow),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5
              ..color = brandMint.withValues(alpha: 0.6 * glow * sweepIn),
          );
        }
        canvas.drawCircle(
          pos,
          4.5,
          Paint()..color = brandMint.withValues(alpha: alpha),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) => false;
}
