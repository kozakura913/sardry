// 送信待ちの添付ファイル。

import 'dart:typed_data';

class PendingFile {
  PendingFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}
