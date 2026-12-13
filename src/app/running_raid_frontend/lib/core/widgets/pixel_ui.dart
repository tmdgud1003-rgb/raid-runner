import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/pixel_theme.dart';

enum PixelIconKind {
  belt,
  camera,
  calendar,
  chat,
  check,
  clock,
  close,
  cloud,
  compass,
  earbuds,
  fire,
  flag,
  headband,
  heart,
  menu,
  outfit,
  pause,
  play,
  runner,
  shield,
  shoe,
  sun,
  sword,
  target,
  trophy,
  user,
  watch,
}

class PixelFrame extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color innerBorderColor;
  final Color outerBorderColor;
  final double borderWidth;

  const PixelFrame({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.color = const Color(0xFF22332F),
    this.innerBorderColor = const Color(0xFFC89D54),
    this.outerBorderColor = const Color(0xFF1E160D),
    this.borderWidth = 2,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: outerBorderColor,
      padding: EdgeInsets.all(borderWidth),
      child: Container(
        color: innerBorderColor,
        padding: EdgeInsets.all(borderWidth),
        child: Container(color: color, padding: padding, child: child),
      ),
    );
  }
}

class PixelFrameButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color innerBorderColor;
  final Color outerBorderColor;

  const PixelFrameButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.padding = const EdgeInsets.all(8),
    this.color = const Color(0xFF22332F),
    this.innerBorderColor = const Color(0xFFC89D54),
    this.outerBorderColor = const Color(0xFF1E160D),
  });

  @override
  State<PixelFrameButton> createState() => _PixelFrameButtonState();
}

class _PixelFrameButtonState extends State<PixelFrameButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _setPressed(true) : null,
        onTapUp: enabled ? (_) => _setPressed(false) : null,
        onTapCancel: enabled ? () => _setPressed(false) : null,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 75),
          transform: Matrix4.translationValues(0, _pressed ? 2 : 0, 0),
          child: PixelFrame(
            padding: widget.padding,
            color: widget.color,
            innerBorderColor: widget.innerBorderColor,
            outerBorderColor: widget.outerBorderColor,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class PixelPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color borderColor;
  final Color highlightColor;
  final Color shadowColor;
  final double borderWidth;

  const PixelPanel({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.color = PixelTheme.panel,
    this.borderColor = PixelTheme.mint,
    this.highlightColor = const Color(0xFFB7F7CC),
    this.shadowColor = const Color(0xFF07100D),
    this.borderWidth = 2,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: borderColor,
      padding: EdgeInsets.all(borderWidth),
      child: Container(
        decoration: BoxDecoration(
          color: color,
          border: Border(
            top: BorderSide(color: highlightColor, width: 1),
            left: BorderSide(color: highlightColor, width: 1),
            right: BorderSide(color: shadowColor, width: 1),
            bottom: BorderSide(color: shadowColor, width: 1),
          ),
        ),
        padding: padding,
        child: child,
      ),
    );
  }
}

class PixelCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color borderColor;

  const PixelCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.color = PixelTheme.darkSlate,
    this.borderColor = PixelTheme.mint,
  });

  @override
  Widget build(BuildContext context) {
    return PixelPanel(
      padding: padding,
      color: color,
      borderColor: borderColor,
      child: child,
    );
  }
}

class PixelButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final Color color;
  final Color borderColor;
  final Color highlightColor;
  final Color shadowColor;
  final EdgeInsetsGeometry padding;

  const PixelButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.color = PixelTheme.amber,
    this.borderColor = PixelTheme.ivory,
    this.highlightColor = const Color(0xFFFFF1C9),
    this.shadowColor = const Color(0xFF6D3B08),
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
  });

  @override
  State<PixelButton> createState() => _PixelButtonState();
}

class _PixelButtonState extends State<PixelButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final isEnabled = widget.onPressed != null;

    return Semantics(
      button: true,
      enabled: isEnabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: isEnabled ? (_) => _setPressed(true) : null,
        onTapUp: isEnabled ? (_) => _setPressed(false) : null,
        onTapCancel: isEnabled ? () => _setPressed(false) : null,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 75),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _pressed ? 2 : 0, 0),
          padding: widget.padding,
          decoration: BoxDecoration(
            color: isEnabled ? widget.color : PixelTheme.darkSlate,
            border: Border(
              top: BorderSide(color: widget.highlightColor, width: 2),
              left: BorderSide(color: widget.highlightColor, width: 2),
              right: BorderSide(color: widget.shadowColor, width: 2),
              bottom: BorderSide(color: widget.shadowColor, width: 2),
            ),
          ),
          child: Center(child: widget.child),
        ),
      ),
    );
  }
}

