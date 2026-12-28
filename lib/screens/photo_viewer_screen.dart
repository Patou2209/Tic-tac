import 'package:flutter/material.dart';

import '../widgets/ad_image.dart';

/// Visionneuse plein écran des photos d'une annonce.
///
/// L'acheteur examine souvent le détail d'un article avant de contacter
/// le vendeur : la photo est donc affichable en grand, avec zoom par
/// pincement et double-tape, et défilement entre les photos.
class PhotoViewerScreen extends StatefulWidget {
  final List<String> photos;
  final int initialIndex;
  final String title;

  const PhotoViewerScreen({
    super.key,
    required this.photos,
    this.initialIndex = 0,
    this.title = '',
  });

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.photos.length - 1);
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final multiple = widget.photos.length > 1;
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.35),
        elevation: 0,
        foregroundColor: Colors.white,
        title: Text(
          multiple
              ? '${_index + 1} / ${widget.photos.length}'
              : (widget.title.isEmpty ? 'Photo' : widget.title),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.photos.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => _ZoomablePhoto(url: widget.photos[i]),
          ),
          if (multiple)
            Positioned(
              left: 0,
              right: 0,
              bottom: 26,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  widget.photos.length,
                  (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _index ? 18 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: i == _index
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Une photo zoomable : pincement, et double-tape pour agrandir/réduire.
class _ZoomablePhoto extends StatefulWidget {
  final String url;
  const _ZoomablePhoto({required this.url});

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto> {
  final TransformationController _tc = TransformationController();
  TapDownDetails? _lastTap;

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    if (_tc.value != Matrix4.identity()) {
      _tc.value = Matrix4.identity();
      return;
    }
    final pos = _lastTap?.localPosition;
    if (pos == null) return;
    _tc.value = Matrix4.identity()
      ..translateByDouble(-pos.dx * 1.6, -pos.dy * 1.6, 0, 1)
      ..scaleByDouble(2.6, 2.6, 2.6, 1);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (d) => _lastTap = d,
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _tc,
        minScale: 1,
        maxScale: 5,
        child: Center(
          child: AdImage(widget.url, fit: BoxFit.contain),
        ),
      ),
    );
  }
}
