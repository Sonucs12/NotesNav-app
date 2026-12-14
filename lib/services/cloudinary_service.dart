import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Direct unsigned Cloudinary uploader matching NotesNav Web's
/// `CloudinaryStorageService` (`NEXT_PUBLIC_CLOUDINARY_CLOUD_NAME` / `UPLOAD_PRESET`).
class CloudinaryService {
  CloudinaryService._();
  static final CloudinaryService instance = CloudinaryService._();

  static const cloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
    defaultValue: 'dyyagvui1',
  );
  static const uploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
    defaultValue: 'notes_preset',
  );

  /// Uploads a user's UPI QR image to Cloudinary under `users/` and returns `secure_url`.
  Future<String> uploadSupportQr(File file, {String? userId}) async {
    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
    );
    final ts = DateTime.now().millisecondsSinceEpoch;
    final safeUid = (userId ?? 'anon').replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final publicId = 'users/support-qr-$safeUid-$ts';

    final request = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = uploadPreset
      ..fields['public_id'] = publicId
      ..files.add(await http.MultipartFile.fromPath('file', file.path));

    final streamed = await request.send().timeout(const Duration(seconds: 30));
    final body = await streamed.stream.bytesToString();
    final json = jsonDecode(body) as Map<String, dynamic>;

    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      final err = (json['error'] as Map?)?['message'] as String?;
      throw HttpException(err ?? 'Cloudinary upload failed (${streamed.statusCode}).');
    }

    final secureUrl = (json['secure_url'] as String?)?.trim();
    if (secureUrl == null || secureUrl.isEmpty) {
      throw const FormatException('Cloudinary did not return secure_url.');
    }
    return secureUrl;
  }
}
