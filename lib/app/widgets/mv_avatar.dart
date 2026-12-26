// アバター（画像がなければ頭文字）。発話中リング・ステータスドット付き。

import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../core/client_manager.dart';
import '../theme.dart';
import 'mxc_image.dart';

const _maxConcurrentProfileFetches = 4;
const _nullAvatarCacheTtl = Duration(minutes: 5);
int _activeProfileFetches = 0;
final _profileFetchQueue = Queue<Completer<void>>();

Future<T> _withProfileFetchSlot<T>(Future<T> Function() action) async {
  while (_activeProfileFetches >= _maxConcurrentProfileFetches) {
    final waiter = Completer<void>();
    _profileFetchQueue.add(waiter);
    await waiter.future;
  }
  _activeProfileFetches++;
  try {
    return await action();
  } finally {
    _activeProfileFetches--;
    if (_profileFetchQueue.isNotEmpty) {
      _profileFetchQueue.removeFirst().complete();
    }
  }
}

/// ルームのメンバーイベントに `avatar_url` が無い場合、プロフィール API からフォールバック取得する。
///
/// - 同時実行数を制限し、大人数ルームでのレート制限（429）を防ぐ。
/// - 取得成功時のみキャッシュを保持し、未設定（null）の場合は 5 分で TTL 失効させる。
/// - 失敗時は保持せず次回再表示で再試行できるようにする。
final userAvatarFallbackProvider = FutureProvider.autoDispose
    .family<Uri?, String>((ref, userId) async {
      final client = ref.watch(clientProvider);
      final profile = await _withProfileFetchSlot(
        () => client.getProfileFromUserId(UserId(userId)),
      );
      final link = ref.keepAlive();
      if (profile.avatarUrl == null) {
        final timer = Timer(_nullAvatarCacheTtl, link.close);
        ref.onDispose(timer.cancel);
      }
      return profile.avatarUrl;
    });

bool _isMatrixUserId(String value) =>
    value.startsWith('@') && value.contains(':');

enum PresenceDot { none, online, idle, offline }

class MvAvatar extends StatelessWidget {
  const MvAvatar({
    super.key,
    required this.name,
    required this.seed,
    this.mxc,
    this.size = 32,
    this.speaking = false,
    this.presence = PresenceDot.none,
    this.dim = false,
    this.square = false,
  });

  final String name;

  /// 色を決める種（ユーザー ID やルーム ID）。
  final String seed;
  final Uri? mxc;
  final double size;

  /// 発話中を示すライムグリーンのリング。
  final bool speaking;
  final PresenceDot presence;

  /// オフラインなどで薄く表示する。
  final bool dim;

  /// スペースアイコン用の角丸四角。
  final bool square;

  static String initialsOf(String name) {
    final s = name.trim().replaceFirst(RegExp(r'^[@#!+]'), '');
    if (s.isEmpty) return '?';
    final first = String.fromCharCodes(s.runes.take(1));
    // ASCII の単語なら 1 文字、それ以外（日本語など）も 1 文字。
    return first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final color = AppPalette.avatarColorFor(seed);
    final foreground = readableForegroundOn(color);
    final shape = square
        ? RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(size * 0.3),
          )
        : const CircleBorder();
    final fallback = Container(
      color: color,
      alignment: Alignment.center,
      child: Text(
        initialsOf(name),
        style: TextStyle(
          color: foreground,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.42,
        ),
      ),
    );
    Widget avatar = SizedBox.square(
      dimension: size,
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: shape),
        child: mxc != null
            ? MxcImage(uri: mxc!, size: size, placeholder: fallback)
            : _isMatrixUserId(seed)
            ? _ProfileAvatarFallback(
                userId: seed,
                size: size,
                fallback: fallback,
              )
            : fallback,
      ),
    );
    if (dim) avatar = Opacity(opacity: 0.45, child: avatar);

    // リングはレイアウトサイズを変えずに外側へ重ねて描く。
    // アバターとの間に 2px の隙間を空けるため、外周は 4px 外側に取る。
    const ringOutset = 4.0;
    if (speaking) {
      avatar = Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(
            left: -ringOutset,
            top: -ringOutset,
            right: -ringOutset,
            bottom: -ringOutset,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: square
                      ? RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(size * 0.34),
                          side: BorderSide(
                            color: colors.accentBright,
                            width: 2,
                          ),
                        )
                      : CircleBorder(
                          side: BorderSide(
                            color: colors.accentBright,
                            width: 2,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (presence == PresenceDot.none) return avatar;
    final dotColor = switch (presence) {
      PresenceDot.online => colors.online,
      PresenceDot.idle => colors.idle,
      _ => colors.textDim,
    };
    final dot = size * 0.32;
    // 発話中リングがあるときは、その外周に合わせてドットの位置を保つ。
    final dotOutset = speaking ? ringOutset + 1 : 1.0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: -dotOutset,
          bottom: -dotOutset,
          child: Container(
            width: dot,
            height: dot,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              border: Border.all(color: colors.card, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileAvatarFallback extends ConsumerWidget {
  const _ProfileAvatarFallback({
    required this.userId,
    required this.size,
    required this.fallback,
  });

  final String userId;
  final double size;
  final Widget fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avatarUrl = ref.watch(userAvatarFallbackProvider(userId)).value;
    if (avatarUrl == null) return fallback;
    return MxcImage(uri: avatarUrl, size: size, placeholder: fallback);
  }
}
