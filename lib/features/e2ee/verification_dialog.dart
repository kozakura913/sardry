// デバイス検証（絵文字 SAS）のダイアログ。
//
// 自分から始める場合: startSelfVerification()
// 他デバイスから要求された場合: client.onKeyVerificationRequest を受けて showVerificationDialog()

import 'package:material_ui/material_ui.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'verification_methods.dart';

/// 自分の他のデバイスに検証を要求する。
Future<bool> startSelfVerification(BuildContext context, Client client) async {
  final l10n = context.l10n;
  final userId = client.userID;
  if (userId == null) {
    throw Exception(l10n.e2eeVerifyNoLoginInfo);
  }
  var keys = client.userDeviceKeys[userId];
  if (keys == null || keys.deviceKeys.length <= 1) {
    await client.updateUserDeviceKeys(additionalUsers: {userId});
    keys = client.userDeviceKeys[userId];
  }
  if (keys == null) {
    throw Exception(l10n.e2eeVerifyDeviceKeysFailed);
  }
  final hasOther = keys.deviceKeys.keys.any((id) => id != client.deviceID);
  if (!hasOther) {
    throw Exception(l10n.e2eeVerifyNoOtherDevice);
  }
  final verification = await keys.startVerification();
  if (!context.mounted) return false;
  return showVerificationDialog(context, verification);
}

Future<bool> showVerificationDialog(
  BuildContext context,
  KeyVerification verification,
) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => VerificationDialog(verification: verification),
  );
  return result ?? false;
}

class VerificationDialog extends StatefulWidget {
  const VerificationDialog({super.key, required this.verification});
  final KeyVerification verification;

  @override
  State<VerificationDialog> createState() => _VerificationDialogState();
}

