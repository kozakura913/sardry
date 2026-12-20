// タイムラインのイベントを ID で引いて表示するウィジェット。

import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../core/logging.dart';

/// タイムラインのイベントを ID で引いて表示する。
///
/// 読み込み済みのイベントは [Timeline.events] から同期的に引く（復号・更新後の最新版になる）。
/// 見つからないときだけ [Timeline.getEventById] で取得し、その Future は
/// [timeline] か [eventId] が変わるまで使い回す（再描画のたびに DB やサーバーへ問い合わせない）。
class TimelineEventBuilder extends StatefulWidget {
  const TimelineEventBuilder({
    super.key,
    required this.timeline,
    required this.eventId,
    required this.builder,
  });
  final Timeline timeline;
  final EventId eventId;

  /// イベントが見つからない（取得中・取得失敗）ときは null で呼ばれる。
  final Widget Function(BuildContext context, Event? event) builder;

  @override
  State<TimelineEventBuilder> createState() => _TimelineEventBuilderState();
}

class _TimelineEventBuilderState extends State<TimelineEventBuilder> {
  Future<Event?>? _future;

  /// 取得に失敗したら Future を捨て、次の再描画（タイムライン更新など）で取り直す。
  /// 見つからなかった（null）ときは取り直さない。
  Future<Event?> _load() {
    late final Future<Event?> future;
    future = widget.timeline.getEventById(widget.eventId).catchError((
      Object e,
      StackTrace s,
    ) {
      log('chat').fine('イベントを取得できません: ${widget.eventId}', e, s);
      if (identical(_future, future)) _future = null;
      return null;
    });
    return future;
  }

  @override
  void didUpdateWidget(TimelineEventBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.timeline, widget.timeline) ||
        oldWidget.eventId != widget.eventId) {
      _future = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    for (final e in widget.timeline.events) {
      if (e.eventId == widget.eventId) return widget.builder(context, e);
    }
    final future = _future ??= _load();
    return FutureBuilder<Event?>(
      // Future が変わったら前のイベントを引き継がない。
      key: ObjectKey(future),
      future: future,
      builder: (context, snap) => widget.builder(context, snap.data),
    );
  }
}
