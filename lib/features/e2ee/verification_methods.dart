// デバイス検証で選択可能な方式を判定する純粋関数。

import 'package:matrix/matrix.dart';

/// 選択可能な検証方式が SAS のみかどうか。
///
/// QR など SAS 以外の方式が [possibleMethods] に含まれる場合は false を返す。
/// 空、または SAS を含まない場合も false とする。
bool isSasOnlyVerification(Iterable<String> possibleMethods) {
  final methods = possibleMethods.toSet();
  return methods.length == 1 && methods.contains(EventTypes.Sas);
}
