import 'package:flutter/foundation.dart';

/// Runtime configuration.
///
/// Override the API host with:
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.20:4747
class Env {
  Env._();

  static const _override = String.fromEnvironment('API_BASE_URL');

  /// Server root (no trailing slash), e.g. http://localhost:4747
  static String get serverUrl {
    if (_override.isNotEmpty) return _override.replaceAll(RegExp(r'/$'), '');
    if (kIsWeb) return 'http://localhost:4747';
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Android emulator reaches the host machine through 10.0.2.2
      return 'http://10.0.2.2:4747';
    }
    return 'http://localhost:4747'; // iOS simulator / desktop
  }

  static String get apiUrl => '$serverUrl/api/v1';

  /// Turns a server-relative path such as /uploads/receipts/x.jpg into a full URL.
  static String resolve(String path) => path.startsWith('http') ? path : '$serverUrl$path';
}
