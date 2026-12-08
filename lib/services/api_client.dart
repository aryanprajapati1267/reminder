import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:pretty_dio_logger/pretty_dio_logger.dart';
import 'api_service.dart';

class ApiClient {
  static const String baseUrl =
      'https://script.google.com/macros/s/AKfycbzalNpjBOBpBiCTve99EY7oDF_v_y8Qa0cnddHwfTJqx6vk2MoqIBGy--4d831XUmJHFQ/exec';

  static Dio? _dio;
  static ApiService? _apiService;

  static Dio get dio {
    if (_dio == null) {
      _dio = Dio(
        BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 15),
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      if (!kReleaseMode) {
        _dio!.interceptors.add(
          PrettyDioLogger(
            requestHeader: false,
            requestBody: true,
            responseBody: true,
            responseHeader: false,
            error: true,
            compact: true,
          ),
        );
      }

      _dio!.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            // Google Apps Script requires text/plain body for POST/PUT to properly parse JSON and avoid preflight issues.
            // For GET requests, do NOT set Content-Type as it can cause proxies to wait for a request body and time out.
            if (options.method != 'GET' && options.data != null) {
              options.headers['Content-Type'] = 'text/plain;charset=utf-8';
              if (options.data is! String) {
                options.data = jsonEncode(options.data);
              }
            } else if (options.method == 'GET') {
              options.headers.remove('Content-Type');
            }
            return handler.next(options);
          },
          onResponse: (response, handler) async {
            // Follow Google Apps Script 302/307 redirect to script.googleusercontent.com
            if (response.statusCode == 301 ||
                response.statusCode == 302 ||
                response.statusCode == 303 ||
                response.statusCode == 307 ||
                response.statusCode == 308) {
              final redirectUrl = response.headers.value('location');
              if (redirectUrl != null && redirectUrl.isNotEmpty) {
                try {
                  final redirectDio = Dio(
                    BaseOptions(
                      connectTimeout: const Duration(seconds: 15),
                      receiveTimeout: const Duration(seconds: 15),
                    ),
                  );
                  final redirectedResponse = await redirectDio.get(
                    redirectUrl,
                    options: Options(responseType: ResponseType.plain),
                  );
                  dynamic data = redirectedResponse.data;
                  if (data is String) {
                    final trimmed = data.trim();
                    try {
                      data = jsonDecode(trimmed);
                    } catch (_) {}
                  }
                  response.data = data;
                  response.statusCode = 200;
                  return handler.resolve(response);
                } catch (e) {
                  return handler.next(response);
                }
              }
            }
            if (response.data is String) {
              final trimmed = (response.data as String).trim();
              try {
                response.data = jsonDecode(trimmed);
              } catch (_) {}
            }
            return handler.next(response);
          },
          onError: (error, handler) {
            debugPrint('DEBUG: ApiClient Dio error: ${error.message}');
            return handler.next(error);
          },
        ),
      );
    }
    return _dio!;
  }

  static ApiService get apiService {
    _apiService ??= ApiService(dio, baseUrl: baseUrl);
    return _apiService!;
  }
}
