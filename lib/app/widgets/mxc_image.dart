// mxc:// の画像を表示する（認証付きメディア MSC3916 に対応）。

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../core/client_manager.dart';
import '../../core/image_disk_cache.dart';

const _maxThumbCacheEntries = 500;
final _thumbCache = <String, Future<Uri>>{};
final _inFlightEvictions = <Object, Future<void>>{};

/// サムネイル URI キャッシュをクリアする（ログアウト時やテスト用）。
void clearMxcThumbCache() {
  _thumbCache.clear();
  _inFlightEvictions.clear();
}

String _thumbCacheKey(
  Client client,
  Uri mxc,
  int size,
  ThumbnailMethod method,
  bool animated,
) =>
    '${client.homeserver ?? ''}|$mxc@$size#${method.name}'
    '${animated ? '|animated' : ''}';

Future<Uri> _thumbnailUri(
  Client client,
  Uri mxc,
  int size, {
  ThumbnailMethod method = ThumbnailMethod.crop,
  bool animated = false,
  Future<Uri> Function(Client, Uri, int)? resolver,
}) {
  final key = _thumbCacheKey(client, mxc, size, method, animated);
  final existing = _thumbCache[key];
  if (existing != null) return existing;

  late final Future<Uri> wrapped;
  final raw = resolver != null
      ? resolver(client, mxc, size)
      : mxc.getThumbnailUri(
          client,
          width: size,
          height: size,
          method: method,
          animated: animated,
        );
  wrapped = raw.then(
    (uri) {
      if (uri.toString().isEmpty && identical(_thumbCache[key], wrapped)) {
        _thumbCache.remove(key);
      }
      return uri;
    },
    onError: (Object error, StackTrace stackTrace) {
      if (identical(_thumbCache[key], wrapped)) {
        _thumbCache.remove(key);
      }
      Error.throwWithStackTrace(error, stackTrace);
    },
  );

  _thumbCache[key] = wrapped;
  while (_thumbCache.length > _maxThumbCacheEntries) {
    _thumbCache.remove(_thumbCache.keys.first);
  }
  return wrapped;
}

Future<void> _dedupedEvict({
  required String url,
  required String? cacheKey,
  required BaseCacheManager? cacheManager,
  required Future<void> Function(String url, {String? cacheKey}) evict,
}) {
  // 同じ cacheKey でもマネージャが違えば別の eviction として扱う。
  final k = (cacheManager, cacheKey ?? url);
  final inFlight = _inFlightEvictions[k];
  if (inFlight != null) return inFlight;
  final future = evict(url, cacheKey: cacheKey)
      .timeout(const Duration(seconds: 2))
      .whenComplete(() {
        _inFlightEvictions.remove(k);
      });
  _inFlightEvictions[k] = future;
  return future;
}

typedef MxcImageBuilder = Widget Function(
  BuildContext context,
  String imageUrl,
  String cacheKey,
  Map<String, String> headers,
  Widget fallback,
  VoidCallback onError,
);

class MxcImage extends ConsumerStatefulWidget {
  const MxcImage({
    super.key,
    required this.uri,
    required this.size,
    this.fit = BoxFit.cover,
    this.thumbnailMethod = ThumbnailMethod.crop,
    this.animated = false,
    this.cacheManager,
    this.placeholder,
    @visibleForTesting this.resolveUri,
    @visibleForTesting this.retryDelay,
    @visibleForTesting this.imageBuilder,
    @visibleForTesting this.evictCache,
  });

  final Uri uri;

  /// 取得するサムネイルの一辺（論理ピクセル）。
  final double size;
  final BoxFit fit;

  /// サムネイルの縮小方法。カスタム絵文字は [ThumbnailMethod.scale] を使う。
  final ThumbnailMethod thumbnailMethod;

  /// true ならアニメーションを維持するサムネイルを要求する（MSC2705）。
  final bool animated;

  /// 画像のディスクキャッシュに使うマネージャ。未指定なら
  /// [ImageDiskCache.instance] の専用キャッシュを使う。
  final BaseCacheManager? cacheManager;

  final Widget? placeholder;
  final Future<Uri> Function(Client, Uri, int)? resolveUri;
  final Duration Function(int attempt)? retryDelay;
  final MxcImageBuilder? imageBuilder;
  final Future<void> Function(String url, {String? cacheKey})? evictCache;

  static const maxRetries = 3;

  static Duration defaultRetryDelay(int attempt) => switch (attempt) {
    0 => const Duration(seconds: 2),
    1 => const Duration(seconds: 6),
    _ => const Duration(seconds: 18),
  };

  @override
  ConsumerState<MxcImage> createState() => _MxcImageState();
}

class _MxcImageState extends ConsumerState<MxcImage> {
  int _attempt = 0;
  int _reloadNonce = 0;
  Timer? _retryTimer;
  bool _hasClientIdentity = false;
  String? _lastToken;
  Uri? _lastHomeserver;
  String? _scheduledFor;
  Future<Uri>? _uriFuture;
  String? _uriFutureKey;

