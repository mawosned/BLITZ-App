import 'dart:typed_data';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';

/// On iOS, saveFile silently writes inside the app sandbox. A user cannot
/// reliably retrieve those files from TestFlight. Use the system document
/// picker instead, allowing a visible destination in the Files app.
class FileExportDelivery {
  FileExportDelivery._();

  static bool get usesPicker =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Returns false only when the user cancels the system picker.
  static Future<bool> save({
    required String name,
    required Uint8List bytes,
    required String extension,
    required MimeType mimeType,
  }) async {
    if (usesPicker) {
      final result = await FileSaver.instance.saveAs(
        name: name,
        bytes: bytes,
        fileExtension: extension,
        mimeType: mimeType,
      );
      return result != null;
    }
    await FileSaver.instance.saveFile(
      name: name,
      bytes: bytes,
      fileExtension: extension,
      mimeType: mimeType,
    );
    return true;
  }
}
