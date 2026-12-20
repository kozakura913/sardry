/// ビルドチャンネル。
enum BuildChannel {
  dev,
  debug,
  nightly,
  release;

  /// `--dart-define=MV_BUILD_CHANNEL` の値を解釈する。未知の値は開発ビルド。
  static BuildChannel parse(String value) =>
      switch (value.trim().toLowerCase()) {
        'nightly' => BuildChannel.nightly,
        'debug' => BuildChannel.debug,
        'release' => BuildChannel.release,
        _ => BuildChannel.dev,
      };
}
