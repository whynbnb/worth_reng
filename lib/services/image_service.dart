import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// 挑选并压缩图片。
///
/// - 原图最长边压缩到 1600px（JPEG，质量 85）
/// - 缩略图最长边压缩到 320px（JPEG，质量 70）
class ImageService {
  static const int _maxSide = 1600;
  static const int _thumbSide = 320;

  /// 调用系统相机拍摄一张照片。
  /// 返回 null 表示用户取消或当前平台不支持拍照。
  Future<PickedImage?> capture() async {
    try {
      final xfile =
          await ImagePicker().pickImage(source: ImageSource.camera);
      if (xfile == null) return null;
      return await _process(await xfile.readAsBytes(), xfile.name);
    } catch (_) {
      // 桌面平台一般无相机插件实现
      return null;
    }
  }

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
    final rawDecoded = img.decodeImage(raw);
    if (rawDecoded == null) {
      throw const FormatException('无法解码所选图片');
    }
    // 按 EXIF 方向信息旋转像素，避免丢失方向标记后照片显示歪斜
    final decoded = img.bakeOrientation(rawDecoded);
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