class PixelBadge extends StatelessWidget {
  final String label;
  final Color color;
  final PixelIconKind? icon;

  const PixelBadge({
    super.key,
    required this.label,
    this.color = PixelTheme.mint,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return PixelPanel(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: PixelTheme.darkSlate,
      borderColor: color,
      highlightColor: color.withValues(alpha: 0.7),
      shadowColor: PixelTheme.deepForest,
      borderWidth: 1.5,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            PixelIcon(icon!, size: 14, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class PixelIcon extends StatelessWidget {
  final PixelIconKind kind;
  final double size;
  final Color color;

  const PixelIcon(
    this.kind, {
    super.key,
    this.size = 24,
    this.color = PixelTheme.mint,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: PixelIconPainter(kind: kind, color: color),
    );
  }
}

class PixelIconPainter extends CustomPainter {
  final PixelIconKind kind;
  final Color color;

  const PixelIconPainter({required this.kind, required this.color});

  static const Map<PixelIconKind, List<String>> _patterns = {
    PixelIconKind.belt: [
      '.########.',
      '##########',
      '##.####.##',
      '##.####.##',
      '##########',
      '.########.',
      '....##....',
      '....##....',
    ],
    PixelIconKind.camera: [
      '..########..',
      '.##......##.',
      '##.##..##.##',
      '##........##',
      '##.######.##',
      '##.######.##',
      '.##......##.',
      '..########..',
    ],
    PixelIconKind.calendar: [
      '########',
      '#.#..#.#',
      '########',
      '#..##..#',
      '#..##..#',
      '#..##..#',
      '########',
      '........',
    ],
    PixelIconKind.chat: [
      '########',
      '#......#',
      '#......#',
      '#......#',
      '########',
      '...##...',
      '..##....',
      '........',
    ],
    PixelIconKind.check: [
      '.......#',
      '......##',
      '#....##.',
      '##..##..',
      '.####...',
      '..##....',
      '........',
      '........',
    ],
    PixelIconKind.clock: [
      '..####..',
      '.######.',
      '##....##',
      '##.##.##',
      '##.##.##',
      '##....##',
      '.######.',
      '..####..',
    ],
    PixelIconKind.cloud: [
      '....##....',
      '..######..',
      '.########.',
      '##########',
      '##########',
      '.########.',
      '..........',
      '..........',
    ],
    PixelIconKind.compass: [
      '..######..',
      '.##....##.',
      '##..##..##',
      '##.####.##',
      '##..##..##',
      '##.####.##',
      '##..##..##',
      '.##....##.',
      '..######..',
    ],
    PixelIconKind.earbuds: [
      '.##....##.',
      '.##....##.',
      '.##....##.',
      '.##....##.',
      '..##..##..',
      '...####...',
      '....##....',
      '..........',
    ],
    PixelIconKind.close: [
      '##....##',
      '.##..##.',
      '..####..',
      '...##...',
      '...##...',
      '..####..',
      '.##..##.',
      '##....##',
    ],
    PixelIconKind.fire: [
      '...##...',
      '..####..',
      '.##.###.',
      '#######.',
      '######..',
      '.#####..',
      '..###...',
      '...#....',
    ],
    PixelIconKind.flag: [
      '##......',
      '###.....',
      '####....',
      '#####...',
      '####....',
      '###.....',
      '##......',
      '##......',
    ],
    PixelIconKind.heart: [
      '.##..##.',
      '########',
      '########',
      '.######.',
      '..####..',
      '...##...',
      '........',
      '........',
    ],
    PixelIconKind.headband: [
      '..########..',
      '############',
      '##........##',
      '##........##',
      '############',
      '..########..',
      '............',
      '............',
    ],
    PixelIconKind.menu: [
      '........',
      '........',
      '########',
      '########',
      '........',
      '########',
      '########',
      '........',
    ],
    PixelIconKind.outfit: [
      '..##....##..',
      '.##########.',
      '############',
      '...######...',
      '...######...',
      '...######...',
      '...##..##....',
      '...##..##....',
    ],
    PixelIconKind.pause: [
      '##..##..',
      '##..##..',
      '##..##..',
      '##..##..',
      '##..##..',
      '##..##..',
      '........',
      '........',
    ],
    PixelIconKind.play: [
      '##......',
      '####....',
      '######..',
      '########',
      '######..',
      '####....',
      '##......',
      '........',
    ],
    PixelIconKind.runner: [
      '....##....',
      '....##....',
      '...####...',
      '.....##...',
      '....###...',
      '...##.##..',
      '..##...##.',
      '..........',
      '.##..##....',
      '##....##...',
    ],
    PixelIconKind.shield: [
      '..######..',
      '.########.',
      '##########',
      '##########',
      '.########.',
      '..######..',
      '...####...',
      '....##....',
    ],
    PixelIconKind.shoe: [
      '.....##...',
      '....###...',
      '...####...',
      '..#####...',
      '.######...',
      '##########',
      '##########',
      '.########.',
    ],
    PixelIconKind.sun: [
      '...##...',
      '.##..##.',
      '##.##.##',
      '..####..',
      '..####..',
      '##.##.##',
      '.##..##.',
      '...##...',
    ],
    PixelIconKind.sword: [
      '.......##.',
      '......##..',
      '.....##...',
      '....##....',
      '...##.....',
      '..##......',
      '.##.......',
      '##........',
    ],
    PixelIconKind.target: [
      '..######..',
      '.##....##.',
      '##.####.##',
      '##.#..#.##',
      '##.#..#.##',
      '##.####.##',
      '##......##',
      '.##....##.',
      '..######..',
    ],
    PixelIconKind.trophy: [
      '..######..',
      '.########.',
      '.##....##.',
      '.##....##.',
      '..######..',
      '....##....',
      '..######..',
      '..######..',
    ],
    PixelIconKind.user: [
      '...####...',
      '..######..',
      '..######..',
      '...####...',
      '....##....',
      '..######..',
      '.########.',
      '##########',
    ],
    PixelIconKind.watch: [
      '...####...',
      '...####...',
      '.########.',
      '##.####.##',
      '##.####.##',
      '.########.',
      '...####...',
      '...####...',
    ],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final pattern = _patterns[kind]!;
    final cellWidth = size.width / pattern.first.length;
    final cellHeight = size.height / pattern.length;
    final paint = Paint()
      ..color = color
      ..isAntiAlias = false;

    for (var y = 0; y < pattern.length; y++) {
      for (var x = 0; x < pattern[y].length; x++) {
        if (pattern[y][x] == '#') {
          canvas.drawRect(
            Rect.fromLTWH(x * cellWidth, y * cellHeight, cellWidth, cellHeight),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant PixelIconPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}

Future<Uint8List?> pixelIconPng(
  PixelIconKind kind, {
  Color color = PixelTheme.mint,
  int size = 96,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  PixelIconPainter(
    kind: kind,
    color: color,
  ).paint(canvas, Size.square(size.toDouble()));
  final image = await recorder.endRecording().toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data?.buffer.asUint8List();
}

class PixelMapViewport extends StatelessWidget {
  final Widget child;

  const PixelMapViewport({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        const Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _PixelMapFramePainter()),
          ),
        ),
      ],
    );
  }
}

class _PixelMapFramePainter extends CustomPainter {
  const _PixelMapFramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0xFFF4E8D1).withValues(alpha: 0.05)
      ..strokeWidth = 0.65
      ..isAntiAlias = false;

    for (double x = 6; x < size.width; x += 12) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 6; y < size.height; y += 12) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final outerBorder = Paint()
      ..color = const Color(0xFF1E160D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..isAntiAlias = false;
    canvas.drawRect(Offset.zero & size, outerBorder);

    final innerBorder = Paint()
      ..color = const Color(0xFFC89D54)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..isAntiAlias = false;
    canvas.drawRect(
      Rect.fromLTWH(2, 2, size.width - 4, size.height - 4),
      innerBorder,
    );
  }

  @override
  bool shouldRepaint(covariant _PixelMapFramePainter oldDelegate) => false;
}
