import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/chat/message_grouping.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));
  final base = DateTime(2026, 12, 10, 12);
  GroupableItem<String> m(
    String id,
    String sender,
    int minutes, {
    bool reply = false,
    bool message = true,
    DateTime? at,
  }) => GroupableItem(
    value: id,
    senderId: sender,
    time: at ?? base.add(Duration(minutes: minutes)),
    isReply: reply,
    isMessage: message,
  );

  List<bool> starts(List<TimelineRow<String>> rows) => [
    for (final r in rows)
      if (r is MessageRow<String>) r.isGroupStart,
  ];

  test('同じ送信者の 5 分以内の連続メッセージはまとめる', () {
    final rows = groupMessages([
      m('1', 'a', 0),
      m('2', 'a', 3),
      m('3', 'a', 5),
      m('4', 'a', 11),
    ]);
    expect(rows.first, isA<DateSeparatorRow<String>>());
    expect(starts(rows), [true, false, false, true]);
  });

  test('送信者が変わる・返信・システム表示のあとは新しいグループ', () {
    final rows = groupMessages([
      m('1', 'a', 0),
      m('2', 'b', 1),
      m('3', 'b', 2, reply: true),
      m('4', 'b', 3, message: false),
      m('5', 'b', 4),
    ]);
    expect(starts(rows), [true, true, true, true, true]);
  });

  test('日付が変わる位置に区切りを入れる', () {
    final rows = groupMessages([
      m('1', 'a', 0, at: DateTime(2026, 12, 9, 23, 58)),
      m('2', 'a', 0, at: DateTime(2026, 12, 10, 0, 1)),
    ]);
    expect(rows.whereType<DateSeparatorRow<String>>().map((r) => r.date), [
      DateTime(2026, 12, 9),
      DateTime(2026, 12, 10),
    ]);
    expect(starts(rows), [true, true]);
  });

  test('相対時刻の表示', () {
    final now = DateTime(2026, 12, 10, 15, 0);
    expect(
      formatRelativeTime(
        now.subtract(const Duration(seconds: 20)),
        l10n,
        now: now,
      ),
      'たった今',
    );
    expect(
      formatRelativeTime(
        now.subtract(const Duration(minutes: 5)),
        l10n,
        now: now,
      ),
      '5分前',
    );
    expect(
      formatRelativeTime(DateTime(2026, 12, 10, 9, 5), l10n, now: now),
      '09:05',
    );
    expect(
      formatRelativeTime(DateTime(2026, 12, 9, 22, 30), l10n, now: now),
      '昨日 22:30',
    );
    expect(
      formatRelativeTime(DateTime(2026, 3, 1, 8, 0), l10n, now: now),
      '3/1 08:00',
    );
    expect(
      formatRelativeTime(DateTime(2025, 3, 1, 8, 0), l10n, now: now),
      '2025/3/1 08:00',
    );
    expect(formatDateSeparator(DateTime(2026, 12, 10), l10n), '2026年12月10日');
  });
}
