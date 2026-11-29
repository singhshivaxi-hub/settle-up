import 'package:dio/dio.dart';

import '../config/env.dart';
import '../storage/token_storage.dart';
import 'api_exception.dart';

/// Thin wrapper over Dio: attaches the bearer token, refreshes it once on 401,
/// and converts every failure into an [ApiException].
class ApiClient {
  ApiClient(this._tokens, {required this.onSessionExpired}) {
    _dio = Dio(BaseOptions(
      baseUrl: Env.apiUrl,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 20),
      contentType: Headers.jsonContentType,
    ));
    _dio.interceptors.add(QueuedInterceptorsWrapper(
      onRequest: (options, handler) {
        final token = _tokens.accessToken;
        if (token != null && options.extra['noAuth'] != true) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (err, handler) async {
        final isAuthCall = err.requestOptions.path.startsWith('/auth/');
        final alreadyRetried = err.requestOptions.extra['retried'] == true;
        if (err.response?.statusCode == 401 && !isAuthCall && !alreadyRetried && _tokens.refreshToken != null) {
          if (await _refresh()) {
            final opts = err.requestOptions
              ..extra['retried'] = true
              ..headers['Authorization'] = 'Bearer ${_tokens.accessToken}';
            try {
              handler.resolve(await _dio.fetch(opts));
            } on DioException catch (e) {
              handler.next(e);
            }
            return;
          }
          await _tokens.clear();
          onSessionExpired();
        }
        handler.next(err);
      },
    ));
  }

  final TokenStorage _tokens;
  final void Function() onSessionExpired;
  late final Dio _dio;

  Future<bool> _refresh() async {
    try {
      final plain = Dio(BaseOptions(baseUrl: Env.apiUrl, contentType: Headers.jsonContentType));
      final res = await plain.post('/auth/refresh', data: {'refreshToken': _tokens.refreshToken});
      await _tokens.save(
        accessToken: res.data['accessToken'] as String,
        refreshToken: res.data['refreshToken'] as String,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<T> _wrap<T>(Future<Response<dynamic>> Function() call) async {
    try {
      final res = await call();
      return res.data as T;
    } catch (e) {
      throw ApiException.from(e);
    }
  }

  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query}) =>
      _wrap<dynamic>(() => _dio.get(path, queryParameters: _clean(query))).then(_asMap);

  Future<Map<String, dynamic>> post(String path, {Object? data, bool auth = true}) =>
      _wrap<dynamic>(() => _dio.post(path, data: data, options: Options(extra: {'noAuth': !auth}))).then(_asMap);

  Future<Map<String, dynamic>> put(String path, {Object? data}) => _wrap<dynamic>(() => _dio.put(path, data: data)).then(_asMap);

  Future<Map<String, dynamic>> patch(String path, {Object? data}) => _wrap<dynamic>(() => _dio.patch(path, data: data)).then(_asMap);

  Future<void> delete(String path) => _wrap<dynamic>(() => _dio.delete(path));

  /// Raw text response (e.g. CSV export).
  Future<String> getText(String path) =>
      _wrap<dynamic>(() => _dio.get(path, options: Options(responseType: ResponseType.plain))).then((v) => v.toString());

  Future<Map<String, dynamic>> upload(String path, {required List<int> bytes, required String filename}) {
    final form = FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: filename)});
    return _wrap<dynamic>(() => _dio.post(path, data: form, options: Options(contentType: 'multipart/form-data'))).then(_asMap);
  }

  static Map<String, dynamic> _asMap(dynamic v) => v is Map<String, dynamic> ? v : <String, dynamic>{};

  static Map<String, dynamic>? _clean(Map<String, dynamic>? q) {
    if (q == null) return null;
    return Map.fromEntries(q.entries.where((e) => e.value != null));
  }
}
