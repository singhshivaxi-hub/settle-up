import 'package:dio/dio.dart';

/// Normalised API error: `{ error: { code, message, details } }` from the server,
/// or a friendly message for network problems.
class ApiException implements Exception {
  ApiException(this.message, {this.code, this.status});

  final String message;
  final String? code;
  final int? status;

  factory ApiException.from(Object error) {
    if (error is ApiException) return error;
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['error'] is Map) {
        final e = data['error'] as Map;
        return ApiException(
          (e['message'] ?? 'Something went wrong').toString(),
          code: e['code']?.toString(),
          status: error.response?.statusCode,
        );
      }
      switch (error.type) {
        case DioExceptionType.connectionError:
        case DioExceptionType.connectionTimeout:
          return ApiException(
            "Can't reach the server. Is the backend running?",
            code: 'NETWORK',
          );
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.sendTimeout:
          return ApiException('The server took too long to respond', code: 'TIMEOUT');
        default:
          return ApiException(error.message ?? 'Request failed', status: error.response?.statusCode);
      }
    }
    return ApiException(error.toString());
  }

  @override
  String toString() => message;
}
