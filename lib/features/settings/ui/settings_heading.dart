import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/theme/app_theme.dart';

/// The heading at the top of a settings section: its name and, when it
/// needs one, a short quiet line on what the section is for.
class SettingsHeading extends StatelessWidget {
  const SettingsHeading(this.title, {super.key, this.description});
  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(title).large().semiBold()),
        if (description != null) ...[const SizedBox(height: Space.xxs), Text(description!).small().muted()],
      ],
    ),
  );
}
