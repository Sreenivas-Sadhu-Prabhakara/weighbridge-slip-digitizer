import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

/// The two things only the phone can do: take a picture and open the share
/// sheet. Behind one interface so the screens can be tested without them.
abstract class DeviceCapture {
  /// A photo of the paper slip, or null if the clerk cancelled. [camera]
  /// false picks one already on the phone (e.g. sent over chat).
  Future<Uint8List?> pickPhoto({required bool camera});

  /// Hands text and files to the share sheet — a printer app, chat or mail.
  /// The app never sends anything itself.
  Future<void> share({
    required String subject,
    required String text,
    List<String> filePaths = const [],
  });
}

class PlatformDevice implements DeviceCapture {
  final ImagePicker _picker = ImagePicker();

  @override
  Future<Uint8List?> pickPhoto({required bool camera}) async {
    // Scaled down: a slip needs to be legible, not poster-sized.
    final shot = await _picker.pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 80,
    );
    return shot?.readAsBytes();
  }

  @override
  Future<void> share({
    required String subject,
    required String text,
    List<String> filePaths = const [],
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        subject: subject,
        text: text,
        files: filePaths.isEmpty ? null : [for (final p in filePaths) XFile(p)],
      ),
    );
  }
}
