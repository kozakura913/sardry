// マウスホイールによるカーソル基準の部分ズーム＋ドラッグ移動に対応した映像ビューポート。

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';

/// ズーム倍率の最小値（等倍）。
const double kMinVideoZoom = 1.0;

/// ズーム倍率の最大値。
const double kMaxVideoZoom = 6.0;

/// ホイール 1 ノッチあたりのズーム倍率。
const double kWheelZoomStep = 1.18;

/// 現在の変換行列 [current] に対し、[focalPoint] を不動点として [scaleFactor] 倍に
/// 拡大・縮小した変換行列を返す。
///
/// 倍率は [minScale]〜[maxScale] にクランプし、ビューポート外へ大きくはみ出さないよう
/// 平行移動もクランプする。等倍付近に戻った場合は単位行列を返す。
Matrix4 computeWheelZoomMatrix({
  required Matrix4 current,
  required Offset focalPoint,
  required Size viewportSize,
  required double scaleFactor,
  double minScale = kMinVideoZoom,
  double maxScale = kMaxVideoZoom,
}) {
  if (scaleFactor.isNaN || scaleFactor <= 0) return current.clone();
  final oldScale = current.getMaxScaleOnAxis();
  final safeOldScale = oldScale <= 0 ? minScale : oldScale;
  final newScale = (safeOldScale * scaleFactor).clamp(minScale, maxScale);
  if (newScale <= minScale + 1e-3) {
    return Matrix4.identity();
  }
  final oldTx = current.storage[12];
  final oldTy = current.storage[13];
  final sceneX = (focalPoint.dx - oldTx) / safeOldScale;
  final sceneY = (focalPoint.dy - oldTy) / safeOldScale;
  var tx = focalPoint.dx - sceneX * newScale;
  var ty = focalPoint.dy - sceneY * newScale;

  if (viewportSize.width > 0) {
    final minTx = viewportSize.width * (1.0 - newScale);
    tx = tx.clamp(math.min(minTx, 0.0), 0.0);
  }
  if (viewportSize.height > 0) {
    final minTy = viewportSize.height * (1.0 - newScale);
    ty = ty.clamp(math.min(minTy, 0.0), 0.0);
  }
  return Matrix4.diagonal3Values(newScale, newScale, 1.0)
    ..setTranslationRaw(tx, ty, 0.0);
}

/// マウスホイールでの部分ズーム・拡大中のドラッグ移動・ダブルタップリセットを備えた映像表示枠。
class ZoomableVideoViewport extends StatefulWidget {
  const ZoomableVideoViewport({
    super.key,
    required this.child,
    this.streamKey,
    this.minScale = kMinVideoZoom,
    this.maxScale = kMaxVideoZoom,
    this.onZoomChanged,
    this.onDoubleTap,
    this.borderRadius = MvRadius.brXl,
    this.backgroundColor,
  });

  final Widget child;

  /// 配信が切り替わったときにズームを自動リセットするための識別子。
  final Object? streamKey;
  final double minScale;
  final double maxScale;
  final ValueChanged<double>? onZoomChanged;

  /// 等倍時のダブルタップ。ズーム中はリセットを優先する。
  ///
  /// 未指定なら等倍時のダブルタップでも [ZoomableVideoViewportState.resetZoom]
  /// を呼ぶ。ズーム中はこのコールバックではなく常にリセットが優先される。
  final VoidCallback? onDoubleTap;

  /// 映像表示枠の角丸。フルスクリーンでは [BorderRadius.zero] を渡す。
  final BorderRadius borderRadius;

  /// 映像の背景色。未指定ならテーマの background を使う。
  final Color? backgroundColor;

  @override
  State<ZoomableVideoViewport> createState() => ZoomableVideoViewportState();
}

class ZoomableVideoViewportState extends State<ZoomableVideoViewport> {
  final _controller = TransformationController();
  final _viewportKey = GlobalKey();
  late double _scale = widget.minScale;
  bool _suppressNotify = false;
  Size? _lastViewportSize;

  double get scale => _scale;

