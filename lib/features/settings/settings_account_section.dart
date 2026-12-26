// 設定画面のアカウント・セキュリティ節。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/app.dart';
import '../../app/l10n.dart';
import '../../app/session_reset.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import '../../app/widgets/mv_avatar.dart';
import '../../core/client_manager.dart';
import '../../core/logging.dart';
import '../e2ee/bootstrap_wizard.dart';
import '../e2ee/key_backup.dart';
import '../e2ee/verification_dialog.dart';

Future<void> confirmLogout(BuildContext context, Client client) async {
  final l10n = context.l10n;
  final colors = context.appColors;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.settingsLogoutConfirmTitle),
      content: Text(l10n.settingsLogoutConfirmBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: colors.danger,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.settingsLogoutAction),
        ),
      ],
    ),
  );
  if (ok != true) return;
  if (!context.mounted) return;
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    await performLogout(container: container, client: client);
    if (!client.isLogged()) {
      rootNavigatorKey.currentState?.popUntil((r) => r.isFirst);
    }
  } catch (e, s) {
    log('auth').warning('ログアウトに失敗しました', e, s);
    rootMessengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(l10n.settingsLogoutFailed('$e'))),
    );
  }
}

class SettingsAccountSection extends ConsumerStatefulWidget {
  const SettingsAccountSection({super.key});

  @override
  ConsumerState<SettingsAccountSection> createState() =>
      _SettingsAccountSectionState();
}

class _SettingsAccountSectionState
    extends ConsumerState<SettingsAccountSection> {
  final _name = TextEditingController();
  bool _loaded = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final client = ref.watch(clientProvider);
    return FutureBuilder<Profile>(
      future: client.fetchOwnProfile(),
      builder: (context, snap) {
        if (snap.hasData && !_loaded) {
          _loaded = true;
          _name.text = snap.data!.displayName ?? '';
        }
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(
              children: [
                MvAvatar(
                  name: snap.data?.displayName ?? client.userID ?? '?',
                  seed: client.userID ?? '',
                  mxc: snap.data?.avatarUrl,
                  size: 64,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        snap.data?.displayName ?? '',
                        style: text.header.copyWith(fontSize: 18),
                      ),
                      Text(
                        client.userID ?? '',
                        style: text.handle.copyWith(fontSize: 12),
                      ),
                      Text(
                        l10n.settingsAccountDevice(
                          client.deviceName ?? '',
                          client.deviceID ?? '',
                        ),
                        style: text.dim,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(l10n.settingsAccountDisplayName, style: text.section),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: TextField(controller: _name)),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: () => unawaited(
                    runUiAction(
                      context,
                      () async {
                        await client.setProfileField(
                          UserId(client.userID!),
                          'displayname',
                          {'displayname': _name.text.trim()},
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                l10n.settingsAccountDisplayNameChanged,
                              ),
                            ),
                          );
                        }
                      },
                      errorMessage: l10n.settingsAccountDisplayNameChangeFailed,
                    ),
                  ),
                  child: Text(l10n.commonSave),
                ),
              ],
            ),
            const SizedBox(height: 32),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.danger,
                side: BorderSide(color: colors.danger),
              ),
              onPressed: () => confirmLogout(context, client),
              icon: const Icon(Icons.logout),
              label: Text(l10n.settingsLogoutAction),
            ),
          ],
        );
      },
    );
  }
}

class SettingsSecuritySection extends ConsumerWidget {
  const SettingsSecuritySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final client = ref.watch(clientProvider);
    final infoAsync = ref.watch(cryptoSetupInfoProvider);
    final info = infoAsync.value;
    final s = info?.status;
    final label = switch (s) {
      CryptoSetupStatus.ready when info!.hasKeyBackup => (
        l10n.settingsSecurityReadyWithBackup,
        colors.accentBright,
        Icons.verified_user,
      ),
      CryptoSetupStatus.ready => (
        l10n.settingsSecurityReadyNoBackup,
        colors.accentBright,
        Icons.verified_user,
      ),
      CryptoSetupStatus.needsRestore => (
        l10n.settingsSecurityUnverified,
        colors.warning,
        Icons.gpp_maybe_outlined,
      ),
      CryptoSetupStatus.notInitialized => (
        l10n.settingsSecurityNotInitialized,
        colors.warning,
        Icons.gpp_maybe_outlined,
      ),
      CryptoSetupStatus.unavailable => (
        l10n.settingsSecurityUnavailable,
        colors.danger,
        Icons.error_outline,
      ),
      null => (
        l10n.settingsSecurityChecking,
        colors.textMuted,
        Icons.hourglass_empty,
      ),
    };
    final devices =
        client.userDeviceKeys[client.userID]?.deviceKeys.values.toList() ?? [];
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            Icon(label.$3, color: label.$2),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label.$1,
                style: TextStyle(color: label.$2, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (info != null &&
                s != CryptoSetupStatus.ready &&
                s != CryptoSetupStatus.unavailable)
              FilledButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => Dialog(
                    backgroundColor: Colors.transparent,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: BootstrapWizard(info: info, asPage: false),
                    ),
                  ),
                ),
                child: Text(l10n.settingsSecuritySetup),
              ),
            if (s == CryptoSetupStatus.ready)
              OutlinedButton(
                onPressed: () async {
                  try {
                    final ok = await startSelfVerification(context, client);
                    if (ok) ref.invalidate(cryptoSetupInfoProvider);
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text('$e')));
                    }
                  }
                },
                child: Text(l10n.settingsSecurityVerifyOtherDevice),
              ),
          ],
        ),
        const SizedBox(height: 28),
        Text(l10n.settingsSecurityOwnDevices, style: text.section),
        const SizedBox(height: 8),
        for (final d in devices)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              d.verified ? Icons.verified_user : Icons.devices_other,
              color: d.verified ? colors.accentBright : colors.textMuted,
            ),
            title: Text(
              d.deviceDisplayName ?? d.deviceId ?? '',
              style: const TextStyle(fontSize: 13.5),
            ),
            subtitle: Text(
              '${d.deviceId}${d.deviceId == client.deviceID ? l10n.settingsSecurityThisDevice : ''}',
              style: text.handle,
            ),
            trailing: d.verified || d.deviceId == client.deviceID
                ? null
                : TextButton(
                    onPressed: () => unawaited(
                      runUiAction(context, () async {
                        final v = await d.startVerification();
                        if (context.mounted) {
                          final ok = await showVerificationDialog(context, v);
                          if (ok) ref.invalidate(cryptoSetupInfoProvider);
                        }
                      }, errorMessage: l10n.settingsSecurityVerifyStartFailed),
                    ),
                    child: Text(l10n.settingsSecurityVerify),
                  ),
          ),
      ],
    );
  }
}
