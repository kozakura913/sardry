// 他 PC からの接続を受け付けるかのチェックボックス。
//
// 画面共有ピッカーの WHIP タブと設定画面で共用する。オンにすると WHIP サーバーが
// 0.0.0.0 で待ち受け、他の PC の OBS からも配信を受け付ける。
// 切り替えは設定として保存し、稼働中のサーバーは設定変更でやり直す。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../whip/whip_models.dart';
import '../whip/whip_providers.dart';

/// 待受けアドレスを 127.0.0.1 と 0.0.0.0 の間で切り替えるチェックボックス。
class WhipAllowRemoteCheckbox extends ConsumerWidget {
  const WhipAllowRemoteCheckbox({super.key, required this.checkboxKey});

  /// チェックボックス自体に付けるテスト用キー。
  final Key checkboxKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled =
        ref.watch(whipConfigProvider).value?.allowRemote ??
        kDefaultWhipAllowRemote;
    // カード (DecoratedBox) の上に透明な Material を置き、ListTile のインクが
    // 消える警告を出さない (VoiceSettingsToggleCard と同じ手)。
    return Material(
      type: MaterialType.transparency,
      child: CheckboxListTile(
        key: checkboxKey,
        dense: true,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: enabled,
        onChanged: (v) => unawaited(
          ref.read(whipConfigProvider.notifier).setAllowRemote(v ?? false),
        ),
        title: Text(
          context.l10n.voiceWhipAllowRemote,
          style: const TextStyle(fontSize: 12),
        ),
      ),
    );
  }
}
