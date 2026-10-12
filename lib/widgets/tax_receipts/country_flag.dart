import 'package:flutter/material.dart';

/// A small drawn flag for the two countries tax receipts follow the rules of.
///
/// Drawn rather than shipped as assets or emoji: an emoji renders differently on every platform
/// (and as two letters on some), and nothing here needs a file. Each is simplified on purpose —
/// at 16px a flag is a colour and a shape, not a heraldic drawing.
class CountryFlag extends StatelessWidget {
  /// `CA` or `US`; anything else draws a neutral globe-grey tile.
  final String country;
  final double width;

  const CountryFlag({super.key, required this.country, this.width = 20});

  double get height => width * 0.7;

  @override
  Widget build(BuildContext context) {
    final code = country.toUpperCase();
    return Semantics(
      label: switch (code) {
        'CA' => 'Canada',
        'US' => 'United States',
        _ => 'Flag',
      },
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(width * 0.14),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(width * 0.14),
            border: Border.all(color: const Color(0x1F000000), width: 0.6),
          ),
          child: SizedBox(
            width: width,
            height: height,
            child: CustomPaint(painter: _FlagPainter(code)),
          ),
        ),
      ),
    );
  }
}

class _FlagPainter extends CustomPainter {
  final String code;
  const _FlagPainter(this.code);

  static const _red = Color(0xFFD52B1E);
  static const _white = Color(0xFFFFFFFF);
  static const _blue = Color(0xFF1F3A7A);

  @override
  void paint(Canvas canvas, Size size) {
    switch (code) {
      case 'CA':
        _canada(canvas, size);
      case 'US':
        _usa(canvas, size);
      default:
        canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFD6D3CE));
    }
  }

  void _canada(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _white);
    final band = size.width * 0.25;
    final red = Paint()..color = _red;
    canvas.drawRect(Rect.fromLTWH(0, 0, band, size.height), red);
    canvas.drawRect(Rect.fromLTWH(size.width - band, 0, band, size.height), red);

    // A simplified maple leaf, centred in the white field.
    const pts = <Offset>[
      Offset(0.50, 0.04), Offset(0.58, 0.22), Offset(0.70, 0.16), Offset(0.66, 0.40), Offset(0.84, 0.33),
      Offset(0.79, 0.46), Offset(0.96, 0.55), Offset(0.73, 0.68), Offset(0.77, 0.80), Offset(0.55, 0.75),
      Offset(0.55, 0.96), Offset(0.45, 0.96), Offset(0.45, 0.75), Offset(0.23, 0.80), Offset(0.27, 0.68),
      Offset(0.04, 0.55), Offset(0.21, 0.46), Offset(0.16, 0.33), Offset(0.34, 0.40), Offset(0.30, 0.16),
      Offset(0.42, 0.22),
    ];
    final leaf = size.height * 0.78;
    final origin = Offset((size.width - leaf) / 2, (size.height - leaf) / 2);
    final path = Path()..moveTo(origin.dx + pts.first.dx * leaf, origin.dy + pts.first.dy * leaf);
    for (final p in pts.skip(1)) {
      path.lineTo(origin.dx + p.dx * leaf, origin.dy + p.dy * leaf);
    }
    path.close();
    canvas.drawPath(path, red);
  }

  void _usa(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _white);
    const stripes = 7;
    final h = size.height / stripes;
    final red = Paint()..color = _red;
    for (var i = 0; i < stripes; i += 2) {
      canvas.drawRect(Rect.fromLTWH(0, i * h, size.width, h + 0.3), red);
    }
    final canton = Rect.fromLTWH(0, 0, size.width * 0.44, h * 4);
    canvas.drawRect(canton, Paint()..color = _blue);
    final star = Paint()..color = _white;
    final r = size.width * 0.018;
    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < 3; col++) {
        canvas.drawCircle(
          Offset(canton.left + canton.width * (0.2 + col * 0.3), canton.top + canton.height * (0.22 + row * 0.28)),
          r,
          star,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_FlagPainter old) => old.code != code;
}
