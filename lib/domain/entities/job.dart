/// The states a background job was stored with in the `jobs` table.
///
/// The job engine was removed after 0.3.0 (ARCHITECTURE_EVOLUTION.md →
/// Background jobs). Its tables stay so no saved data is dropped, and
/// retention still needs to know which stored jobs are finished.
enum JobState {
  queued,
  running,
  completed,
  failed,
  cancelled,

  /// The app closed or crashed while the job ran. Whether the work finished
  /// is not known.
  interrupted;

  bool get isFinished => this != queued && this != running;
}
