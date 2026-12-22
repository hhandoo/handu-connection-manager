import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../domain/entities/connection_settings.dart';
import '../../../shared/widgets/common.dart';
import 'profile_fields.dart';

/// One variable while it is edited.
class _EnvRow {
  _EnvRow(ConnectionEnvVar v, {this.saved = false})
    : id = v.id,
      name = TextEditingController(text: v.name),
      value = TextEditingController(text: v.secret ? '' : v.value),
      secret = v.secret,
      secretChosen = true;

  _EnvRow.blank()
    : id = ConnectionEnvVar.create('').id,
      name = TextEditingController(),
      value = TextEditingController(),
      saved = false;

  final String id;
  final TextEditingController name;
  final TextEditingController value;
  bool secret = false;

  /// Whether the secret flag was set by the user (or came saved), so typing
  /// a name no longer sets it.
  bool secretChosen = false;

  /// A secret whose value is in the credential store: an empty field keeps it.
  bool saved;

  void dispose() {
    value.clear();
    name.dispose();
    value.dispose();
  }
}

/// The variables of a connection or a group while its editor is open.
///
/// A secret's saved value is never loaded: its field starts empty and an
/// empty field keeps the saved value. [value] gives the list to hand to
/// `CredentialVault.saveEnvVars`, which stores new secret values and drops
/// them from what goes to the database.
class EnvVarsController extends ChangeNotifier {
  EnvVarsController(List<ConnectionEnvVar> initial) : _rows = [for (final v in initial) _EnvRow(v, saved: v.secret)];

  final List<_EnvRow> _rows;

  int get length => _rows.length;
  bool get isEmpty => _rows.isEmpty;

  void add() {
    _rows.add(_EnvRow.blank());
    notifyListeners();
  }

  void remove(int i) {
    _rows.removeAt(i).dispose();
    notifyListeners();
  }

  void setSecret(int i, bool secret) {
    final row = _rows[i];
    row
      ..secret = secret
      ..secretChosen = true;
    // A value saved as a secret is not shown in the clear: it is typed again.
    if (!secret) row.saved = false;
    notifyListeners();
  }

  void _nameChanged(int i) {
    final row = _rows[i];
    if (!row.secretChosen) row.secret = ConnectionEnvVar.looksSecret(row.name.text);
    notifyListeners();
  }

  /// The variables as entered. Rows with neither a name nor a value are
  /// left out.
  List<ConnectionEnvVar> get value => [
    for (final r in _rows)
      if (r.name.text.trim().isNotEmpty || r.value.text.isNotEmpty)
        ConnectionEnvVar(id: r.id, name: r.name.text.trim(), value: r.value.text, secret: r.secret),
  ];

  /// What is wrong with the variables, or empty. A new secret needs a value.
  List<String> validate() {
    final vars = value;
    final problems = ConnectionEnvVar.validateAll(vars);
    for (final r in _rows) {
      if (r.secret && !r.saved && r.value.text.isEmpty && r.name.text.trim().isNotEmpty) {
        problems.add('${r.name.text.trim()}: enter the secret value.');
      }
    }
    return problems;
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }
}

/// A table of environment variables: name, value and a secret toggle. Secret
/// values are masked, with a reveal button, and are stored in the OS
/// credential store, never in the database.
class EnvVarsEditor extends StatelessWidget {
  const EnvVarsEditor({super.key, required this.controller, this.problems = const []});

  final EnvVarsController controller;
  final List<String> problems;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final theme = Theme.of(context);
      const mono = TextStyle(fontFamily: monoFont, fontSize: 14);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < controller._rows.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Semantics(
                      label: 'Variable ${i + 1} name',
                      child: TextField(
                        key: ValueKey('env-name-$i'),
                        controller: controller._rows[i].name,
                        autocorrect: false,
                        enableSuggestions: false,
                        placeholder: const Text('Name'),
                        style: mono,
                        onChanged: (_) => controller._nameChanged(i),
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    flex: 3,
                    child: Semantics(
                      label: 'Variable ${i + 1} value',
                      child: TextField(
                        key: ValueKey('env-value-$i'),
                        controller: controller._rows[i].value,
                        obscureText: controller._rows[i].secret,
                        autocorrect: false,
                        enableSuggestions: false,
                        enableIMEPersonalizedLearning: false,
                        style: mono,
                        placeholder: Text(
                          controller._rows[i].secret && controller._rows[i].saved ? 'Saved (unchanged)' : 'Value',
                        ),
                        features: [if (controller._rows[i].secret) const InputFeature.passwordToggle()],
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  ProfileCheckbox(
                    label: 'Secret',
                    value: controller._rows[i].secret,
                    onChanged: (v) => controller.setSecret(i, v),
                  ),
                  IconAction(
                    icon: LucideIcons.trash2,
                    tooltip:
                        'Remove ${controller._rows[i].name.text.isEmpty ? 'variable' : controller._rows[i].name.text}',
                    onPressed: () => controller.remove(i),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              OutlineButton(
                size: ButtonSize.small,
                leading: const Icon(LucideIcons.plus, size: 14),
                onPressed: controller.length >= ConnectionEnvVar.maxCount ? null : controller.add,
                child: const Text('Add variable'),
              ),
            ],
          ),
          for (final p in problems)
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(p, style: TextStyle(color: StatusColors.text(StatusColors.error, theme.brightness))).xSmall(),
            ),
          const SizedBox(height: Space.xs),
          const Text(
            'Sent when a terminal opens. The server accepts only the names its AcceptEnv setting lists '
            '(often LANG and LC_*); a refused variable is reported in the terminal and the session still opens. '
            'Secret values are kept in the credential store and never exported in plain files.',
          ).xSmall().muted(),
        ],
      );
    },
  );
}
