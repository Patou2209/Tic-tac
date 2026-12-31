import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Drapeau officiel de la République Démocratique du Congo
/// — Fond bleu ciel
/// — Bande diagonale rouge bordée de jaune (du coin inférieur gauche
///   au coin supérieur droit)
/// — Étoile jaune à cinq branches dans le canton supérieur gauche
class DrcFlag extends StatelessWidget {
  final double width;
  final double height;
  final double borderRadius;

  const DrcFlag({
    super.key,
    this.width = 18,
    this.height = 12,
    this.borderRadius = 2,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        border:
            Border.all(color: Colors.black.withValues(alpha: 0.12), width: 0.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: CustomPaint(
          size: Size(width, height),
          painter: _DrcFlagPainter(),
        ),
      ),
    );
  }
}

class _DrcFlagPainter extends CustomPainter {
  // Couleurs officielles du drapeau de la RDC
  static const Color _blue = Color(0xFF007FFF); // Bleu ciel
  static const Color _yellow = Color(0xFFF7D618); // Jaune
  static const Color _red = Color(0xFFCE1021); // Rouge

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // ── Fond bleu ciel ──
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = _blue);

    // ── Bande diagonale : jaune (large) puis rouge (au centre) ──
    // Du coin inférieur gauche au coin supérieur droit
    final start = Offset(0, h);
    final end = Offset(w, 0);

    final yellowBand = Paint()
      ..color = _yellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.40
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(start, end, yellowBand);

    final redBand = Paint()
      ..color = _red
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.26
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(start, end, redBand);

    // ── Étoile jaune à 5 branches (canton supérieur gauche) ──
    final starCenter = Offset(w * 0.20, h * 0.28);
    final outerR = h * 0.20;
    final innerR = outerR * 0.42;
    final starPath = Path();
    for (int i = 0; i < 10; i++) {
      final r = i.isEven ? outerR : innerR;
      final angle = -math.pi / 2 + i * math.pi / 5;
      final p = Offset(
        starCenter.dx + r * math.cos(angle),
        starCenter.dy + r * math.sin(angle),
      );
      if (i == 0) {
        starPath.moveTo(p.dx, p.dy);
      } else {
        starPath.lineTo(p.dx, p.dy);
      }
    }
    starPath.close();
    canvas.drawPath(starPath, Paint()..color = _yellow);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
