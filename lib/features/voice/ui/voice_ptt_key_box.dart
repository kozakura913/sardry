// 音声設定のプッシュトゥトークキー設定ボックス。

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../ptt_service.dart';

class VoicePttKeyBox extends StatefulWidget {
  const VoicePttKeyBox({
    super.key,
    required this.keyName,
    required this.onChanged,
  });
  final String keyName;
  final ValueChanged<String> onChanged;

  @override
  State<VoicePttKeyBox> createState() => _VoicePttKeyBoxState();
}

class _VoicePttKeyBoxState extends State<VoicePttKeyBox> {
  bool _recording = false;
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final note = Platform.isAndroid
        ? context.l10n.voicePttAndroidNote
        : isWayland
        ? context.l10n.voicePttWaylandNote
        : context.l10n.voicePttGlobalNote;
    return MvCard(
      shadow: false,
      color: MvColors.cardRaised,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Focus(
        focusNode: _focus,
        onKeyEvent: (node, e) {
          if (!_recording || e is! KeyDownEvent) return KeyEventResult.ignored;
          widget.onChanged(PttKeys.nameOf(e.physicalKey));
          setState(() => _recording = false);
          return KeyEventResult.handled;
        },
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text(
              context.l10n.voicePttShortcut,
              style: const TextStyle(fontSize: 13),
            ),
            InkWell(
              borderRadius: MvRadius.brPill,
              onTap: () {
                setState(() => _recording = true);
                _focus.requestFocus();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: MvColors.accentSurface,
                  borderRadius: MvRadius.brPill,
                  border: Border.all(
                    color: _recording
                        ? MvColors.warning
                        : MvColors.accentBright,
                  ),
                ),
                child: Text(
                  _recording
                      ? context.l10n.voicePttPressKey
                      : PttKeys.label(widget.keyName),
                  style: MvText.code.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Text(
              note,
              style: const TextStyle(fontSize: 11, color: MvColors.warning),
            ),
          ],
        ),
      ),
    );
  }
}
