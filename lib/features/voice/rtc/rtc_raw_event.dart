// MatrixRTC のメンバーシップ計算の入力になる生のイベント。

/// メンバーシップ計算の入力になる生のイベント。
class RtcRawEvent {
  const RtcRawEvent({
    required this.type,
    required this.content,
    required this.sender,
    required this.originServerTs,
    this.stateKey,
    this.eventId,
  });

  final String type;
  final Map<String, Object?> content;
  final String sender;
  final int originServerTs;
  final String? stateKey;
  final String? eventId;

  /// sticky event のキー（m.rtc.member）。
  String? get stickyKey {
    final k = content['sticky_key'] ?? content['msc4354_sticky_key'];
    return k is String ? k : null;
  }
}
