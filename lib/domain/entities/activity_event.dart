import 'package:collection/collection.dart';

/// What part of the application an activity event comes from.
enum ActivityCategory {
  connection('Connections'),
  authentication('Authentication'),
  security('Security'),
  transfer('File transfers'),
  tunnel('Port forwarding'),
  command('Commands'),
  service('Services'),
  container('Containers'),
  database('Databases'),
  automation('Automation'),
  credential('Credentials and keys'),
  configuration('Configuration'),
  job('Jobs'),
  system('Application');

  const ActivityCategory(this.label);
  final String label;

  static ActivityCategory parse(String? v) =>
      ActivityCategory.values.firstWhereOrNull((e) => e.name == v) ?? ActivityCategory.system;
}

/// How an activity ended.
enum ActivityOutcome {
  success('Succeeded'),
  failure('Failed'),
  cancelled('Cancelled'),
  info('Information');

  const ActivityOutcome(this.label);
  final String label;

  static ActivityOutcome parse(String? v) =>
      ActivityOutcome.values.firstWhereOrNull((e) => e.name == v) ?? ActivityOutcome.info;
}

/// One entry of the local activity history.
///
/// [summary] and [details] are redacted before they are stored
/// (`ActivityRecorder`); they never hold passwords, keys or tokens.
class ActivityEvent {
  const ActivityEvent({
    this.id,
    required this.at,
    required this.category,
    required this.action,
    required this.outcome,
    required this.summary,
    this.connectionId,
    this.target = '',
    this.details = const {},
    this.duration,
    this.jobId,
  });

  /// Assigned by the database; null before the event is stored.
  final int? id;
  final DateTime at;
  final ActivityCategory category;

  /// A stable identifier of what happened, such as `connect` or
  /// `host_key_trusted`, for filtering and export.
  final String action;
  final ActivityOutcome outcome;

  /// One line for the list.
  final String summary;
  final String? connectionId;

  /// What the action applied to: `deploy@web-1:22`, a path, a rule.
  final String target;
  final Map<String, String> details;
  final Duration? duration;
  final String? jobId;
}

/// Which events to show.
class ActivityFilter {
  const ActivityFilter({
    this.text = '',
    this.categories = const {},
    this.outcomes = const {},
    this.connectionId,
    this.from,
    this.to,
    this.limit = 500,
  });

  /// Matched against summary, target and action, case-insensitively.
  final String text;

  /// Empty means every category.
  final Set<ActivityCategory> categories;

  /// Empty means every outcome.
  final Set<ActivityOutcome> outcomes;
  final String? connectionId;
  final DateTime? from;
  final DateTime? to;
  final int limit;

  bool get isEmpty =>
      text.trim().isEmpty &&
      categories.isEmpty &&
      outcomes.isEmpty &&
      connectionId == null &&
      from == null &&
      to == null;

  ActivityFilter copyWith({
    String? text,
    Set<ActivityCategory>? categories,
    Set<ActivityOutcome>? outcomes,
    String? Function()? connectionId,
    DateTime? Function()? from,
    DateTime? Function()? to,
    int? limit,
  }) => ActivityFilter(
    text: text ?? this.text,
    categories: categories ?? this.categories,
    outcomes: outcomes ?? this.outcomes,
    connectionId: connectionId != null ? connectionId() : this.connectionId,
    from: from != null ? from() : this.from,
    to: to != null ? to() : this.to,
    limit: limit ?? this.limit,
  );

  @override
  bool operator ==(Object other) =>
      other is ActivityFilter &&
      other.text == text &&
      const SetEquality<ActivityCategory>().equals(other.categories, categories) &&
      const SetEquality<ActivityOutcome>().equals(other.outcomes, outcomes) &&
      other.connectionId == connectionId &&
      other.from == from &&
      other.to == to &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(
    text,
    const SetEquality<ActivityCategory>().hash(categories),
    const SetEquality<ActivityOutcome>().hash(outcomes),
    connectionId,
    from,
    to,
    limit,
  );
}
