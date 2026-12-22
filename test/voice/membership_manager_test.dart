// membership_manager.dart のテスト（fake_async で時間を進める）。

import 'dart:async';
import 'dart:collection';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix_api_lite.dart' show MatrixException;
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/rtc/membership_manager.dart';

const t0 = 1700000000000;

class Call {
  Call(
    this.method,
    this.atMs, {
    this.stateKey,
    this.content,
    this.delayId,
    this.delayMs,
  });
  final String method;
  final int atMs;
  final String? stateKey;
  final Map<String, Object?>? content;
  final String? delayId;
  final int? delayMs;
  @override
  String toString() => '$method@${atMs - t0} $content';
}

class FakeApi implements RtcMembershipApi {
  FakeApi(this.now);
  final int Function() now;
  final calls = <Call>[];

  /// メソッド名 → 次の呼び出しで投げるエラー（先頭から順に消費）。
  final errors = <String, Queue<Object>>{};

  /// 応答を遅らせる（送信中に退出するテスト用）。
  Completer<void>? gate;

  void failNext(String method, Object error, {int times = 1}) {
    final q = errors.putIfAbsent(method, Queue.new);
    for (var i = 0; i < times; i++) {
      q.add(error);
    }
  }

  Future<void> _maybeFail(String method) async {
    final g = gate;
    if (g != null) await g.future;
    final q = errors[method];
    if (q != null && q.isNotEmpty) throw q.removeFirst();
  }

  @override
  Future<void> sendStateEvent(
    String roomId,
    String eventType,
    String stateKey,
    Map<String, Object?> content,
  ) async {
    calls.add(Call('state', now(), stateKey: stateKey, content: content));
    await _maybeFail('state');
  }

  int _delayCounter = 0;

  @override
  Future<String> sendDelayedStateEvent(
    String roomId,
    String eventType,
    String stateKey,
    Map<String, Object?> content, {
    required int delayMs,
  }) async {
    calls.add(
      Call(
        'delayed',
        now(),
        stateKey: stateKey,
        content: content,
        delayMs: delayMs,
      ),
    );
    await _maybeFail('delayed');
    return 'delay${++_delayCounter}';
  }

  @override
  Future<void> restartDelayedEvent(String delayId) async {
    calls.add(Call('restart', now(), delayId: delayId));
    await _maybeFail('restart');
  }

  @override
  Future<void> sendDelayedEventNow(String delayId) async {
    calls.add(Call('sendNow', now(), delayId: delayId));
    await _maybeFail('sendNow');
  }

  @override
  Future<void> cancelDelayedEvent(String delayId) async {
    calls.add(Call('cancel', now(), delayId: delayId));
    await _maybeFail('cancel');
  }

  List<Call> of(String method) =>
      calls.where((c) => c.method == method).toList();
}

MatrixException rateLimited(int ms) => MatrixException.fromJson({
  'errcode': 'M_LIMIT_EXCEEDED',
  'error': 'slow down',
  'retry_after_ms': ms,
});

MatrixException notFound() =>
    MatrixException.fromJson({'errcode': 'M_NOT_FOUND', 'error': 'gone'});

MatrixException forbidden() =>
    MatrixException.fromJson({'errcode': 'M_FORBIDDEN', 'error': 'no'});

const expiry = 600000; // 10 分