  @override
  void didUpdateWidget(covariant MxcImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uri != widget.uri ||
        oldWidget.size != widget.size ||
        oldWidget.thumbnailMethod != widget.thumbnailMethod ||
        oldWidget.animated != widget.animated ||
        oldWidget.cacheManager != widget.cacheManager) {
      _resetRetry(bumpNonce: true);
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  void _resetRetry({required bool bumpNonce}) {
    _retryTimer?.cancel();
    _retryTimer = null;
    _attempt = 0;
    _scheduledFor = null;
    _uriFuture = null;
    _uriFutureKey = null;
    if (bumpNonce) _reloadNonce++;
  }

  void _scheduleRetry({
    required String errorKey,
    String? evictUrl,
    String? evictCacheKey,
  }) {
    if (!mounted || _attempt >= MxcImage.maxRetries) return;
    if (_scheduledFor == errorKey) return;
    _scheduledFor = errorKey;
    final delay = (widget.retryDelay ?? MxcImage.defaultRetryDelay)(_attempt);
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () async {
      if (evictUrl != null && evictUrl.isNotEmpty) {
        try {
          final overrideEvict = widget.evictCache;
          final BaseCacheManager? cacheManager;
          final Future<void> Function(String url, {String? cacheKey}) evict;
          if (overrideEvict != null) {
            cacheManager = widget.cacheManager;
            evict = overrideEvict;
          } else {
            final effective =
                widget.cacheManager ?? ImageDiskCache.instance.manager;
            cacheManager = effective;
            evict = (String url, {String? cacheKey}) async {
              await CachedNetworkImage.evictFromCache(
                url,
                cacheKey: cacheKey,
                cacheManager: effective,
              );
            };
          }
          await _dedupedEvict(
            url: evictUrl,
            cacheKey: evictCacheKey,
            cacheManager: cacheManager,
            evict: evict,
          );
        } on Object {
          // キャッシュ削除に失敗しても再試行自体は続行する。
        }
      }
      if (!mounted) return;
      setState(() {
        _attempt++;
        _reloadNonce++;
        _scheduledFor = null;
        _uriFuture = null;
        _uriFutureKey = null;
      });
    });
  }

  Future<Uri> _ensureUriFuture(Client client, int px, String requestKey) {
    if (_uriFuture != null && _uriFutureKey == requestKey) {
      return _uriFuture!;
    }
    _uriFutureKey = requestKey;
    return _uriFuture = _thumbnailUri(
      client,
      widget.uri,
      px,
      method: widget.thumbnailMethod,
      animated: widget.animated,
      resolver: widget.resolveUri,
    );
  }

  @override
  Widget build(BuildContext context) {
    final client = ref.watch(clientProvider);
    final token = client.accessToken;
    final homeserver = client.homeserver;
    if (_hasClientIdentity &&
        (_lastToken != token || _lastHomeserver != homeserver)) {
      // アクセストークンやホームサーバー更新時は即座に再試行する。
      _resetRetry(bumpNonce: true);
    }
    _hasClientIdentity = true;
    _lastToken = token;
    _lastHomeserver = homeserver;

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final px = (widget.size * dpr).round().clamp(32, 800);
    final fallback = widget.placeholder ?? const SizedBox.shrink();
    final cacheKey =
        '${widget.uri}@$px#${widget.thumbnailMethod.name}'
        '${widget.animated ? '-animated' : ''}';
    final futureKey = '${homeserver ?? ''}|$cacheKey#$_reloadNonce';

    return FutureBuilder<Uri>(
      key: ValueKey(futureKey),
      future: _ensureUriFuture(client, px, futureKey),
      builder: (context, snap) {
        // URI やサイズ切替直後の waiting 中に前 Future の snap.data が残ると、
        // 古い HTTP URL が新しい cacheKey でキャッシュ汚染されるため待機中は fallback を返す。
        if (snap.connectionState != ConnectionState.done) {
          return fallback;
        }
        if (snap.hasError) {
          _scheduleRetry(errorKey: 'uri:$cacheKey#$_reloadNonce');
          return fallback;
        }
        final httpUri = snap.data;
        if (httpUri == null || httpUri.toString().isEmpty) {
          _scheduleRetry(errorKey: 'empty:$cacheKey#$_reloadNonce');
          return fallback;
        }
        final url = httpUri.toString();
        final headers = <String, String>{
          if (token != null) 'authorization': 'Bearer $token',
        };
        void onImageError() {
          _scheduleRetry(
            errorKey: 'img:$cacheKey#$_reloadNonce',
            evictUrl: url,
            evictCacheKey: cacheKey,
          );
        }

        final builder = widget.imageBuilder;
        if (builder != null) {
          return KeyedSubtree(
            key: ValueKey('$cacheKey#$_reloadNonce'),
            child: builder(
              context,
              url,
              cacheKey,
              headers,
              fallback,
              onImageError,
            ),
          );
        }

        return CachedNetworkImage(
          key: ValueKey('$cacheKey#$_reloadNonce'),
          imageUrl: url,
          cacheKey: cacheKey,
          cacheManager: widget.cacheManager ?? ImageDiskCache.instance.manager,
          httpHeaders: headers,
          fit: widget.fit,
          fadeInDuration: const Duration(milliseconds: 120),
          placeholder: (_, _) => fallback,
          errorWidget: (_, _, _) {
            onImageError();
            return fallback;
          },
        );
      },
    );
  }
}
