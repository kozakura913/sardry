// ログイン直後に表示する暗号化の初期設定。
//
// - 新規アカウント: リカバリーキーを生成して表示する
// - 既存アカウントの新しいデバイス: リカバリーキーの入力 or 他デバイスでの検証
// - どちらも「あとで」でスキップできる（設定画面から再開できる）

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';
import '../../core/client_manager.dart';
import '../../core/logging.dart';
import 'key_backup.dart';
import 'verification_dialog.dart';

/// 「あとで」を押したかどうか（起動中だけ保持）。
final e2eeSetupSkippedProvider = NotifierProvider<_SkipNotifier, bool>(
  _SkipNotifier.new,
);

class _SkipNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void skip() => state = true;
}

class BootstrapWizard extends ConsumerStatefulWidget {
  const BootstrapWizard({super.key, required this.info, this.asPage = true});

  final CryptoSetupInfo info;

  /// true: 全画面（ログイン直後）、false: ダイアログ内（設定から開いた場合）
  final bool asPage;

  @override
  ConsumerState<BootstrapWizard> createState() => _BootstrapWizardState();
}

class _BootstrapWizardState extends ConsumerState<BootstrapWizard> {
  final _keyInput = TextEditingController();
  String? _recoveryKey;
  String? _error;
  bool _busy = false;
  bool _savedConfirmed = false;

  @override
  void dispose() {
    _keyInput.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
    } catch (e, s) {
      log('e2ee').warning('暗号化の設定に失敗しました', e, s);
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _finish() {
    ref.invalidate(cryptoSetupInfoProvider);
    if (!widget.asPage && mounted) Navigator.of(context).maybePop();
  }

  Future<void> _verifyWithOtherDevice() => _run(() async {
    final client = ref.read(clientProvider);
    final ok = await startSelfVerification(context, client);
    if (!ok) return;
    final userId = client.userID;
    if (userId != null) {
      try {
        await client.updateUserDeviceKeys(additionalUsers: {userId});
      } catch (_) {}
    }
    try {
      await client.encryption?.keyManager.loadAllKeys();
    } catch (_) {}
    _finish();
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final content = MvCard(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.lock_outline, color: colors.accentBright),
              const SizedBox(width: 10),
              Text(
                context.l10n.e2eeTitle,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: colors.textStrong,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ..._body(),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: colors.danger, fontSize: 12)),
          ],
        ],
      ),
    );
    if (!widget.asPage) return content;
    return Scaffold(
      backgroundColor: colors.background,
      // AppBar がないため status bar / ナビゲーションバーの両方を避ける。
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: content,
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _body() {
    final client = ref.read(clientProvider);
    final l10n = context.l10n;
    final colors = context.appColors;
    final text = context.appText;

    if (_recoveryKey != null) {
      return [
        Text(l10n.e2eeRecoveryKeySaveTitle, style: text.section),
        const SizedBox(height: 8),
        Text(l10n.e2eeRecoveryKeySaveBody, style: text.dim),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.input,
            borderRadius: MvRadius.brLg,
          ),
          child: SelectableText(
            _recoveryKey!,
            style: text.code.copyWith(fontSize: 14, height: 1.6),
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _recoveryKey!));
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.e2eeRecoveryKeyCopied)),
                );
              }
            },
            icon: const Icon(Icons.copy, size: 16),
            label: Text(l10n.e2eeRecoveryKeyCopy),
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _savedConfirmed,
          onChanged: (v) => setState(() => _savedConfirmed = v ?? false),
          title: Text(
            l10n.e2eeSavedConfirm,
            style: const TextStyle(fontSize: 13),
          ),
          controlAffinity: ListTileControlAffinity.leading,
        ),
        FilledButton(
          onPressed: _savedConfirmed ? _finish : null,
          child: Text(l10n.commonDone),
        ),
      ];
    }

    switch (widget.info.status) {
      case CryptoSetupStatus.unavailable:
        return [
          Text(l10n.e2eeUnavailableBody),
          const SizedBox(height: 16),
          FilledButton(onPressed: _skip, child: Text(l10n.e2eeContinue)),
        ];
      case CryptoSetupStatus.ready:
        return [
          Text(l10n.e2eeReadyBody),
          const SizedBox(height: 16),
          FilledButton(onPressed: _finish, child: Text(l10n.commonClose)),
        ];
      case CryptoSetupStatus.notInitialized:
        // クロス署名も SSSS もないアカウントでは、他のデバイスで検証しても
        // 受け取れる鍵がなく状態は変わらない（同じ画面に戻ってしまう）ので、検証は出さない。
        return [
          Text(
            widget.info.hasOtherDevices
                ? l10n.e2eeNotInitializedOtherDevices
                : l10n.e2eeNotInitializedBody,
            style: const TextStyle(height: 1.5),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy
                ? null
                : () => _run(() async {
                    final key = await createCryptoIdentity(client);
                    setState(() => _recoveryKey = key);
                  }),
            child: Text(_busy ? l10n.e2eeCreating : l10n.e2eeSetupAction),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : _skip,
            child: Text(l10n.e2eeLater),
          ),
        ];
      case CryptoSetupStatus.needsRestore:
        return [
          Text(
            widget.info.hasSsss
                ? l10n.e2eeNeedsRestoreWithSsss
                : l10n.e2eeNeedsRestoreOtherDevice,
            style: const TextStyle(height: 1.5),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _busy ? null : _verifyWithOtherDevice,
            icon: const Icon(Icons.devices, size: 18),
            label: Text(l10n.e2eeVerifyWithOtherDevice),
          ),
          if (widget.info.hasSsss) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _keyInput,
              enabled: !_busy,
              decoration: InputDecoration(
                hintText: l10n.e2eeRecoveryKeyHint,
                prefixIcon: const Icon(Icons.key, size: 18),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      await restoreWithRecoveryKey(
                        client,
                        _keyInput.text,
                        l10n,
                      );
                      _finish();
                    }),
              child: Text(_busy ? l10n.e2eeRestoring : l10n.e2eeRestoreAction),
            ),
          ] else ...[
            const SizedBox(height: 12),
            Text(l10n.e2eeNoRecoveryKey, style: text.dim),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _busy ? null : _confirmReset,
                style: TextButton.styleFrom(foregroundColor: colors.danger),
                child: Text(l10n.e2eeResetKey),
              ),
              TextButton(
                onPressed: _busy ? null : _skip,
                child: Text(l10n.e2eeLater),
              ),
            ],
          ),
        ];
    }
  }

  void _skip() {
    ref.read(e2eeSetupSkippedProvider.notifier).skip();
    if (!widget.asPage) Navigator.of(context).maybePop();
  }

  Future<void> _confirmReset() async {
    final l10n = context.l10n;
    final colors = context.appColors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.e2eeResetConfirmTitle),
        content: Text(l10n.e2eeResetConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.e2eeResetConfirmAction),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final client = ref.read(clientProvider);
    await _run(() async {
      final key = await createCryptoIdentity(client);
      setState(() => _recoveryKey = key);
    });
  }
}
