// 送信に失敗したメッセージの再送・破棄 UI。

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';

class SendError extends StatelessWidget {
  const SendError({super.key, required this.event});
  final Event event;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 14, color: colors.danger),
          const SizedBox(width: 6),
          Text(
            l10n.chatSendFailed,
            style: TextStyle(color: colors.danger, fontSize: 12),
          ),
          TextButton(
            onPressed: () => unawaited(
              runUiAction(
                context,
                () => event.sendAgain(),
                errorMessage: l10n.chatResendFailed,
              ),
            ),
            child: Text(l10n.chatResend),
          ),
          TextButton(
            onPressed: () => unawaited(
              runUiAction(
                context,
                () => event.cancelSend(),
                errorMessage: l10n.chatDiscardFailed,
              ),
            ),
            child: Text(l10n.chatDiscard),
          ),
        ],
      ),
    );
  }
}
