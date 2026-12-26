import 'dart:math' as math;

import 'package:flutter/material.dart';

/// An illustrated greenhouse that mirrors the live readings.
///
/// The sky follows the time of day, condensation on the glass follows the
/// humidity, and the drip line runs while the pump runs.
class GreenhouseScene extends StatefulWidget {
  const GreenhouseScene({
    super.key,
    required this.time,
    this.humidity,
    this.pumpOn = false,
    this.status = SceneStatus.off,
    this.topInset = 0,
  });

  final DateTime time;
  final double? humidity;
  final bool pumpOn;
  final SceneStatus status;

  /// Space at the top kept free of the building, for a title.
  final double topInset;

  @override
  State<GreenhouseScene> createState() => _GreenhouseSceneState();
}

/// Colour of the lamp on the control box.
enum SceneStatus { off, live, trouble }

class _GreenhouseSceneState extends State<GreenhouseScene>
    with TickerProviderStateMixin {
  /// Every repeating motion completes a whole number of cycles per loop, so
  /// the loop restarts without a jump.
  static const _loop = Duration(seconds: 60);

  late final _clock = AnimationController(vsync: this, duration: _loop);
  late final _flow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
    value: widget.pumpOn ? 1 : 0,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void didUpdateWidget(GreenhouseScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pumpOn != widget.pumpOn) {
      _flow.animateTo(widget.pumpOn ? 1 : 0, curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Five-minute steps are plenty for the sky and avoid needless repaints.
    final hour = widget.time.hour + (widget.time.minute ~/ 5) / 12;
    final sky = SkyColors.at(hour);
    return Semantics(
      image: true,
      label:
          'Illustration of the greenhouse. '
          '${widget.pumpOn ? 'The plants are being watered.' : 'The pump is off.'}',
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _LandscapePainter(hour: hour, sky: sky),
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _GreenhousePainter(
                clock: _clock,
                flow: _flow,
                daylight: sky.daylight,
                humidity: widget.humidity ?? 55,
                status: widget.status,
                topInset: widget.topInset,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sky gradient and light level for an hour of the day.
class SkyColors {
  const SkyColors(this.top, this.bottom, this.daylight);

  final Color top;
  final Color bottom;

  /// 0 at night, 1 in full daylight.
  final double daylight;

  /// The ink that reads best on the top of this sky.
  Color get ink {
    const dark = Color(0xFF14241B);
    final sky = top.computeLuminance() + 0.05;
    final onWhite = 1.05 / sky;
    final onDark = sky / (dark.computeLuminance() + 0.05);
    return onWhite > onDark ? Colors.white : dark;
  }

  static const _stops = <(double, SkyColors)>[
    (0, SkyColors(Color(0xFF0B1A28), Color(0xFF1D3B4A), 0)),
    (4.8, SkyColors(Color(0xFF14283C), Color(0xFF54597A), 0.08)),
    (6.2, SkyColors(Color(0xFF7D9CBC), Color(0xFFF3BE9D), 0.6)),
    (8, SkyColors(Color(0xFF9FCDE4), Color(0xFFE6F2EC), 1)),
    (12.5, SkyColors(Color(0xFF8FCAE8), Color(0xFFDDF0EE), 1)),
    (16.5, SkyColors(Color(0xFF9CC8DF), Color(0xFFF4E7CF), 1)),
    (18, SkyColors(Color(0xFF566798), Color(0xFFF0A37F), 0.6)),
    (19.2, SkyColors(Color(0xFF22314F), Color(0xFF87657F), 0.12)),
    (21, SkyColors(Color(0xFF0D1E30), Color(0xFF214052), 0)),
    (24, SkyColors(Color(0xFF0B1A28), Color(0xFF1D3B4A), 0)),
  ];

  static SkyColors at(double hour) {
    for (var i = 1; i < _stops.length; i++) {
      final (to, b) = _stops[i];
      if (hour <= to) {
        final (from, a) = _stops[i - 1];
        final t = (hour - from) / (to - from);
        return SkyColors(
          Color.lerp(a.top, b.top, t)!,
          Color.lerp(a.bottom, b.bottom, t)!,
          a.daylight + (b.daylight - a.daylight) * t,
        );
      }
    }
    return _stops.last.$2;
  }
}

const _groundLevel = 0.87;

/// Everything outside: sky, sun or moon, hills and grass. Never animates.
class _LandscapePainter extends CustomPainter {
  _LandscapePainter({required this.hour, required this.sky});

  final double hour;
  final SkyColors sky;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final day = sky.daylight;
    final ground = h * _groundLevel;
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [sky.top, sky.bottom],
          stops: const [0.1, 0.85],
        ).createShader(Offset.zero & size),
    );

    if (day < 0.4) {
      final random = math.Random(3);
      final star = Paint();
      for (var i = 0; i < 60; i++) {
        star.color = Colors.white.withValues(
          alpha: (0.4 - day) * 2 * random.nextDouble(),
        );
        canvas.drawCircle(
          Offset(random.nextDouble() * w, random.nextDouble() * h * 0.5),
          0.6 + random.nextDouble() * 0.9,
          star,
        );
      }
    }

    // The sun crosses from 6 to 18, the moon through the other half.
    final sunUp = hour >= 5.5 && hour <= 18.5;
    final progress = sunUp ? (hour - 5.5) / 13 : ((hour - 18.5) % 24) / 11;
    final orb = Offset(
      w * (0.1 + 0.8 * progress),
      h * (0.62 - 0.44 * math.sin(progress * math.pi)),
    );
    final glow = sunUp ? const Color(0xFFFFE9B0) : const Color(0xFFCFE0EA);
    canvas.drawCircle(
      orb,
      h * 0.2,
      Paint()
        ..shader = RadialGradient(
          colors: [
            glow.withValues(alpha: sunUp ? 0.7 : 0.25),
            glow.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: orb, radius: h * 0.2)),
    );
    canvas.drawCircle(
      orb,
      sunUp ? 17 : 12,
      Paint()
        ..color = sunUp ? const Color(0xFFFFF4D2) : const Color(0xFFE6EEF2),
    );

    Color lit(Color night, Color noon) => Color.lerp(night, noon, day)!;
    void hill(double level, double lift, double phase, Color color) {
      final path = Path()..moveTo(0, h);
      for (var x = 0.0; x <= w + 8; x += 8) {
        final y =
            h * level -
            math.sin(x / w * math.pi * 1.6 + phase) * h * lift -
            math.sin(x / w * math.pi * 4.3 + phase * 2) * h * lift * 0.22;
        path.lineTo(x, y);
      }
      canvas.drawPath(path..lineTo(w + 8, h), Paint()..color = color);
    }

    hill(
      0.72,
      0.07,
      0.4,
      lit(const Color(0xFF1A3440), const Color(0xFFB4D3C2)),
    );
    hill(
      0.80,
      0.05,
      2.7,
      lit(const Color(0xFF14302F), const Color(0xFF8DBB9A)),
    );

    canvas.drawRect(
      Rect.fromLTRB(0, ground - h * 0.03, w, h),
      Paint()..color = lit(const Color(0xFF10281F), const Color(0xFF5F9A69)),
    );
    canvas.drawRect(
      Rect.fromLTRB(0, ground + h * 0.02, w, h),
      Paint()..color = lit(const Color(0xFF0C2119), const Color(0xFF528C5E)),
    );

    final random = math.Random(9);
    final blade = Paint()
      ..color = lit(const Color(0xFF1B3D2C), const Color(0xFF3F7A4D))
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (var x = 4.0; x < w; x += 9 + random.nextDouble() * 16) {
      final y = ground + h * (0.045 + random.nextDouble() * 0.07);
      for (final lean in const [-3.0, 0.0, 3.5]) {
        canvas.drawLine(
          Offset(x + lean * 0.4, y),
          Offset(x + lean, y - 4 - random.nextDouble() * 4),
          blade,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_LandscapePainter old) => old.hour != hour;
}

/// The building and everything in it.
class _GreenhousePainter extends CustomPainter {
  _GreenhousePainter({
    required this.clock,
    required this.flow,
    required this.daylight,
    required this.humidity,
    required this.status,
    required this.topInset,
  }) : super(repaint: Listenable.merge([clock, flow]));

  final Animation<double> clock;
  final Animation<double> flow;
  final double daylight;
  final double humidity;
  final SceneStatus status;
  final double topInset;

  /// A value from -1 to 1 completing [cycles] whole cycles per loop.
  double _wave(int cycles, double phase) =>
      math.sin((clock.value * cycles + phase) * 2 * math.pi);

  Color _lit(Color night, Color noon) => Color.lerp(night, noon, daylight)!;

  /// Lamps keep the inside of the greenhouse readable after dark.
  Color _inside(Color night, Color noon) =>
      Color.lerp(night, noon, 0.5 + daylight * 0.5)!;

  @override
  void paint(Canvas canvas, Size size) {
    final ground = size.height * _groundLevel;
    final height = math.min(ground - topInset, size.width * 0.72);
    final width = math.min(size.width * 0.8, height * 1.75);
    final unit = height / 260;
    final left = (size.width - width) / 2 + 10 * unit;
    final right = left + width;
    final eave = ground - height * 0.66;
    final ridge = Offset((left + right) / 2, ground - height);

    final walls = Path()
      ..moveTo(left, ground)
      ..lineTo(left, eave)
      ..lineTo(ridge.dx, ridge.dy)
      ..lineTo(right, eave)
      ..lineTo(right, ground)
      ..close();
    final bounds = Rect.fromLTRB(left, ridge.dy, right, ground);

    _tank(canvas, Offset(left - 15 * unit, ground), unit, eave);

    // Lamplight spills out at night.
    if (daylight < 0.5) {
      canvas.drawPath(
        walls,
        Paint()
          ..color = const Color(
            0xFFFFD68A,
          ).withValues(alpha: 0.5 * (1 - daylight))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 22 * unit),
      );
    }

    canvas.save();
    canvas.clipPath(walls);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _lit(const Color(0xFFFFE3A3), const Color(0xB3F4FBF7)),
            _lit(const Color(0xFFC9B274), const Color(0xCCD9ECDD)),
          ],
        ).createShader(bounds),
    );
    _backFrame(canvas, bounds, eave, ridge, unit);

    final bench = ground - 34 * unit;
    final pipe = eave + 12 * unit;
    _hangingPlants(canvas, left, right, eave, unit);
    _plants(canvas, left, right, bench, unit);
    _bench(canvas, left, right, bench, ground, unit);
    _dripLine(canvas, left, right, pipe, bench, unit);
    _humidity(canvas, bounds, unit);
    canvas.restore();

    _frame(canvas, walls, left, right, eave, ridge, ground, unit);
    _controlBox(canvas, Offset(right - 25 * unit, eave + 44 * unit), unit);
  }

  void _tank(Canvas canvas, Offset foot, double unit, double eave) {
    final wide = 27 * unit;
    final tall = 48 * unit;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(foot.dx - wide, foot.dy - tall, wide, tall),
      Radius.circular(5 * unit),
    );
    final riser = Paint()
      ..color = _lit(const Color(0xFF4A6470), const Color(0xFF6C8894))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * unit
      ..strokeJoin = StrokeJoin.round;
    final x = foot.dx - wide * 0.5;
    canvas.drawPath(
      Path()
        ..moveTo(x, foot.dy - tall)
        ..lineTo(x, eave + 12 * unit)
        ..lineTo(foot.dx + 18 * unit, eave + 12 * unit),
      riser,
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = LinearGradient(
          colors: [
            _lit(const Color(0xFF2C5A78), const Color(0xFF5FA3C9)),
            _lit(const Color(0xFF1B3E56), const Color(0xFF3B7DA6)),
          ],
        ).createShader(body.outerRect),
    );
    final band = Paint()
      ..color = _lit(const Color(0xFF16344A), const Color(0xFF2F6B91))
      ..strokeWidth = 1.6 * unit;
    for (final level in const [0.28, 0.72]) {
      final y = foot.dy - tall * level;
      canvas.drawLine(Offset(foot.dx - wide, y), Offset(foot.dx, y), band);
    }
  }

  void _backFrame(
    Canvas canvas,
    Rect bounds,
    double eave,
    Offset ridge,
    double unit,
  ) {
    final bar = Paint()
      ..color = _lit(const Color(0x66FFF6DC), const Color(0x80FFFFFF))
      ..strokeWidth = 1.5 * unit;
    for (var i = 1; i < 6; i++) {
      final x = bounds.left + bounds.width * i / 6;
      canvas.drawLine(Offset(x, bounds.top), Offset(x, bounds.bottom), bar);
    }
    final mid = eave + (bounds.bottom - eave) * 0.42;
    canvas.drawLine(Offset(bounds.left, mid), Offset(bounds.right, mid), bar);
  }

  void _frame(
    Canvas canvas,
    Path walls,
    double left,
    double right,
    double eave,
    Offset ridge,
    double ground,
    double unit,
  ) {
    // Reflections, drawn on the glass and under the frame.
    canvas.save();
    canvas.clipPath(walls);
    final shine = Paint()
      ..color = Colors.white.withValues(alpha: 0.05 + 0.13 * daylight);
    final width = right - left;
    for (final (at, wide) in const [
      (0.10, 0.07),
      (0.20, 0.025),
      (0.66, 0.05),
    ]) {
      final x = left + width * at;
      final slant = width * 0.16;
      canvas.drawPath(
        Path()
          ..moveTo(x + slant, ridge.dy)
          ..lineTo(x + slant + width * wide, ridge.dy)
          ..lineTo(x + width * wide, ground)
          ..lineTo(x, ground)
          ..close(),
        shine,
      );
    }
    canvas.restore();

    final color = _lit(const Color(0xFF3C5247), const Color(0xFFFFFFFF));
    final beam = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5 * unit
      ..strokeJoin = StrokeJoin.round;
    final thin = Paint()
      ..color = color
      ..strokeWidth = 3 * unit;
    canvas.drawLine(Offset(left, eave), Offset(right, eave), thin);
    for (final t in const [1 / 3, 2 / 3]) {
      final x = left + width * t;
      canvas.drawLine(Offset(x, eave), Offset(x, ground), thin);
      canvas.drawLine(
        Offset(x, eave),
        Offset(x, eave - (eave - ridge.dy) * (2 / 3)),
        thin,
      );
    }
    canvas.drawPath(walls, beam);

    canvas.drawRect(
      Rect.fromLTRB(
        left - 5 * unit,
        ground - 7 * unit,
        right + 5 * unit,
        ground,
      ),
      Paint()..color = _lit(const Color(0xFF39483F), const Color(0xFFC9D2C8)),
    );
    canvas.drawCircle(ridge, 4.5 * unit, Paint()..color = color);
  }

  void _bench(
    Canvas canvas,
    double left,
    double right,
    double bench,
    double ground,
    double unit,
  ) {
    final wood = Paint()
      ..color = _inside(const Color(0xFF5B4630), const Color(0xFFB98B5D));
    final shade = Paint()
      ..color = _inside(const Color(0xFF3F3122), const Color(0xFF946B44));
    final width = right - left;
    for (final t in const [0.07, 0.5, 0.93]) {
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(left + width * t, (bench + ground) / 2),
          width: 6 * unit,
          height: ground - bench,
        ),
        shade,
      );
    }
    canvas.drawRect(
      Rect.fromLTRB(left + 4 * unit, bench, right - 4 * unit, bench + 6 * unit),
      wood,
    );
    canvas.drawRect(
      Rect.fromLTRB(
        left + 4 * unit,
        bench + 6 * unit,
        right - 4 * unit,
        bench + 9 * unit,
      ),
      shade,
    );
  }

  static const _plantSpots = [0.115, 0.30, 0.5, 0.70, 0.88];

  void _plants(
    Canvas canvas,
    double left,
    double right,
    double bench,
    double unit,
  ) {
    final width = right - left;
    for (var i = 0; i < _plantSpots.length; i++) {
      canvas.save();
      canvas.translate(left + width * _plantSpots[i], bench);
      canvas.scale(unit);
      final sway = _wave(9 + i * 2, i * 0.23) * 0.035;
      switch (i) {
        case 0:
          _bladePlant(canvas, sway);
        case 1:
          _tomato(canvas, sway);
        case 2:
          _broadleaf(canvas, sway);
        case 3:
          _herb(canvas, sway);
        case 4:
          _bladePlant(canvas, -sway, small: true);
      }
      canvas.restore();
    }
  }

  void _pot(Canvas canvas, double width, double height) {
    final half = width / 2;
    final rim = Rect.fromLTRB(-half - 2, -height, half + 2, -height + 6);
    final body = Path()
      ..moveTo(-half, -height + 5)
      ..lineTo(half, -height + 5)
      ..lineTo(half * 0.74, 0)
      ..lineTo(-half * 0.74, 0)
      ..close();
    final clay = LinearGradient(
      colors: [
        _inside(const Color(0xFF8A4A30), const Color(0xFFDB8158)),
        _inside(const Color(0xFF5E2F1F), const Color(0xFFB65A36)),
      ],
    );
    canvas.drawPath(body, Paint()..shader = clay.createShader(rim.inflate(4)));
    canvas.drawRRect(
      RRect.fromRectAndRadius(rim, const Radius.circular(2)),
      Paint()
        ..color = _inside(const Color(0xFF9A5538), const Color(0xFFE59067)),
    );
  }

  Color _leaf(double tone) => Color.lerp(
    _inside(const Color(0xFF1F4A31), const Color(0xFF2E7A48)),
    _inside(const Color(0xFF4A7A45), const Color(0xFF86C06A)),
    tone,
  )!;

  /// A leaf growing up from the origin, with a midrib.
  void _drawLeaf(Canvas canvas, double length, double width, double tone) {
    final path = Path()
      ..moveTo(0, 0)
      ..cubicTo(
        -width * 0.72,
        -length * 0.22,
        -width * 0.62,
        -length * 0.74,
        0,
        -length,
      )
      ..cubicTo(
        width * 0.62,
        -length * 0.74,
        width * 0.72,
        -length * 0.22,
        0,
        0,
      );
    canvas.drawPath(path, Paint()..color = _leaf(tone));
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, -length, width, 0));
    canvas.drawPath(path, Paint()..color = _leaf(math.max(0, tone - 0.22)));
    canvas.restore();
  }

  void _heartLeaf(Canvas canvas, double length, double width, double tone) {
    Path side(double s) => Path()
      ..moveTo(0, 0)
      ..cubicTo(
        s * width * 0.3,
        length * 0.2,
        s * width * 1.02,
        length * 0.08,
        s * width * 0.86,
        -length * 0.34,
      )
      ..cubicTo(
        s * width * 0.74,
        -length * 0.66,
        s * width * 0.26,
        -length * 0.8,
        0,
        -length,
      )
      ..close();
    canvas.drawPath(side(-1), Paint()..color = _leaf(tone));
    canvas.drawPath(side(1), Paint()..color = _leaf(math.max(0, tone - 0.2)));
    final vein = Paint()
      ..color = _leaf(math.min(1, tone + 0.35)).withValues(alpha: 0.7)
      ..strokeWidth = 0.9
      ..strokeCap = StrokeCap.round;
    for (final t in const [0.18, 0.4, 0.6]) {
      final reach = width * (0.62 - t * 0.45);
      canvas.drawLine(
        Offset(0, -length * t),
        Offset(-reach, -length * (t + 0.13)),
        vein,
      );
      canvas.drawLine(
        Offset(0, -length * t),
        Offset(reach, -length * (t + 0.13)),
        vein,
      );
    }
  }

  void _at(Canvas canvas, Offset origin, double angle, VoidCallback draw) {
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.rotate(angle);
    draw();
    canvas.restore();
  }

  void _bladePlant(Canvas canvas, double sway, {bool small = false}) {
    final scale = small ? 0.78 : 1.0;
    const blades = [
      (-0.40, 46.0, 0.25),
      (0.42, 50.0, 0.1),
      (-0.22, 66.0, 0.45),
      (0.24, 62.0, 0.35),
      (0.02, 80.0, 0.6),
    ];
    for (final (angle, length, tone) in blades) {
      _at(canvas, Offset(angle * 14, -21), angle + sway * 0.6, () {
        final l = length * scale;
        final edge = Path()
          ..moveTo(-4.2, 2)
          ..cubicTo(-7, -l * 0.45, -4.5, -l * 0.8, 0, -l)
          ..cubicTo(4.5, -l * 0.8, 7, -l * 0.45, 4.2, 2)
          ..close();
        canvas.drawPath(
          edge,
          Paint()
            ..color = _inside(const Color(0xFF7E8A4C), const Color(0xFFD5DB8B)),
        );
        canvas.save();
        canvas.translate(0, 1);
        canvas.scale(0.62, 0.95);
        canvas.drawPath(edge, Paint()..color = _leaf(tone));
        canvas.restore();
      });
    }
    _pot(canvas, 30, 23);
  }

  void _tomato(Canvas canvas, double sway) {
    canvas.drawLine(
      const Offset(3, -18),
      const Offset(3, -112),
      Paint()
        ..color = _inside(const Color(0xFF6A5638), const Color(0xFFC7A572))
        ..strokeWidth = 2.2,
    );
    Offset stemAt(double t) =>
        Offset(math.sin(t * 7) * 3 + sway * 70 * t * t, -20 - 88 * t);
    final stem = Path()..moveTo(0, -20);
    for (var t = 0.0; t <= 1.001; t += 0.1) {
      stem.lineTo(stemAt(t).dx, stemAt(t).dy);
    }
    canvas.drawPath(
      stem,
      Paint()
        ..color = _leaf(0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
    const branches = [
      (0.16, -1.0, 21.0), (0.28, 1.0, 24.0), (0.42, -1.0, 25.0), //
      (0.56, 1.0, 23.0), (0.70, -1.0, 21.0), (0.83, 1.0, 17.0),
    ];
    for (final (t, side, reach) in branches) {
      _at(canvas, stemAt(t), side * (1.18 - t * 0.35) + sway, () {
        canvas.drawLine(
          Offset.zero,
          Offset(0, -reach),
          Paint()
            ..color = _leaf(0.35)
            ..strokeWidth = 1.4,
        );
        for (final (along, turn) in const [(0.45, 0.9), (0.72, 0.75)]) {
          for (final s in const [-1.0, 1.0]) {
            _at(
              canvas,
              Offset(0, -reach * along),
              s * turn,
              () => _drawLeaf(canvas, 12, 8, 0.45 + t * 0.35),
            );
          }
        }
        _at(
          canvas,
          Offset(0, -reach * 0.9),
          0,
          () => _drawLeaf(canvas, 15, 10, 0.5 + t * 0.35),
        );
      });
    }
    _at(canvas, stemAt(1), sway, () => _drawLeaf(canvas, 14, 9, 0.9));

    void fruit(double t, double dx, double radius, Color noon, Color night) {
      final at = stemAt(t) + Offset(dx, 9);
      canvas.drawCircle(at, radius, Paint()..color = _inside(night, noon));
      canvas.drawCircle(
        at + Offset(-radius * 0.35, -radius * 0.35),
        radius * 0.24,
        Paint()..color = Colors.white.withValues(alpha: 0.5),
      );
      canvas.drawLine(
        at + Offset(-2.5, -radius + 0.6),
        at + Offset(2.5, -radius + 0.6),
        Paint()
          ..color = _leaf(0.3)
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round,
      );
    }

    const red = Color(0xFFD9402F);
    const nightRed = Color(0xFF9A3023);
    fruit(0.22, 8, 6, red, nightRed);
    fruit(0.38, -9, 5.4, red, nightRed);
    fruit(0.52, 9, 4.8, const Color(0xFFE98A35), const Color(0xFF9C5C26));
    fruit(0.66, -7, 3.8, const Color(0xFFA9BF55), const Color(0xFF66753A));
    _pot(canvas, 34, 26);
  }

  void _broadleaf(Canvas canvas, double sway) {
    const leaves = [
      (-0.94, 33.0, 19.0, 0.15), (0.98, 34.0, 19.0, 0.1), //
      (-0.50, 55.0, 24.0, 0.4), (0.54, 53.0, 24.0, 0.3), //
      (-0.14, 74.0, 26.0, 0.6), (0.22, 66.0, 20.0, 0.75),
    ];
    for (final (angle, stalk, size, tone) in leaves) {
      final lean = angle + sway * (1.2 - angle.abs() * 0.4);
      final tip = Offset(math.sin(lean) * stalk, -24 - math.cos(lean) * stalk);
      canvas.drawPath(
        Path()
          ..moveTo(0, -24)
          ..quadraticBezierTo(tip.dx * 0.25, tip.dy * 0.72, tip.dx, tip.dy),
        Paint()
          ..color = _leaf(0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
      _at(
        canvas,
        tip,
        lean * 1.25,
        () => _heartLeaf(canvas, size * 1.25, size * 0.72, tone),
      );
    }
    _pot(canvas, 40, 29);
  }

  void _herb(Canvas canvas, double sway) {
    const stems = [
      (-0.55, 34.0, 0.4), (0.56, 34.0, 0.35), (-0.27, 46.0, 0.6), //
      (0.29, 44.0, 0.55), (0.0, 54.0, 0.8),
    ];
    for (final (angle, length, tone) in stems) {
      _at(canvas, Offset(angle * 9, -20), angle + sway, () {
        canvas.drawLine(
          Offset.zero,
          Offset(0, -length),
          Paint()
            ..color = _leaf(0.4)
            ..strokeWidth = 1.7,
        );
        for (var y = 11.0; y < length; y += 10) {
          final size = 15 - y / length * 4;
          for (final s in const [-1.0, 1.0]) {
            _at(
              canvas,
              Offset(0, -y),
              s * 1.12,
              () => _drawLeaf(canvas, size, size * 0.78, tone),
            );
          }
        }
        _at(
          canvas,
          Offset(0, -length + 2),
          0,
          () => _drawLeaf(canvas, 12, 9, math.min(1, tone + 0.15)),
        );
      });
    }
    _pot(canvas, 32, 23);
  }

  void _hangingPlants(
    Canvas canvas,
    double left,
    double right,
    double eave,
    double unit,
  ) {
    final width = right - left;
    for (final (at, seed) in const [(0.21, 0), (0.79, 1)]) {
      canvas.save();
      canvas.translate(left + width * at, eave - 14 * unit);
      canvas.scale(unit * 0.92);
      canvas.rotate(_wave(7 + seed * 4, seed * 0.4) * 0.02);
      final wire = Paint()
        ..color = _inside(const Color(0xFF77877C), const Color(0xFF93A69A))
        ..strokeWidth = 1;
      canvas.drawLine(const Offset(0, -34), const Offset(-13, 0), wire);
      canvas.drawLine(const Offset(0, -34), const Offset(13, 0), wire);
      for (var i = 0; i < 6; i++) {
        final x = -12.0 + i * 4.8;
        final length = 20 + ((i * 7 + seed * 5) % 4) * 6.0;
        for (var y = 0.0; y < length; y += 6.5) {
          final drift = math.sin(y * 0.12 + i) * 2.5 + (x * y) * 0.012;
          for (final s in const [-1.0, 1.0]) {
            _at(
              canvas,
              Offset(x + drift, y + 2),
              math.pi + s * 0.85,
              () => _drawLeaf(canvas, 9, 7, 0.35 + (i % 3) * 0.2),
            );
          }
        }
      }
      canvas.drawPath(
        Path()
          ..moveTo(-15, -3)
          ..lineTo(15, -3)
          ..quadraticBezierTo(12, 11, 0, 11)
          ..quadraticBezierTo(-12, 11, -15, -3)
          ..close(),
        Paint()
          ..color = _inside(const Color(0xFF6B3A27), const Color(0xFFCB6F47)),
      );
      canvas.restore();
    }
  }

  void _dripLine(
    Canvas canvas,
    double left,
    double right,
    double pipe,
    double bench,
    double unit,
  ) {
    canvas.drawLine(
      Offset(left, pipe),
      Offset(right, pipe),
      Paint()
        ..color = _lit(const Color(0xFF55707C), const Color(0xFF6C8894))
        ..strokeWidth = 3.4 * unit,
    );
    final width = right - left;
    final nozzle = Paint()
      ..color = _lit(const Color(0xFF3E5560), const Color(0xFF4D6672));
    final water = Color.lerp(
      const Color(0xFF3F86BF),
      const Color(0xFF3D8FD1),
      daylight,
    )!;
    if (flow.value > 0) {
      canvas.drawLine(
        Offset(left, pipe),
        Offset(right, pipe),
        Paint()
          ..color = water.withValues(alpha: flow.value)
          ..strokeWidth = 1.6 * unit,
      );
    }
    for (var i = 0; i < _plantSpots.length; i++) {
      final x = left + width * _plantSpots[i];
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, pipe + 3 * unit),
            width: 8 * unit,
            height: 5 * unit,
          ),
          Radius.circular(1.5 * unit),
        ),
        nozzle,
      );
      if (flow.value <= 0) continue;
      final fall = bench - 20 * unit - pipe;
      for (var j = 0; j < 14; j++) {
        // 66 falls per 60-second loop, spread evenly.
        final t = (clock.value * 66 + j / 14 + i * 0.137) % 1;
        final spread = ((j * 5 + i * 3) % 7 - 3) / 3;
        final y = pipe + 6 * unit + fall * t * (0.35 + 0.65 * t);
        final dx = spread * 21 * unit * math.sqrt(t);
        final long = (3 + 6 * t) * unit;
        canvas.drawLine(
          Offset(x + dx, y),
          Offset(x + dx + spread * 0.8 * unit, y + long),
          Paint()
            ..color = water.withValues(
              alpha: flow.value * 0.85 * (1 - math.pow(t, 6)),
            )
            ..strokeWidth = 2 * unit
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  /// Fog near the floor and beads on the glass once the air gets humid.
  void _humidity(Canvas canvas, Rect bounds, double unit) {
    final damp = ((humidity - 55) / 40).clamp(0.0, 1.0);
    if (damp == 0) return;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.white.withValues(alpha: 0.34 * damp),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0, 0.7],
        ).createShader(bounds),
    );
    final random = math.Random(21);
    final bead = Paint()
      ..color = Colors.white.withValues(alpha: 0.3 + 0.35 * daylight);
    for (var i = 0; i < (damp * 110).round(); i++) {
      canvas.drawCircle(
        Offset(
          bounds.left + random.nextDouble() * bounds.width,
          bounds.top + random.nextDouble() * bounds.height,
        ),
        (0.6 + random.nextDouble() * 1.2) * unit,
        bead,
      );
    }
  }

  void _controlBox(Canvas canvas, Offset at, double unit) {
    final box = RRect.fromRectAndRadius(
      Rect.fromCenter(center: at, width: 26 * unit, height: 20 * unit),
      Radius.circular(3 * unit),
    );
    canvas.drawRRect(
      box,
      Paint()..color = _lit(const Color(0xFFB9C4BC), const Color(0xFFFBFDFB)),
    );
    canvas.drawRRect(
      box,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 * unit
        ..color = const Color(0xFF7F9186),
    );
    canvas.drawRect(
      Rect.fromLTWH(at.dx - 9 * unit, at.dy - 6 * unit, 18 * unit, 6 * unit),
      Paint()..color = const Color(0xFF24513A),
    );
    if (status != SceneStatus.off) {
      final text = Paint()
        ..strokeWidth = 1.1 * unit
        ..color = const Color(0xFF9BE3B4);
      for (final (row, length) in const [(-4.1, 13.0), (-1.9, 9.0)]) {
        final start = at + Offset(-7 * unit, row * unit);
        canvas.drawLine(start, start + Offset(length * unit, 0), text);
      }
    }
    final lamp = switch (status) {
      SceneStatus.off => const Color(0xFF9AA79F),
      SceneStatus.live => const Color(0xFF2FB463),
      SceneStatus.trouble => const Color(0xFFE08A1E),
    };
    canvas.drawCircle(
      at + Offset(0, 5 * unit),
      2.4 * unit,
      Paint()..color = lamp,
    );
  }

  @override
  bool shouldRepaint(_GreenhousePainter old) =>
      old.daylight != daylight ||
      old.humidity != humidity ||
      old.status != status ||
      old.topInset != topInset;
}
