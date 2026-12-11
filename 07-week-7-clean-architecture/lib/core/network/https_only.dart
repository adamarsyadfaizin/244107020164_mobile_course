import 'package:dio/dio.dart';

/// Ditolak sebelum koneksi dibuat: request ke URL yang bukan `https`.
class InsecureSchemeException implements Exception {
  const InsecureSchemeException(this.scheme);
  final String scheme;

  @override
  String toString() =>
      'InsecureSchemeException: skema "$scheme" ditolak, hanya https.';
}

/// Week 15 (OWASP M5): semua Dio di aplikasi hanya boleh memakai HTTPS.
///
/// Larangan cleartext Android (targetSdk ≥ 28 dan network security config)
/// diterapkan oleh stack HTTP platform. Dio memakai `dart:io HttpClient`
/// yang tidak membaca kebijakan itu (dibuktikan di perangkat oleh
/// `integration_test/network_policy_test.dart`). Karena itu aturannya
/// ditegakkan di sini, di satu tempat untuk semua client.
///
/// Pesan error sengaja tidak memuat URL lengkap, supaya query atau path
/// tidak ikut tercatat di log/laporan crash.
class HttpsOnlyInterceptor extends Interceptor {
  const HttpsOnlyInterceptor();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final scheme = options.uri.scheme;
    if (scheme != 'https') {
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
          error: InsecureSchemeException(scheme),
          message: 'Koneksi tidak aman ditolak.',
        ),
      );
      return;
    }
    handler.next(options);
  }
}

/// Memasang [HttpsOnlyInterceptor] pada [dio] (sekali saja) lalu
/// mengembalikannya. Dipakai untuk Dio bawaan maupun Dio yang disuntikkan,
/// sehingga tidak ada jalur request yang lolos tanpa pemeriksaan skema.
Dio withHttpsOnly(Dio dio) {
  if (!dio.interceptors.any((i) => i is HttpsOnlyInterceptor)) {
    dio.interceptors.insert(0, const HttpsOnlyInterceptor());
  }
  return dio;
}
