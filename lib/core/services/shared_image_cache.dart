import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Share in-flight downloads and cap concurrent reads across image grids.
/// The full signed URL remains the key, including shop, grant and expiry.
final sharedImageCache = CacheManager(Config(
  'imagesCache',
  stalePeriod: const Duration(days: 7),
  maxNrOfCacheObjects: 100,
  fileService: HttpFileService()..concurrentFetches = 2,
));
