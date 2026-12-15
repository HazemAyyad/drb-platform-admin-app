import 'dart:typed_data';
import 'package:dio/dio.dart';

/// Each Dio keeps its own headers, interceptors, cancellation and lease.
/// Only the owning identity client can close the underlying connection pool.
class PlatformTransport implements HttpClientAdapter {
  PlatformTransport(this.owner);
  final HttpClientAdapter owner;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) =>
      owner.fetch(options, requestStream, cancelFuture);

  @override
  void close({bool force = false}) {}
}
