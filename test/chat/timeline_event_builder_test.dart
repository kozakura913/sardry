// TimelineEventBuilder（返信プレビュー・スレッドの親メッセージ）の Widget テスト。
// Issue #34: 再描画のたびに getEventById を呼ばない。

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/chat/message_tile.dart';

class _MockTimeline extends Mock implements Timeline {}

class _MockEvent extends Mock implements Event {}

_MockEvent _event(String id, String body) {
  final e = _MockEvent();
  when(() => e.eventId).thenReturn(EventId(id));
  when(() => e.body).thenReturn(body);
  return e;
}

void main() {
  late _MockTimeline timeline;
  late List<Event> loaded;
  late Map<String, Event> remote;
  late List<String> requested;

  setUp(() {
    timeline = _MockTimeline();
    loaded = [];
    remote = {};
    requested = [];
    when(() => timeline.events).thenAnswer((_) => loaded);
    when(() => timeline.getEventById(any())).thenAnswer((inv) async {
      final id = inv.positionalArguments.single as String;
      requested.add(id);
      return remote[id];
    });
  });

  Widget wrap(String eventId, {int generation = 0}) => MaterialApp(
    home: Scaffold(
      body: TimelineEventBuilder(
        timeline: timeline,
        eventId: EventId(eventId),
        builder: (context, e) => Text('$generation:${e?.body ?? '…'}'),
      ),
    ),
  );

  testWidgets('再描画しても getEventById は 1 回だけ', (tester) async {
    remote[r'$a'] = _event(r'$a', 'A');
    await tester.pumpWidget(wrap(r'$a'));
    await tester.pump();
    expect(find.text('0:A'), findsOneWidget);

    for (var i = 1; i <= 3; i++) {
      await tester.pumpWidget(wrap(r'$a', generation: i));
      await tester.pump();
      expect(find.text('$i:A'), findsOneWidget);
    }
    expect(requested, [r'$a']);
  });

  testWidgets('取得に失敗したら次の再描画で取り直す', (tester) async {
    var fail = true;
    when(() => timeline.getEventById(any())).thenAnswer((inv) async {
      final id = inv.positionalArguments.single as String;
      requested.add(id);
      if (fail) throw Exception('offline');
      return _event(id, 'A');
    });
    await tester.pumpWidget(wrap(r'$a'));
    await tester.pump();
    expect(find.text('0:…'), findsOneWidget);

    fail = false;
    await tester.pumpWidget(wrap(r'$a', generation: 1));
    await tester.pump();
    expect(find.text('1:A'), findsOneWidget);

    // 取得できたあとは再描画しても取り直さない。
    await tester.pumpWidget(wrap(r'$a', generation: 2));
    await tester.pump();
    expect(find.text('2:A'), findsOneWidget);
    expect(requested, [r'$a', r'$a']);
  });

  testWidgets('eventId が変わったら取り直し、前のイベントを出さない', (tester) async {
    remote[r'$a'] = _event(r'$a', 'A');
    remote[r'$b'] = _event(r'$b', 'B');
    await tester.pumpWidget(wrap(r'$a'));
    await tester.pump();
    expect(find.text('0:A'), findsOneWidget);

    await tester.pumpWidget(wrap(r'$b'));
    expect(find.text('0:A'), findsNothing);
    await tester.pump();
    expect(find.text('0:B'), findsOneWidget);
    expect(requested, [r'$a', r'$b']);
  });

  testWidgets('タイムラインに読み込み済みなら同期的に最新版を使う', (tester) async {
    remote[r'$a'] = _event(r'$a', '古い版');
    loaded = [_event(r'$a', '復号済み')];
    await tester.pumpWidget(wrap(r'$a'));
    expect(find.text('0:復号済み'), findsOneWidget);
    expect(requested, isEmpty);

    // 後から差し替わった（復号・編集された）イベントも次の描画で反映される。
    loaded = [_event(r'$a', '更新後')];
    await tester.pumpWidget(wrap(r'$a', generation: 1));
    expect(find.text('1:更新後'), findsOneWidget);
    expect(requested, isEmpty);
  });
}