void main() {
  late FakeAsync fa;
  late FakeApi api;
  late RtcMembershipManager mm;

  int now() => t0 + fa.elapsed.inMilliseconds;

  RtcMembershipManager create({
    RtcMembershipConfig config = const RtcMembershipConfig(),
    RtcVoiceMemberFlags initialVoiceFlags = const RtcVoiceMemberFlags(),
  }) => RtcMembershipManager(
    api: api,
    roomId: '!room:matrix.org',
    userId: '@alice:matrix.org',
    deviceId: 'ABCDEF',
    transports: [
      RtcTransport.livekit(
        livekitServiceUrl: 'https://livekit-jwt.call.matrix.org',
      ),
    ],
    config: config,
    nowMs: now,
    initialVoiceFlags: initialVoiceFlags,
  );

  void run(void Function() body) {
    fakeAsync((async) {
      fa = async;
      api = FakeApi(now);
      body();
    });
  }

  test('参加: expires = 10 分、created_ts なし、state_key は _@user_DEVICE_m.call', () {
    run(() {
      mm = create();
      mm.join();
      fa.flushMicrotasks();
      final join = api.of('state').single;
      expect(join.stateKey, '_@alice:matrix.org_ABCDEF_m.call');
      expect(join.content!['expires'], expiry);
      expect(join.content!.containsKey('created_ts'), isFalse);
      expect(join.content!['device_id'], 'ABCDEF');
      expect(join.content!['application'], 'm.call');
      expect(join.content!['call_id'], '');
      expect(mm.status, RtcMembershipStatus.connected);
      expect(mm.hasMemberEvent, isTrue);
    });
  });

  test('80% 経過ごとに更新し、expires を伸ばして created_ts を保つ', () {
    run(() {
      mm = create();
      mm.join();
      fa.flushMicrotasks();
      expect(mm.nextRefreshAtMs, t0 + 480000);

      fa.elapse(const Duration(milliseconds: 479999));
      expect(api.of('state'), hasLength(1));
      fa.elapse(const Duration(milliseconds: 1));
      expect(api.of('state'), hasLength(2));
      final r1 = api.of('state')[1];
      expect(r1.atMs, t0 + 480000);
      expect(r1.content!['expires'], 2 * expiry);
      // 自分のメンバーシップがまだ sync で届いていなければ、送信した時刻を使う。
      expect(r1.content!['created_ts'], t0);
      expect(mm.expireUpdateIterations, 2);

      // 次は startTime + 2 * expires - 20%（= 18 分）。
      expect(mm.nextRefreshAtMs, t0 + 2 * expiry - 120000);
      fa.elapse(const Duration(milliseconds: 600000));
      final r2 = api.of('state')[2];
      expect(r2.atMs, t0 + 1080000);
      expect(r2.content!['expires'], 3 * expiry);
      expect(r2.content!['created_ts'], t0);
    });
  });

  test('sync で届いた自分のメンバーシップの created_ts を使う', () {
    run(() {
      mm = create();
      mm.join();
      fa.flushMicrotasks();
      final own = parseRtcMemberships(
        type: kCallMemberEventType,
        content: api.of('state').single.content!,
        sender: '@alice:matrix.org',
        originServerTs: t0 - 250, // サーバーの時刻
      );
      mm.onMembershipsChanged(own);
      fa.elapse(const Duration(milliseconds: 480000));
      expect(api.of('state').last.content!['created_ts'], t0 - 250);
    });
  });

  test('退出: {} を送り、以後は更新しない', () {
    run(() {
      mm = create();
      mm.join();
      fa.flushMicrotasks();
      bool? result;
      mm.leave().then((r) => result = r);
      fa.flushMicrotasks();
      expect(result, isTrue);
      expect(api.of('state').last.content, isEmpty);
      expect(mm.status, RtcMembershipStatus.disconnected);
      expect(mm.hasMemberEvent, isFalse);
      fa.elapse(const Duration(hours: 1));
      expect(api.of('state'), hasLength(2));
    });
  });

  test('参加の送信中に退出しても、送信後に {} を送る', () {
    run(() {
      mm = create();
      api.gate = Completer<void>();
      mm.join();
      fa.flushMicrotasks();
      expect(api.of('state'), hasLength(1));
      bool? result;
      mm.leave().then((r) => result = r);
      fa.flushMicrotasks();
      expect(result, isNull);
      api.gate!.complete();
      api.gate = null;
      fa.flushMicrotasks();
      expect(result, isTrue);
      expect(api.of('state').map((c) => c.content!.isEmpty), [false, true]);
      fa.elapse(const Duration(hours: 1));
      expect(api.of('state'), hasLength(2));
    });
  });

  test('M_LIMIT_EXCEEDED は retry_after_ms 後にやり直す', () {
    run(() {
      mm = create();
      api.failNext('state', rateLimited(2500));
      mm.join();
      fa.flushMicrotasks();
      expect(api.of('state'), hasLength(1));
      expect(mm.status, RtcMembershipStatus.connecting);
      fa.elapse(const Duration(milliseconds: 2499));
      expect(api.of('state'), hasLength(1));
      fa.elapse(const Duration(milliseconds: 1));
      expect(api.of('state'), hasLength(2));
      expect(mm.status, RtcMembershipStatus.connected);
      // 更新の基準は成功した時刻。
      expect(mm.nextRefreshAtMs, t0 + 2500 + 480000);
    });
  });

  test('retry_after_ms が無ければ 5 秒後', () {
    run(() {
      mm = create();
      api.failNext(
        'state',
        MatrixException.fromJson({'errcode': 'M_LIMIT_EXCEEDED'}),
      );
      mm.join();
      fa.elapse(const Duration(milliseconds: 4999));
      expect(api.of('state'), hasLength(1));
      fa.elapse(const Duration(milliseconds: 1));
      expect(api.of('state'), hasLength(2));
    });
  });

  test('レート制限が 10 回を超えたら失敗', () {
    run(() {
      mm = create();
      api.failNext('state', rateLimited(1000), times: 11);
      Object? error;
      mm.join().catchError((Object e) => error = e);
      fa.elapse(const Duration(seconds: 30));
      expect(api.of('state'), hasLength(11));
      expect(error, isA<RtcMembershipException>());
      expect(mm.status, RtcMembershipStatus.failed);
    });
  });

  test('ネットワークエラーは 3 秒後にやり直す', () {
    run(() {
      mm = create();
      api.failNext('state', TimeoutException('t'));
      mm.join();
      fa.elapse(const Duration(milliseconds: 2999));
      expect(api.of('state'), hasLength(1));
      fa.elapse(const Duration(milliseconds: 1));
      expect(api.of('state'), hasLength(2));
      expect(mm.status, RtcMembershipStatus.connected);
    });
  });

  test('更新時のレート制限もやり直す', () {
    run(() {
      mm = create();
      mm.join();
      fa.flushMicrotasks();
      api.failNext('state', rateLimited(1000));
      fa.elapse(const Duration(milliseconds: 480000));
      expect(api.of('state'), hasLength(2));
      fa.elapse(const Duration(milliseconds: 1000));
      expect(api.of('state'), hasLength(3));
      expect(api.of('state')[2].content!['expires'], 2 * expiry);
      expect(mm.status, RtcMembershipStatus.connected);
    });
  });

  test('回復できないエラーは失敗にする', () {
    run(() {
      mm = create();
      api.failNext('state', forbidden());
      Object? error;
      mm.join().catchError((Object e) => error = e);
      fa.flushMicrotasks();
      expect(error, isA<MatrixException>());
      expect(mm.status, RtcMembershipStatus.failed);
    });
  });

  test('自分のメンバーシップが消されたら（猶予後に）参加し直す', () {
    run(() {
      mm = create();
      mm.join();
      fa.flushMicrotasks();
      // 送信直後は無視する。
      mm.onMembershipsChanged(const []);
      fa.flushMicrotasks();
      expect(api.of('state'), hasLength(1));
      fa.elapse(const Duration(seconds: 11));
      mm.onMembershipsChanged(const []);
      fa.flushMicrotasks();
      expect(api.of('state'), hasLength(2));
      expect(api.of('state')[1].content!.containsKey('created_ts'), isFalse);
      expect(mm.status, RtcMembershipStatus.connected);
    });
  });

  test('レート制限で待っている更新は、その間の参加し直しを上書きしない', () {
    run(() {
      mm = create();
      mm.join();
      fa.flushMicrotasks();
      final own = parseRtcMemberships(
        type: kCallMemberEventType,
        content: api.of('state').single.content!,
        sender: '@alice:matrix.org',
        originServerTs: t0 - 250,
      );
      mm.onMembershipsChanged(own);

      // 更新がレート制限で 5 秒待つ。
      api.failNext('state', rateLimited(5000));
      fa.elapse(const Duration(milliseconds: 480000));
      expect(api.of('state'), hasLength(2));
      expect(api.of('state')[1].content!['expires'], 2 * expiry);

      // 待っている間に自分のメンバーシップが消され、参加し直す。
      fa.elapse(const Duration(milliseconds: 1000));
      mm.onMembershipsChanged(const []);
      fa.flushMicrotasks();
      expect(api.of('state'), hasLength(3));
      final rejoin = api.of('state')[2];
      expect(rejoin.content!['expires'], expiry);
      expect(rejoin.content!.containsKey('created_ts'), isFalse);
      expect(mm.status, RtcMembershipStatus.connected);

      // 待機が明けても古い内容（古い created_ts・2 期間分の expires）は送らない。
      fa.elapse(const Duration(milliseconds: 4000));
      expect(api.of('state'), hasLength(3));
      expect(mm.expireUpdateIterations, 1);
      expect(mm.nextRefreshAtMs, t0 + 481000 + 480000);

      // 次の更新は参加し直した時刻を基準にする。
      fa.elapse(const Duration(milliseconds: 476000));
      expect(api.of('state'), hasLength(4));
      final r = api.of('state')[3];
      expect(r.atMs, t0 + 481000 + 480000);
      expect(r.content!['expires'], 2 * expiry);
      expect(r.content!['created_ts'], t0 + 481000);
    });
  });

  group('音声・配信状態フラグ（updateVoiceFlags）', () {
    test('initialVoiceFlags を初回参加の state event に含める', () {
      run(() {
        mm = create(
          initialVoiceFlags: const RtcVoiceMemberFlags(
            isMuted: true,
            isDeafened: true,
            isStreaming: true,
          ),
        );
        mm.join();
        fa.flushMicrotasks();
        final join = api.of('state').single;
        expect(join.content![kSardryMutedField], isTrue);
        expect(join.content![kSableDeafenedField], isTrue);
        expect(join.content![kSableScreenSharingField], isTrue);
      });
    });

    test('既定のフラグではキーを出力しない', () {
      run(() {
        mm = create();
        mm.join();
        fa.flushMicrotasks();
        final join = api.of('state').single;
        expect(join.content!.containsKey(kSardryMutedField), isFalse);
        expect(join.content!.containsKey(kSableDeafenedField), isFalse);
        expect(join.content!.containsKey(kSableScreenSharingField), isFalse);
      });
    });

    test('500ms 以内の連続変更は 1 回の送信にまとめる', () {
      run(() {
        mm = create();
        mm.join();
        fa.flushMicrotasks();
        expect(api.of('state'), hasLength(1));

        mm.updateVoiceFlags(const RtcVoiceMemberFlags(isMuted: true));
        fa.elapse(const Duration(milliseconds: 300));
        mm.updateVoiceFlags(
          const RtcVoiceMemberFlags(isMuted: true, isStreaming: true),
        );
        fa.elapse(const Duration(milliseconds: 499));
        expect(api.of('state'), hasLength(1));
        fa.elapse(const Duration(milliseconds: 1));
        fa.flushMicrotasks();
        expect(api.of('state'), hasLength(2));
        final sent = api.of('state')[1].content!;
        expect(sent[kSardryMutedField], isTrue);
        expect(sent[kSableScreenSharingField], isTrue);
        expect(sent.containsKey(kSableDeafenedField), isFalse);
      });
    });

    test('デバウンス中に元の値へ戻った場合は送信しない', () {
      run(() {
        mm = create();
        mm.join();
        fa.flushMicrotasks();

        mm.updateVoiceFlags(const RtcVoiceMemberFlags(isMuted: true));
        fa.elapse(const Duration(milliseconds: 100));
        mm.updateVoiceFlags(const RtcVoiceMemberFlags());
        fa.elapse(const Duration(seconds: 1));
        fa.flushMicrotasks();
        expect(api.of('state'), hasLength(1));
      });
    });

    test('updateVoiceFlags 送信時も created_ts と expires を維持する', () {
      run(() {
        mm = create();
        mm.join();
        fa.flushMicrotasks();
        final own = parseRtcMemberships(
          type: kCallMemberEventType,
          content: api.of('state').single.content!,
          sender: '@alice:matrix.org',
          originServerTs: t0 - 250,
        );
        mm.onMembershipsChanged(own);

        mm.updateVoiceFlags(const RtcVoiceMemberFlags(isMuted: true));
        fa.elapse(const Duration(milliseconds: 500));
        fa.flushMicrotasks();
        expect(api.of('state'), hasLength(2));
        final update = api.of('state')[1];
        expect(update.content![kSardryMutedField], isTrue);
        expect(update.content!['created_ts'], t0 - 250);
        expect(update.content!['expires'], expiry);
        // 定期更新のスケジュールは変わらない。
        expect(mm.nextRefreshAtMs, t0 + 480000);
      });
    });

    test('参加中に変わったフラグは参加完了後に送る', () {
      run(() {
        mm = create(
          initialVoiceFlags: const RtcVoiceMemberFlags(isMuted: true),
        );
        api.gate = Completer<void>();
        mm.join();
        fa.flushMicrotasks();
        expect(api.of('state'), hasLength(1));

        mm.updateVoiceFlags(const RtcVoiceMemberFlags(isStreaming: true));
        api.gate!.complete();
        api.gate = null;
        fa.flushMicrotasks();
        expect(mm.status, RtcMembershipStatus.connected);
        expect(api.of('state').first.content![kSardryMutedField], isTrue);
        expect(
          api.of('state').first.content!.containsKey(kSableScreenSharingField),
          isFalse,
        );

        fa.elapse(const Duration(milliseconds: 500));
        fa.flushMicrotasks();
        expect(api.of('state'), hasLength(2));
        expect(api.of('state')[1].content![kSableScreenSharingField], isTrue);
        expect(
          api.of('state')[1].content!.containsKey(kSardryMutedField),
          isFalse,
        );
      });
    });

    test('delayed events 使用時はフラグ更新後に delayed leave を再始動する', () {
      run(() {
        const delayedConfig = RtcMembershipConfig(useDelayedEvents: true);
        mm = create(config: delayedConfig);
        mm.join();
        fa.elapse(Duration.zero);
        expect(api.of('state'), hasLength(1));
        expect(api.of('restart'), hasLength(1));

        mm.updateVoiceFlags(const RtcVoiceMemberFlags(isDeafened: true));
        fa.elapse(const Duration(milliseconds: 500));
        fa.flushMicrotasks();
        expect(api.of('state'), hasLength(2));
        expect(api.of('state')[1].content![kSableDeafenedField], isTrue);
        fa.elapse(Duration.zero);
        expect(api.of('restart'), hasLength(2));
        expect(api.of('restart').last.delayId, 'delay1');
      });
    });

    test('定期更新の送信中にデバウンスされたフラグ更新が古い expires で上書きしない', () {
      run(() {
        mm = create();
        mm.join();
        fa.flushMicrotasks();
        expect(api.of('state'), hasLength(1));

        // 定期更新（expires 2 期間）の送信をゲートで止める。
        api.gate = Completer<void>();
        fa.elapse(const Duration(milliseconds: 480000));
        expect(api.of('state'), hasLength(2));
        expect(api.of('state')[1].content!['expires'], 2 * expiry);

        // 定期更新の送信完了前にフラグを変更し、デバウンスを発火させる。
        mm.updateVoiceFlags(const RtcVoiceMemberFlags(isMuted: true));
        fa.elapse(const Duration(milliseconds: 500));
        expect(api.of('state'), hasLength(2));

        api.gate!.complete();
        api.gate = null;
        fa.flushMicrotasks();

        expect(api.of('state'), hasLength(3));
        final update = api.of('state')[2].content!;
        expect(update[kSardryMutedField], isTrue);
        expect(update['expires'], 2 * expiry);
        expect(mm.expireUpdateIterations, 2);
        expect(mm.nextRefreshAtMs, t0 + 2 * expiry - 120000);
      });
    });

    test('updateVoiceFlags の送信が最終失敗しても通話は継続する', () {
      run(() {
        mm = create();
        final errors = <Object>[];
        mm.errors.listen(errors.add);
        mm.join();
        fa.flushMicrotasks();

        api.failNext('state', forbidden());
        mm.updateVoiceFlags(const RtcVoiceMemberFlags(isMuted: true));
        fa.elapse(const Duration(milliseconds: 500));
        fa.flushMicrotasks();
        expect(api.of('state'), hasLength(2));
        expect(mm.status, RtcMembershipStatus.connected);
        expect(errors, isEmpty);

        // 次の操作では再送される。
        mm.updateVoiceFlags(
          const RtcVoiceMemberFlags(isMuted: true, isStreaming: true),
        );
        fa.elapse(const Duration(milliseconds: 500));
        fa.flushMicrotasks();
        expect(api.of('state'), hasLength(3));
        expect(api.of('state')[2].content![kSableScreenSharingField], isTrue);
      });
    });
  });

  group('delayed events（MSC4140）', () {
    const config = RtcMembershipConfig(useDelayedEvents: true);

    test('参加前に delayed leave を予約し、5 秒ごとに再始動する', () {
      run(() {
        mm = create(config: config);
        mm.join();
        fa.elapse(Duration.zero);
        expect(api.calls.map((c) => c.method).take(2), ['delayed', 'state']);
        final d = api.of('delayed').single;
        expect(d.content, isEmpty);
        expect(d.delayMs, 8000);
        expect(d.stateKey, '_@alice:matrix.org_ABCDEF_m.call');
        expect(mm.delayId, 'delay1');
        // 送信直後に 1 回、その後 5 秒ごと。
        expect(api.of('restart'), hasLength(1));
        fa.elapse(const Duration(seconds: 5));
        expect(api.of('restart'), hasLength(2));
        fa.elapse(const Duration(seconds: 10));
        expect(api.of('restart'), hasLength(4));
      });
    });

    test('退出は delayed leave を今すぐ送らせる', () {
      run(() {
        mm = create(config: config);
        mm.join();
        fa.elapse(Duration.zero);
        mm.leave();
        fa.flushMicrotasks();
        expect(api.of('sendNow').single.delayId, 'delay1');
        expect(api.of('state'), hasLength(1)); // {} は送らない
        expect(mm.status, RtcMembershipStatus.disconnected);
      });
    });

    test('delayed leave を送れなければ {} を送る', () {
      run(() {
        mm = create(config: config);
        mm.join();
        fa.elapse(Duration.zero);
        api.failNext('sendNow', notFound());
        mm.leave();
        fa.flushMicrotasks();
        expect(api.of('state').last.content, isEmpty);
      });
    });

    test('サーバーが未対応なら delayed events なしで参加する', () {
      run(() {
        mm = create(config: config);
        api.failNext(
          'delayed',
          MatrixException.fromJson({'errcode': 'M_UNRECOGNIZED'}),
        );
        mm.join();
        fa.elapse(Duration.zero);
        expect(api.of('state'), hasLength(1));
        expect(mm.delayId, isNull);
        fa.elapse(const Duration(seconds: 30));
        expect(api.of('restart'), isEmpty);
        mm.leave();
        fa.flushMicrotasks();
        expect(api.of('state').last.content, isEmpty);
      });
    });

    test('取り消された delayed leave は予約し直す', () {
      run(() {
        mm = create(config: config);
        // 参加直後の再始動で「見つからない」（state の送信で取り消されたサーバー）。
        api.failNext('restart', notFound());
        mm.join();
        fa.elapse(Duration.zero);
        expect(api.of('delayed'), hasLength(2));
        expect(mm.delayId, 'delay2');
        expect(api.of('state'), hasLength(1)); // 参加し直してはいない
      });
    });
  });
}
