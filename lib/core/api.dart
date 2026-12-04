import 'dart:convert';
import 'package:dio/dio.dart';

/// Public address used only to find a school from its code.
const String kGlobalBase = 'https://recordly.ng/api/v1/';

class ApiException implements Exception {
  final int status;
  final String code;
  final String message;
  final Map<String, dynamic> extra;
  ApiException(this.status, this.code, this.message, [this.extra = const {}]);

  bool get isUnauthenticated => status == 401 && code == 'unauthenticated';
  bool get isNetwork => code == 'network';

  @override
  String toString() => message;
}

class ApiClient {
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(seconds: 25),
    sendTimeout: const Duration(seconds: 25),
    validateStatus: (_) => true,
  ));

  /// Sends a request and returns the `data` part of `{ok:true,data}`.
  /// Throws [ApiException] for `{ok:false,error}`, bad replies and no connection.
  Future<dynamic> request(
    String method,
    String base,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
    String? token,
  }) async {
    try {
      final res = await _dio.request<String>(
        base + path,
        queryParameters: query,
        data: body == null ? null : jsonEncode(body),
        options: Options(
          method: method,
          responseType: ResponseType.plain,
          headers: {
            'Accept': 'application/json',
            if (body != null) 'Content-Type': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      final status = res.statusCode ?? 0;
      Map<String, dynamic>? json;
      try {
        final d = jsonDecode(res.data ?? '');
        if (d is Map<String, dynamic>) json = d;
      } catch (_) {}
      if (json == null) {
        throw ApiException(status, 'bad_response',
            'The server sent an unexpected reply. Please try again.');
      }
      if (json['ok'] == true) return json['data'];
      final err = (json['error'] is Map) ? json['error'] as Map : const {};
      throw ApiException(
        status,
        (err['code'] ?? 'error').toString(),
        (err['message'] ?? 'Something went wrong. Please try again.').toString(),
        {for (final e in err.entries) e.key.toString(): e.value},
      );
    } on DioException {
      throw ApiException(0, 'network',
          'Could not reach the server. Check your internet connection and try again.');
    }
  }

  /// Sends a picture or file as multipart form data. Same reply handling as [request].
  Future<dynamic> upload(
    String base,
    String path, {
    required String fileField,
    required List<int> bytes,
    required String filename,
    Map<String, String> fields = const {},
    String? token,
  }) async {
    try {
      final form = FormData.fromMap({
        ...fields,
        fileField: MultipartFile.fromBytes(bytes, filename: filename),
      });
      final res = await _dio.post<String>(
        base + path,
        data: form,
        options: Options(
          responseType: ResponseType.plain,
          sendTimeout: const Duration(seconds: 90),
          receiveTimeout: const Duration(seconds: 60),
          headers: {
            'Accept': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      final status = res.statusCode ?? 0;
      Map<String, dynamic>? json;
      try {
        final d = jsonDecode(res.data ?? '');
        if (d is Map<String, dynamic>) json = d;
      } catch (_) {}
      if (json == null) {
        throw ApiException(status, 'bad_response',
            'The server sent an unexpected reply. Please try again.');
      }
      if (json['ok'] == true) return json['data'];
      final err = (json['error'] is Map) ? json['error'] as Map : const {};
      throw ApiException(
        status,
        (err['code'] ?? 'error').toString(),
        (err['message'] ?? 'Something went wrong. Please try again.').toString(),
      );
    } on DioException {
      throw ApiException(0, 'network',
          'Could not reach the server. Check your internet connection and try again.');
    }
  }
}
