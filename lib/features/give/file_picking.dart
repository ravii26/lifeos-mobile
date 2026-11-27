import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// A chosen file: where it is and what it is.
typedef PickedFile = ({String path, String name, String mimeType});

/// Choosing a photo or a PDF. An interface so the screen can be tested.
class FilePicking {
  const FilePicking();

  static const _channel = MethodChannel('ally/files');

  Future<PickedFile?> photo({required bool camera}) async {
    final image = await ImagePicker().pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, imageQuality: 85, maxWidth: 2400);
    if (image == null) return null;
    final name = image.name.toLowerCase();
    final mime = image.mimeType ?? (name.endsWith('.png') ? 'image/png' : name.endsWith('.webp') ? 'image/webp' : name.endsWith('.heic') ? 'image/heic' : 'image/jpeg');
    return (path: image.path, name: image.name, mimeType: mime);
  }

  /// Android's own file chooser (MainActivity).
  Future<PickedFile?> pdf() async {
    final r = await _channel.invokeMapMethod<String, String>('pickPdf');
    return r == null ? null : (path: r['path']!, name: r['name'] ?? 'document.pdf', mimeType: 'application/pdf');
  }
}
