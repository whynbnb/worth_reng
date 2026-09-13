import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;

/// 挑选并压缩图片。
///
/// - 原图最长边压缩到 1600px（JPEG，质量 85）
/// - 缩略图最长边压缩到 320px（JPEG，质量 70）
class ImageService {
  static const int _maxSide = 1600;
  static const int _thumbSide = 320;

  Future<PickedImage?> pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
      allowMultiple: false,
    );
    final file = result?.files.single;
    if (file == null || file.bytes == null) return null;
    return _process(file.bytes!, file.name);
  }

  Future<List<PickedImage>> pickMultiple() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
      allowMultiple: true,
    );
    final files = result?.files;
    if (files == null) return const [];
    final out = <PickedImage>[];
    for (final f in files) {
      if (f.bytes == null) continue;
      try {
        out.add(await _process(f.bytes!, f.name));
      } catch (_) {
        // 跳过无法解码的文件
      }
    }
    return out;
  }

  Future<PickedImage> _process(Uint8List raw, String fileName) async {
    final decoded = img.decodeImage(raw);
    if (decoded == null) {
      throw const FormatException('无法解码所选图片');
    }
    final full = _downscale(decoded, _maxSide);
    final thumb = _downscale(decoded, _thumbSide);
    return PickedImage(
      full: Uint8List.fromList(img.encodeJpg(full, quality: 85)),
      thumb: Uint8List.fromList(img.encodeJpg(thumb, quality: 70)),
      fileName: fileName,
    );
  }

  img.Image _downscale(img.Image src, int maxSide) {
    final w = src.width, h = src.height;
    if (w <= maxSide && h <= maxSide) return src;
    if (w >= h) {
      return img.copyResize(src, width: maxSide);
    }
    return img.copyResize(src, height: maxSide);
  }
}

class PickedImage {
  final Uint8List full;
  final Uint8List thumb;
  final String fileName;

  const PickedImage({
    required this.full,
    required this.thumb,
    required this.fileName,
  });
}
