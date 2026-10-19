import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Affiche une photo d'annonce quelle que soit sa source :
/// - data URI base64 (`data:image/jpeg;base64,...`) → photos uploadées
/// - URL réseau (`https://...`) → photos des annonces de démonstration
class AdImage extends StatelessWidget {
  final String src;
  final BoxFit fit;
  final double? width;
  final double? height;

  const AdImage(
    this.src, {
    super.key,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
  });

  static final Map<String, Uint8List> _cache = {};

  @override
  Widget build(BuildContext context) {
    if (src.startsWith('data:image')) {
      Uint8List? bytes = _cache[src];
      if (bytes == null) {
        try {
          bytes = base64Decode(src.substring(src.indexOf(',') + 1));
          // Mémoriser seulement un nombre raisonnable d'images
          if (_cache.length > 40) _cache.clear();
          _cache[src] = bytes;
        } catch (_) {
          return _placeholder();
        }
      }
      return Image.memory(
        bytes,
        fit: fit,
        width: width,
        height: height,
        gaplessPlayback: true,
      );
    }
    if (src.isEmpty) return _placeholder();
    return Image.network(
      src,
      fit: fit,
      width: width,
      height: height,
      errorBuilder: (_, __, ___) => _placeholder(),
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          width: width,
          height: height,
          color: AppColors.background,
          child: const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: AppColors.primaryGreen),
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder() => Container(
        width: width,
        height: height,
        color: AppColors.background,
        child: const Center(
          child: Icon(Icons.image_not_supported_outlined,
              color: AppColors.textLight, size: 32),
        ),
      );
}
