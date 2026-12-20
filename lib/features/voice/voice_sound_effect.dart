// 通話の効果音（参加・退出・配信開始・配信終了）の種類とアセットパス。

/// 通話中に再生する効果音。
enum VoiceSoundEffect {
  /// 通話への接続に成功したとき。
  join('assets/sounds/vc_join.ogg'),

  /// 接続中・再接続中の通話から明示的に退出したとき。
  leave('assets/sounds/vc_leave.ogg'),

  /// ローカルまたはリモートの映像配信が始まったとき。
  streamStart('assets/sounds/stream_start.ogg'),

  /// ローカルまたはリモートの映像配信が終わったとき。
  streamEnd('assets/sounds/stream_end.ogg');

  const VoiceSoundEffect(this.assetPath);

  /// Flutter アセットとしての OGG Vorbis ファイルパス。
  final String assetPath;
}
