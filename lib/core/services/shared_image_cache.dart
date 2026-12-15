import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Space private requests even when the previous response is very fast.
/// Each private image needs both a platform and a shop connection.
class ScopedImageService extends HttpFileService {
  final _clock = Stopwatch()..start();
  int _nextStart = 0;

  @override
  Future<FileServiceResponse> get(String url,
      {Map<String, String>? headers}) async {
    if (Uri.tryParse(url)?.path.contains('/api/platform-media/') == true) {
      final now = _clock.elapsedMilliseconds;
      final wait = _nextStart > now ? _nextStart - now : 0;
      _nextStart = now + wait + 180;
      if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait));
    }
    return super.get(url, headers: headers);
  }
}

/// Share in-flight downloads and cap concurrent reads across image grids.
/// The full signed URL remains the key, including shop, grant and expiry.
final sharedImageCache = CacheManager(Config(
  'imagesCache',
  stalePeriod: const Duration(days: 7),
  maxNrOfCacheObjects: 100,
  fileService: ScopedImageService()..concurrentFetches = 2,
));
