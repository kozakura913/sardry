// タイムラインの日付区切り。

import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'message_grouping.dart';

class DateSeparator extends StatelessWidget {
  const DateSeparator({super.key, required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Row(
      children: [
        const Expanded(child: Divider()),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          decoration: BoxDecoration(
            color: MvColors.cardRaised,
            borderRadius: MvRadius.brPill,
            border: Border.all(color: MvColors.border),
          ),
          child: Text(
            formatDateSeparator(date, context.l10n),
            style: MvText.dim,
          ),
        ),
        const Expanded(child: Divider()),
      ],
    ),
  );
}
