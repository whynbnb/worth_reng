import 'dart:typed_data';

import 'package:flutter/material.dart';

/// 全屏图片查看器
class ImageViewer extends StatefulWidget {
  final List<Uint8List> images;
  final List<String> captions;
  final int initialIndex;

  const ImageViewer({
    super.key,
    required this.images,
    this.captions = const [],
    this.initialIndex = 0,
  });

  static void show(
    BuildContext context, {
    required List<Uint8List> images,
    List<String> captions = const [],
    int initialIndex = 0,
  }) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => ImageViewer(
        images: images,
        captions: captions,
        initialIndex: initialIndex,
      ),
    ));
  }

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.images.length - 1);
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            itemCount: widget.images.length,
            controller: _controller,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (context, i) {
              return Center(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: Image.memory(
                    widget.images[i],
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  ),
                ),
              );
            },
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ),
          if (widget.captions.isNotEmpty &&
              widget.captions[_index].isNotEmpty)
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                margin: const EdgeInsets.only(bottom: 24),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  '${_index + 1}/${widget.images.length}  ${widget.captions[_index]}',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
