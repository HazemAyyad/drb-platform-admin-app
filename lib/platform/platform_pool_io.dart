import 'dart:io';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';

void configurePool(Dio identity) {
  identity.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () => HttpClient()
        ..idleTimeout = const Duration(seconds: 45)
        ..maxConnectionsPerHost = 4);
}