class _VerificationDialogState extends State<VerificationDialog> {
  final _ssssInput = TextEditingController();
  KeyVerification get v => widget.verification;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    v.onUpdate = () {
      if (mounted) setState(() {});
    };
  }

  @override
  void dispose() {
    v.onUpdate = null;
    _ssssInput.dispose();
    super.dispose();
  }

  Future<void> _act(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final (title, body, actions) = _content(context);
    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            body,
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: colors.danger, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actions: actions,
    );
  }

  (String, Widget, List<Widget>) _content(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final text = context.appText;
    Widget cancel([String? label]) => TextButton(
      onPressed: _busy
          ? null
          : () async {
              await v.cancel('m.user');
              if (context.mounted) Navigator.pop(context, false);
            },
      child: Text(label ?? l10n.commonCancel),
    );

    if (v.canceled) {
      final reason =
          v.canceledReason ?? v.canceledCode ?? l10n.e2eeVerifyUnknownReason;
      return (
        l10n.e2eeVerifyCanceledTitle,
        Text(l10n.e2eeVerifyCanceledReason(reason), style: text.dim),
        [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.commonClose),
          ),
        ],
      );
    }

    switch (v.state) {
      case KeyVerificationState.askAccept:
        return (
          l10n.e2eeVerifyRequestTitle,
          Text(
            l10n.e2eeVerifyRequestBody(
              '${v.userId}',
              v.deviceId ?? l10n.e2eeVerifyNewDevice,
            ),
          ),
          [
            TextButton(
              onPressed: _busy
                  ? null
                  : () async {
                      await v.rejectVerification();
                      if (context.mounted) Navigator.pop(context, false);
                    },
              child: Text(l10n.e2eeVerifyReject),
            ),
            FilledButton(
              onPressed: _busy ? null : () => _act(v.acceptVerification),
              child: Text(l10n.e2eeVerifyAccept),
            ),
          ],
        );
      case KeyVerificationState.askChoice:
        if (!v.startedVerification &&
            isSasOnlyVerification(v.possibleMethods)) {
          // QR 非対応で SAS のみ選択可能な場合、承諾側から start を送ると
          // 開始側と同時に start を送る glare になり、SAS 入力の順序が
          // 食い違うことがある。承諾側は開始側からの start 到着を待つ。
          return (
            l10n.e2eeVerifyWaitingTitle,
            Row(
              children: [
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(l10n.e2eeVerifyWaitingStartBody)),
              ],
            ),
            [cancel()],
          );
        }
        return (
          l10n.e2eeVerifyChooseMethodTitle,
          Text(l10n.e2eeVerifyEmojiChoiceBody),
          [
            cancel(),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () => _act(() {
                      // matrix Dart SDK 20.0.0 の makeSas() は SAS 入力の
                      // ユーザー/デバイス情報の連結順を startedVerification で
                      // 決めるが、仕様上は start を送った側が先であるべき。
                      // 承諾側から continueVerification で start を送る場合に
                      // SDK がこのフラグを立てないため、公開フィールドを直接
                      // 更新して開始側として扱わせる回避策。
                      v.startedVerification = true;
                      return v.continueVerification(EventTypes.Sas);
                    }),
              child: Text(l10n.e2eeVerifyEmojiAction),
            ),
          ],
        );
      case KeyVerificationState.askSSSS:
        return (
          l10n.e2eeVerifyRecoveryKeyTitle,
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.e2eeVerifyRecoveryKeyBody, style: text.dim),
              const SizedBox(height: 12),
              TextField(
                controller: _ssssInput,
                enabled: !_busy,
                decoration: InputDecoration(
                  hintText: l10n.e2eeVerifyRecoveryKeyHint,
                  prefixIcon: const Icon(Icons.key, size: 18),
                ),
              ),
            ],
          ),
          [
            cancel(),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _act(() => v.openSSSS(skip: true)),
              child: Text(l10n.e2eeVerifySkip),
            ),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () => _act(
                      () => v.openSSSS(keyOrPassphrase: _ssssInput.text.trim()),
                    ),
              child: Text(l10n.e2eeVerifyUnlock),
            ),
          ],
        );
      case KeyVerificationState.askSas:
        final emojis = v.sasTypes.contains('emoji')
            ? v.sasEmojis
            : const <KeyVerificationEmoji>[];
        return (
          l10n.e2eeVerifyEmojiTitle,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.e2eeVerifyEmojiBody, style: text.dim),
              const SizedBox(height: 16),
              if (emojis.isNotEmpty)
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final e in emojis)
                      SizedBox(
                        width: 72,
                        child: Column(
                          children: [
                            Text(e.emoji, style: const TextStyle(fontSize: 34)),
                            const SizedBox(height: 4),
                            Text(
                              e.name,
                              style: text.dim,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                  ],
                )
              else
                Text(
                  v.sasNumbers.join('  '),
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          [
            TextButton(
              onPressed: _busy ? null : () => _act(v.rejectSas),
              child: Text(l10n.e2eeVerifyMismatch),
            ),
            FilledButton(
              onPressed: _busy ? null : () => _act(v.acceptSas),
              child: Text(l10n.e2eeVerifyMatch),
            ),
          ],
        );
      case KeyVerificationState.done:
        return (
          l10n.e2eeVerifyDoneTitle,
          Row(
            children: [
              Icon(Icons.verified_user, color: colors.accentBright),
              const SizedBox(width: 10),
              Expanded(child: Text(l10n.e2eeVerifyDoneBody)),
            ],
          ),
          [
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.commonDone),
            ),
          ],
        );
      case KeyVerificationState.error:
        return (
          l10n.e2eeVerifyFailedTitle,
          Text(l10n.e2eeVerifyFailedBody),
          [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.commonClose),
            ),
          ],
        );
      case KeyVerificationState.waitingAccept:
      case KeyVerificationState.waitingSas:
      case KeyVerificationState.showQRSuccess:
      case KeyVerificationState.confirmQRScan:
        return (
          l10n.e2eeVerifyWaitingTitle,
          Row(
            children: [
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(l10n.e2eeVerifyWaitingBody)),
            ],
          ),
          [cancel()],
        );
    }
  }
}