  /// 現在の変換行列（テスト検証用）。
  Matrix4 get matrix => _controller.value;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onMatrixChanged);
  }

  @override
  void didUpdateWidget(covariant ZoomableVideoViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.streamKey != widget.streamKey) {
      // build/update フェーズ中に親の setState を呼ばないよう同期リセットのみ行う。
      _suppressNotify = true;
      _controller.value = Matrix4.identity();
      _scale = widget.minScale;
      _suppressNotify = false;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onMatrixChanged);
    _controller.dispose();
    super.dispose();
  }

  /// 現在の倍率が等倍より大きいか（丸め誤差を除く）。
  bool get _isZoomed => _scale > widget.minScale + 0.01;

  void _onMatrixChanged() {
    if (_suppressNotify) return;
    final next = _controller.value.getMaxScaleOnAxis();
    final atMin = next <= widget.minScale + 1e-3;
    final normalized = atMin ? widget.minScale : next;
    final wasZoomed = _isZoomed;
    final isZoomed = normalized > widget.minScale + 0.01;
    if ((normalized - _scale).abs() > 0.01 ||
        wasZoomed != isZoomed ||
        (atMin && _scale != widget.minScale)) {
      setState(() => _scale = normalized);
      widget.onZoomChanged?.call(normalized);
    }
  }

  void resetZoom() {
    if (_controller.value.isIdentity()) {
      if (_scale != widget.minScale) {
        setState(() => _scale = widget.minScale);
        widget.onZoomChanged?.call(widget.minScale);
      }
      return;
    }
    // _controller.value の更新で _onMatrixChanged() が同期発火し、1 回だけ通知される。
    _controller.value = Matrix4.identity();
  }

  void _handlePointerSignal(PointerSignalEvent event, Size viewportSize) {
    if (event is! PointerScrollEvent) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;
    // InteractiveViewer の内側に配置しているため、PointerSignalResolver を先に獲得して
    // 独自のカーソル基準ズーム（computeWheelZoomMatrix）を適用する。
    GestureBinding.instance.pointerSignalResolver.register(event, (e) {
      if (!mounted) return;
      final scroll = e as PointerScrollEvent;
      final box = _viewportKey.currentContext?.findRenderObject() as RenderBox?;
      final focal = box != null
          ? box.globalToLocal(scroll.position)
          : scroll.localPosition;
      final steps = (scroll.scrollDelta.dy.abs() / 100.0).clamp(0.25, 3.0);
      final factor = scroll.scrollDelta.dy < 0
          ? math.pow(kWheelZoomStep, steps).toDouble()
          : math.pow(1.0 / kWheelZoomStep, steps).toDouble();
      _controller.value = computeWheelZoomMatrix(
        current: _controller.value,
        focalPoint: focal,
        viewportSize: viewportSize,
        scaleFactor: factor,
        minScale: widget.minScale,
        maxScale: widget.maxScale,
      );
    });
  }

  void _reclampOnResize(Size newSize) {
    final prev = _lastViewportSize;
    _lastViewportSize = newSize;
    if (prev == null || prev == newSize) return;
    if (_scale <= widget.minScale + 1e-3) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = _controller.value;
      if (current.getMaxScaleOnAxis() <= widget.minScale + 1e-3) return;
      _controller.value = computeWheelZoomMatrix(
        current: current,
        focalPoint: Offset(newSize.width / 2, newSize.height / 2),
        viewportSize: newSize,
        scaleFactor: 1.0,
        minScale: widget.minScale,
        maxScale: widget.maxScale,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        _reclampOnResize(size);
        return GestureDetector(
          key: _viewportKey,
          onDoubleTap: _isZoomed ? resetZoom : widget.onDoubleTap ?? resetZoom,
          child: ClipRRect(
            borderRadius: widget.borderRadius,
            child: ColoredBox(
              color: widget.backgroundColor ?? colors.background,
              child: InteractiveViewer(
                transformationController: _controller,
                minScale: widget.minScale,
                maxScale: widget.maxScale,
                panEnabled: _scale > widget.minScale + 0.01,
                // ホイールズームの二重適用を防ぐため InteractiveViewer 側のスケール処理は無効化し、
                // 内側の Listener(onPointerSignal) + computeWheelZoomMatrix に一本化する。
                scaleEnabled: false,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerSignal: (e) => _handlePointerSignal(e, size),
                  child: SizedBox.expand(child: widget.child),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
