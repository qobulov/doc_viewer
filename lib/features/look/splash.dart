import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import '../settings/app_info.dart';
import 'look.dart';

/// The first picture of the app. The logo is ready before the first frame, so
/// that it takes the place of the splash of Android without a blink.
class Splash {
  const Splash(this.occasion, this.logo);

  final Occasion occasion;
  final ui.Image logo;

  static Future<Splash> load(DateTime day) async {
    final occasion = occasionOn(day);
    final data = await rootBundle.load('assets/look/${occasion.look.id}.webp');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return Splash(occasion, (await codec.getNextFrame()).image);
  }
}

/// Lies over [child] for a moment; a tap ends it at once. The app under it is
/// being loaded in the meantime.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key, required this.splash, required this.child});

  final Splash? splash;
  final Widget child;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );
  late bool _isOver = widget.splash == null;

  static const _leaving = Interval(0.84, 1, curve: Curves.easeIn);

  @override
  void initState() {
    super.initState();
    if (_isOver) return;
    _time
      ..addStatusListener((status) {
        if (status.isCompleted) setState(() => _isOver = true);
      })
      ..forward();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  void _skip() {
    if (_time.value < _leaving.begin) _time.forward(from: _leaving.begin);
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (!_isOver)
        FadeTransition(
          opacity: ReverseAnimation(
            CurvedAnimation(parent: _time, curve: _leaving),
          ),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _skip,
            child: SplashView(splash: widget.splash!, time: _time),
          ),
        ),
    ],
  );
}

class SplashView extends StatelessWidget {
  const SplashView({super.key, required this.splash, required this.time});

  /// The splash of Android 12 draws the logo in the same size.
  static const _logoSize = 288.0;

  final Splash splash;
  final Animation<double> time;

  Animation<double> _from(double begin, double end) => CurvedAnimation(
    parent: time,
    curve: Interval(begin, end, curve: Curves.easeOut),
  );

  @override
  Widget build(BuildContext context) {
    final look = splash.occasion.look;
    final isStill = MediaQuery.disableAnimationsOf(context);
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Material(
        color: look.middle,
        child: Stack(
          fit: StackFit.expand,
          children: [
            FadeTransition(
              opacity: _from(0, 0.2),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [look.top, look.bottom],
                  ),
                ),
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: DriftPainter(
                      look.drift,
                      isStill ? const AlwaysStoppedAnimation(0) : time,
                    ),
                  ),
                ),
              ),
            ),
            Center(
              child: RawImage(
                image: splash.logo,
                width: _logoSize,
                height: _logoSize,
                filterQuality: FilterQuality.medium,
              ),
            ),
            // Its place does not depend on the texts: the logo must not move.
            Align(
              child: FractionalTranslation(
                translation: const Offset(0, 0.5),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    24,
                    _logoSize * 0.3,
                    24,
                    0,
                  ),
                  child: FadeTransition(
                    opacity: _from(0.1, 0.3),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _words(context.l10n),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              // In the middle of the screen, also beside a camera.
              left: false,
              right: false,
              minimum: const EdgeInsets.all(24),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: FadeTransition(
                  opacity: _from(0.15, 0.35),
                  child: const _Watermark(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _words(AppLocalizations l10n) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text(
        appName,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontSize: 26,
          fontWeight: FontWeight.w700,
        ),
      ),
      if (splash.occasion.holiday case final holiday?)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            holiday.greetingIn(l10n),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFFFFE3A3),
              fontSize: 18,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
    ],
  );
}

class _Watermark extends StatelessWidget {
  const _Watermark();

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '${context.l10n.splashBy}  '),
        TextSpan(
          text: author,
          style: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 1.2),
        ),
      ],
    ),
    style: TextStyle(color: Color(0xB3FFFFFF), fontSize: 15),
  );
}

/// Snow, petals or leaves that fall while the splash is shown.
class DriftPainter extends CustomPainter {
  DriftPainter(this.drift, this.time) : super(repaint: time);

  final Drift drift;
  final Animation<double> time;

  static const _petals = [
    Color(0xFFFBC6D8),
    Color(0xFFF7A9C4),
    Color(0xFFFFFFFF),
  ];
  static const _leaves = [
    Color(0xFFF2A03A),
    Color(0xFFD9481F),
    Color(0xFFF6C945),
  ];
  static const _confetti = [
    Color(0xFFFFFFFF),
    Color(0xFFF6C945),
    Color(0xFF7BE0A0),
    Color(0xFF9BDCFF),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // The same places in every frame.
    final random = Random(7);
    final count = (size.width * size.height / 14000).round().clamp(24, 90);
    for (var index = 0; index < count; index++) {
      final place = Offset(random.nextDouble(), random.nextDouble());
      final depth = random.nextDouble(), phase = random.nextDouble() * 2 * pi;
      final isRising = drift == Drift.bubbles;
      final isStanding = drift == Drift.stars;
      final way = isStanding ? 0 : time.value * (0.12 + 0.2 * depth);
      final y = (place.dy + (isRising ? -way : way)) % 1;
      final sway = isStanding ? 0 : sin(phase + time.value * 5) * 10;
      canvas
        ..save()
        ..translate(place.dx * size.width + sway, y * (size.height + 40) - 20);
      _draw(canvas, index, 0.5 + depth, phase + time.value * 3);
      canvas.restore();
    }
  }

  void _draw(Canvas canvas, int index, double scale, double turn) {
    final paint = Paint();
    switch (drift) {
      case Drift.snow:
        paint.color = Colors.white.withValues(
          alpha: 0.25 + 0.4 * (scale - 0.5),
        );
        canvas.drawCircle(Offset.zero, 3.2 * scale, paint);
      case Drift.bubbles:
        paint
          ..color = Colors.white.withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4;
        canvas.drawCircle(Offset.zero, 7 * scale, paint);
      case Drift.stars:
        // They twinkle.
        final light = 0.25 + 0.5 * (0.5 + 0.5 * sin(turn * 2));
        paint.color = const Color(0xFFFFE3A3).withValues(alpha: light);
        canvas.drawPath(_spark(5 * scale), paint);
      case Drift.petals:
        paint.color = _petals[index % _petals.length].withValues(alpha: 0.55);
        canvas
          ..rotate(turn)
          ..drawPath(_leaf(7 * scale, 0.55), paint);
      case Drift.leaves:
        paint.color = _leaves[index % _leaves.length].withValues(alpha: 0.6);
        canvas
          ..rotate(turn)
          ..drawPath(_leaf(9 * scale, 0.4), paint);
      case Drift.confetti:
        paint.color = _confetti[index % _confetti.length].withValues(
          alpha: 0.6,
        );
        canvas
          ..rotate(turn)
          ..drawRect(
            Rect.fromCenter(
              center: Offset.zero,
              width: 9 * scale,
              height: 4.5 * scale,
            ),
            paint,
          );
    }
  }

  /// Pointed at both ends.
  static Path _leaf(double length, double width) => Path()
    ..moveTo(0, -length)
    ..quadraticBezierTo(length * width * 2, 0, 0, length)
    ..quadraticBezierTo(-length * width * 2, 0, 0, -length);

  static Path _spark(double size) => Path()
    ..moveTo(0, -size)
    ..quadraticBezierTo(0, 0, size, 0)
    ..quadraticBezierTo(0, 0, 0, size)
    ..quadraticBezierTo(0, 0, -size, 0)
    ..quadraticBezierTo(0, 0, 0, -size);

  @override
  bool shouldRepaint(DriftPainter old) =>
      old.drift != drift || old.time != time;
}
