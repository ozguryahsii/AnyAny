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
                      child: CustomPaint(painter: _RadarPainter(_radar)),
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
                        final textIn = Curves.easeOutBack.transform(
                          ((t - 0.22) / 0.25).clamp(0.0, 1.0),
                        );
                        final tagIn = ((t - 0.42) / 0.2).clamp(0.0, 1.0);
                        return Opacity(
                          opacity: 1 - exit,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Transform.translate(
                                offset: Offset(0, hop),
                                child: Transform.rotate(
                                  angle: wobble,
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
                              const SizedBox(height: 24),
                              Transform.translate(
                                offset: Offset(0, (1 - textIn) * 40),
                                child: Opacity(
                                  opacity: textIn.clamp(0.0, 1.0),
                                  child: _Title(
                                    size: (size * 0.11).clamp(36.0, 84.0),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Opacity(
                                opacity: tagIn,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                  child: Text(
                                    _tagline,
                                    textAlign: TextAlign.center,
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

class _Title extends StatelessWidget {
  const _Title({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w900,
      letterSpacing: 1.5,
      height: 1,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Any', style: style.copyWith(color: Colors.white)),
        Text('Any', style: style.copyWith(color: brandYellow)),
      ],
    );
  }
}

/// Merkezden dışarı yayılan radar halkaları.
class _RadarPainter extends CustomPainter {
  _RadarPainter(this.animation) : super(repaint: animation);
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.42);
    final maxR = size.longestSide * 0.75;
    for (var i = 0; i < 4; i++) {
      final p = (animation.value + i / 4) % 1.0;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = brandMint.withValues(alpha: 0.28 * (1 - p));
      canvas.drawCircle(center, 40 + p * maxR, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) => false;
}
