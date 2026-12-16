import 'package:flutter/material.dart';

class PixelWalkMedal extends StatelessWidget {
  final int year;
  final int month;
  final double size;
  final Color ink;
  final Color fill;
  final Color rim;
  final String? milestoneCode;

  const PixelWalkMedal({
    super.key,
    required this.year,
    required this.month,
    required this.size,
    required this.ink,
    required this.fill,
    required this.rim,
    this.milestoneCode,
  });

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _PixelMedalPainter(year, month, ink, fill, rim, milestoneCode),
    ),
  );
}

class _PixelMedalPainter extends CustomPainter {
  final int year;
  final int month;
  final Color ink;
  final Color fill;
  final Color rim;
  final String? milestoneCode;
  const _PixelMedalPainter(
    this.year,
    this.month,
    this.ink,
    this.fill,
    this.rim,
    this.milestoneCode,
  );

  static const _paw = [
    '....##.....##....',
    '...####...####...',
    '...####...####...',
    '....##.....##....',
    '.##...........##.',
    '####.........####',
    '####.........####',
    '.##....###....##.',
    '......#####......',
    '....#########....',
    '...###########...',
    '...###########...',
    '....####.####....',
    '.....##...##.....',
  ];
  static const _snow = [
    '...#...',
    '.#.#.#.',
    '..###..',
    '#######',
    '..###..',
    '.#.#.#.',
    '...#...',
  ];
  static const _flower = [
    '..##...',
    '.####..',
    '##..###',
    '###.###',
    '.#####.',
    '.##.##.',
    '..#.#..',
  ];
  static const _sun = [
    '#..#..#',
    '.#...#.',
    '..###..',
    '#.###.#',
    '..###..',
    '.#...#.',
    '#..#..#',
  ];
  static const _leaf = [
    '....##.',
    '..#####',
    '.######',
    '####.##',
    '###.##.',
    '.#.##..',
    '#......',
  ];
  static const _font = {
    'F': ['###', '#..', '##.', '#..', '#..'],
    'L': ['#..', '#..', '#..', '#..', '###'],
    'K': ['#.#', '#.#', '##.', '#.#', '#.#'],
    '0': ['###', '#.#', '#.#', '#.#', '###'],
    '1': ['.#.', '##.', '.#.', '.#.', '###'],
    '2': ['###', '..#', '###', '#..', '###'],
    '3': ['###', '..#', '###', '..#', '###'],
    '4': ['#.#', '#.#', '###', '..#', '..#'],
    '5': ['###', '#..', '###', '..#', '###'],
    '6': ['###', '#..', '###', '#.#', '###'],
    '7': ['###', '..#', '.#.', '.#.', '.#.'],
    '8': ['###', '#.#', '###', '#.#', '###'],
    '9': ['###', '#.#', '###', '..#', '###'],
    'W': ['#.#', '#.#', '#.#', '###', '#.#'],
    'I': ['###', '.#.', '.#.', '.#.', '###'],
    'N': ['#.#', '###', '###', '###', '#.#'],
    'T': ['###', '.#.', '.#.', '.#.', '.#.'],
    'E': ['###', '#..', '##.', '#..', '###'],
    'R': ['##.', '#.#', '##.', '#.#', '#.#'],
    'S': ['###', '#..', '###', '..#', '###'],
    'P': ['###', '#.#', '###', '#..', '#..'],
    'G': ['###', '#..', '#.#', '#.#', '###'],
    'U': ['#.#', '#.#', '#.#', '#.#', '###'],
    'M': ['#.#', '###', '###', '#.#', '#.#'],
    'A': ['.#.', '#.#', '###', '#.#', '#.#'],
  };

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 64, size.height / 64);
    final paint = Paint()..isAntiAlias = false;
    final shine = Color.lerp(fill, Colors.white, 0.65)!;
    final shadow = Color.lerp(ink, Colors.black, 0.2)!;
    // Integer cells keep the edge, bevel and lettering on the same pixel grid.
    for (var y = 0; y < 64; y++) {
      for (var x = 0; x < 64; x++) {
        final dx = x - 31.5;
        final dy = y - 30.5;
        final distance = dx * dx + dy * dy;
        final below = dx * dx + (dy - 2) * (dy - 2);
        Color? color;
        if (below <= 29.5 * 29.5) color = shadow;
        if (distance <= 29.5 * 29.5) {
          color = distance > 28.3 * 28.3
              ? ink
              : distance > 25.5 * 25.5
              ? (x + y < 62 ? shine : rim)
              : distance > 24.3 * 24.3
              ? rim
              : y < 23
              ? Color.lerp(fill, Colors.white, 0.2)!
              : y > 43
              ? Color.lerp(fill, rim, 0.12)!
              : fill;
        }
        if (color != null) {
          paint.color = color;
          canvas.drawRect(
            Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
            paint,
          );
        }
      }
    }
    void stamp(List<String> rows, int x, int y, Color color, [int scale = 1]) {
      paint.color = color;
      for (var row = 0; row < rows.length; row++) {
        for (var col = 0; col < rows[row].length; col++) {
          if (rows[row][col] == '#') {
            canvas.drawRect(
              Rect.fromLTWH(
                (x + col * scale).toDouble(),
                (y + row * scale).toDouble(),
                scale.toDouble(),
                scale.toDouble(),
              ),
              paint,
            );
          }
        }
      }
    }

    void text(String value, int y, Color color, [int scale = 1]) {
      final width = (value.length * 4 - 1) * scale;
      final x = ((64 - width) / 2).floor();
      for (var i = 0; i < value.length; i++) {
        stamp(_font[value[i]]!, x + i * 4 * scale, y, color, scale);
      }
    }

    final winter = month == 12 || month <= 2;
    final spring = month >= 3 && month <= 5;
    final summer = month >= 6 && month <= 8;
    final motif = milestoneCode != null
        ? const [
            '.#####.',
            '.#...#.',
            '.#.###.',
            '.#.....',
            '.#.....',
            '.#.....',
            '###....',
          ]
        : winter
        ? _snow
        : spring
        ? _flower
        : summer
        ? _sun
        : _leaf;
    text(year.toString(), 9, ink);
    stamp(_paw, 21, 18, shine);
    stamp(_paw, 20, 17, ink);
    stamp(motif, 42, 18, ink);
    text(
      milestoneCode == 'FIRST_WALK'
          ? '01'
          : milestoneCode != null
          ? '10'
          : month.toString().padLeft(2, '0'),
      36,
      ink,
      2,
    );
    text(
      milestoneCode == 'FIRST_WALK'
          ? 'FIRST'
          : milestoneCode == 'WALKS_10'
          ? 'WALKS'
          : milestoneCode == 'DISTANCE_10KM'
          ? 'KM'
          : winter
          ? 'WINTER'
          : spring
          ? 'SPRING'
          : summer
          ? 'SUMMER'
          : 'AUTUMN',
      49,
      ink,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PixelMedalPainter oldDelegate) =>
      oldDelegate.year != year ||
      oldDelegate.month != month ||
      oldDelegate.ink != ink ||
      oldDelegate.fill != fill ||
      oldDelegate.rim != rim ||
      oldDelegate.milestoneCode != milestoneCode;
}
