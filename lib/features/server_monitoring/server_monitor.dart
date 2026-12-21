import 'dart:async';

import 'package:logging/logging.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utilities/cancellation.dart';
import '../../domain/entities/entities.dart';
import '../../domain/interfaces/repositories.dart';
import '../../domain/protocols/reconnect_policy.dart';
import '../../domain/services/execution_gate.dart';
import '../../domain/services/linux_probe.dart';
import '../../domain/services/server_readings.dart';
import '../remote/remote_access.dart';
import 'metrics_collector.dart';

final _log = Logger('monitor');

/// A collector for one saved server, and how to let go of it.
class MonitorLink {
  MonitorLink(this.collector, this._release);

  final MetricsCollector collector;
  final Future<void> Function() _release;

  Future<void> release() => _release();
}

/// Opens a [MetricsCollector] for a saved server.
abstract interface class MonitorSource {
  Future<MonitorLink> open(ConnectionProfile profile);
}

/// Over SSH: a lease on the server's connection, shared with terminals and
/// other pages, and the read-only probe scripts on it.
class SshMonitorSource implements MonitorSource {
  SshMonitorSource({required this.access, required this.loadProfile});

  final RemoteAccess access;

  /// The server as it is used now, group settings applied; null once deleted.
  final Future<ConnectionProfile?> Function(String id) loadProfile;

  @override
  Future<MonitorLink> open(ConnectionProfile profile) async {
    final lease = await access.lease(profile);
    final collector = ShellMetricsCollector(
      runner: lease.runner,
      server: profile.name,
      // As saved at each poll, with its group's policy when it takes that.
      // A server deleted meanwhile runs nothing.
      policy: () async => (await loadProfile(profile.id))?.executionPolicy ?? ExecutionPolicy.off,
    );
    return MonitorLink(collector, lease.release);
  }
}

enum MonitorPhase {
  /// Not started yet.
  idle,

  /// Connecting, or reading what the server is.
  connecting,

  /// Polling.
  live,

  /// Stopped by the user, or while the app is hidden; it goes on from here.
  paused,

  /// The last attempt failed. [MonitorState.retryAt] says when the next one
  /// is; without it, the monitor waits for [ServerMonitor.retry].
  failed,

  /// Commands from the app are off for this server, so it is not polled.
  notAllowed,

  /// Not a Linux server.
  unsupported,
}

/// What a [ServerMonitor] knows about its server.
class MonitorState {
  const MonitorState({
    this.phase = MonitorPhase.idle,
    this.profile,
    this.facts,
    this.latest,
    this.recent = const [],
    this.error,
    this.retryAt,
    this.samplesWritten = 0,
  });

  final MonitorPhase phase;

  /// The saved connection, once loaded.
  final ConnectionProfile? profile;
  final HostFacts? facts;

  /// The newest reading. It stays while paused and after a failure, so the
  /// page keeps showing the last figures it had.
  final ServerReading? latest;

  /// The readings of the live window, oldest first, without process lists.
  final List<ServerReading> recent;
  final AppException? error;
  final DateTime? retryAt;

  /// History samples this monitor has saved; a history view reloads when it
  /// changes.
  final int samplesWritten;

  /// Polling ended, and only [ServerMonitor.retry] starts it again.
  bool get stopped =>
      phase == MonitorPhase.notAllowed ||
      phase == MonitorPhase.unsupported ||
      (phase == MonitorPhase.failed && retryAt == null);
}

/// Polls one saved server while something on screen shows it.
///
/// One poll at a time, every [interval] from the start of the last; the
/// process list only while [processes] is set. Nothing runs before [start],
/// while paused or hidden, or after [dispose]. A server whose policy is Off
/// is not even connected to. A dropped connection or a timeout is tried
/// again after a growing wait (up to a minute); a refused login, a rejected
/// host key or a cancelled prompt waits for [retry].
///
/// The live window keeps [window] of readings. History gets one sample a
/// minute: CPU and network averaged over the minute's polls, the rest as
/// last read. So history covers the times the monitor was open.
class ServerMonitor {
  ServerMonitor({
    required this.connectionId,
    required this.loadProfile,
    required this.source,
    required this.history,
    Duration interval = const Duration(seconds: 5),
    this.window = const Duration(minutes: 15),
    this.reconnect = const ReconnectPolicy(
      maxAttempts: 1 << 20,
      initialDelay: Duration(seconds: 5),
      maxDelay: Duration(minutes: 1),
    ),
    DateTime Function()? clock,
  }) : _interval = _atLeast(interval),
       _clock = clock ?? DateTime.now;

  final String connectionId;
  final Future<ConnectionProfile?> Function() loadProfile;
  final MonitorSource source;
  final MetricRepository history;
  final Duration window;
  final ReconnectPolicy reconnect;
  final DateTime Function() _clock;

  static const shortestInterval = Duration(seconds: 2);

  /// The least time between the end of one poll and the start of the next,
  /// when a poll takes longer than the interval.
  static const _gap = Duration(milliseconds: 500);

  /// Any valid value: the script is only judged, never run.
  static const _judgedNonce = 'policycheck';

  final _changes = StreamController<MonitorState>.broadcast();
  MonitorState _state = const MonitorState();
  Duration _interval;
  bool _started = false;
  bool _paused = false;
  bool _hidden = false;
  bool _disposed = false;
  bool _processes = false;
  bool _busy = false;
  Timer? _timer;
  CancellationToken? _cancel;
  MonitorLink? _link;
  ConnectionProfile? _profile;
  HostFacts? _facts;
  ProbeSnapshot? _previous;
  DateTime? _lastStart;
  int _failures = 0;
  int _written = 0;
  final _recent = <ServerReading>[];
  _Minute? _minute;

  MonitorState get state => _state;

  /// Every change of [state].
  Stream<MonitorState> get changes => _changes.stream;

  Duration get interval => _interval;

  set interval(Duration value) {
    final v = _atLeast(value);
    if (v == _interval) return;
    _interval = v;
    if (_timer != null && _state.phase == MonitorPhase.live) _scheduleNext();
  }

  /// Whether polls read the process list.
  bool get processes => _processes;

  set processes(bool value) {
    if (value == _processes) return;
    _processes = value;
    // Show the list now rather than at the next poll.
    if (value && _timer != null && _state.phase == MonitorPhase.live) _schedule(Duration.zero);
  }

  bool get paused => _paused;

  bool get _shouldRun => _started && !_paused && !_hidden && !_disposed;

  void start() {
    if (_started || _disposed) return;
    _started = true;
    _schedule(Duration.zero);
  }

  /// Stops polling until [resume]. The connection stays open, so going on
  /// does not ask for a password again.
  void pause() {
    if (_paused || _disposed) return;
    _paused = true;
    unawaited(_halt());
  }

  void resume() {
    if (!_paused || _disposed) return;
    _paused = false;
    _goOn();
  }

  /// The app was hidden (another app in front, the screen locked) or shown
  /// again.
  set hidden(bool value) {
    if (value == _hidden || _disposed) return;
    _hidden = value;
    if (value) {
      unawaited(_halt());
    } else {
      _goOn();
    }
  }

  /// Tries now: after a failure, or after the server's policy was changed.
  /// It also ends a [pause].
  void retry() {
    if (_disposed) return;
    _failures = 0;
    _paused = false;
    if (_state.phase == MonitorPhase.unsupported) _facts = null;
    if (_shouldRun) {
      _emit(_with(phase: _link == null ? MonitorPhase.connecting : MonitorPhase.live));
      _schedule(Duration.zero);
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _cancel?.cancel();
    await _flush();
    await _dropLink();
    await _changes.close();
  }

  // ------------------------------------------------------------ polling

  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(_poll()));
  }

  void _scheduleNext() {
    final due = (_lastStart ?? _clock()).add(_interval).difference(_clock());
    _schedule(due < _gap ? _gap : due);
  }

  Future<void> _halt() async {
    _timer?.cancel();
    _timer = null;
    // Before the save below, so that going on meanwhile sees the pause.
    if (const {MonitorPhase.live, MonitorPhase.connecting, MonitorPhase.failed}.contains(_state.phase) &&
        !_state.stopped) {
      _emit(_with(phase: MonitorPhase.paused, retryAt: null));
    }
    await _flush();
  }

  void _goOn() {
    if (!_shouldRun || _state.stopped) return;
    if (_state.phase == MonitorPhase.paused || _state.phase == MonitorPhase.idle) {
      _emit(_with(phase: _link == null ? MonitorPhase.connecting : MonitorPhase.live));
    }
    if (!_busy) _schedule(Duration.zero);
  }

  Future<void> _poll() async {
    _timer = null;
    if (!_shouldRun || _busy) return;
    _busy = true;
    final cancel = _cancel = CancellationToken();
    _lastStart = _clock();
    try {
      final link = await _connect();
      if (link == null || _disposed) return;
      final facts = _facts ?? await _readFacts(link, cancel);
      final sections = {
        ProbeSection.cpu,
        ProbeSection.memory,
        ProbeSection.load,
        ProbeSection.network,
        ProbeSection.filesystems,
        ProbeSection.temperatures,
        if (_processes) ProbeSection.processes,
      };
      final snapshot = await link.collector.snapshot(sections, cancel: cancel);
      if (_disposed) return;
      final reading = ServerReadings.between(_previous, snapshot, facts);
      _previous = snapshot;
      _failures = 0;
      _remember(reading);
      await _record(reading);
      if (_disposed) return;
      _emit(
        MonitorState(
          phase: _shouldRun ? MonitorPhase.live : MonitorPhase.paused,
          profile: _profile,
          facts: facts,
          latest: reading,
          recent: List.unmodifiable(_recent),
          samplesWritten: _written,
        ),
      );
    } on Object catch (e, st) {
      if (!_disposed && !cancel.isCancelled) await _failed(AppException.from(e, action: 'Monitoring'), st);
    } finally {
      _busy = false;
      if (identical(_cancel, cancel)) _cancel = null;
    }
    if (_shouldRun && _timer == null && !_state.stopped && _state.phase != MonitorPhase.failed) _scheduleNext();
  }

  /// The open link, or a new one; null when the server's policy refuses.
  Future<MonitorLink?> _connect() async {
    if (_link case final link?) return link;
    final profile = await loadProfile();
    if (profile == null) {
      throw AppException(FailureKind.notFound, 'This server is no longer saved.');
    }
    _profile = profile;
    final decision = ExecutionGate.decide(
      policy: profile.executionPolicy,
      command: LinuxProbe.factsScript(_judgedNonce),
      server: profile.name,
    );
    if (decision case ExecutionRefused(:final reason)) {
      await _stop(MonitorPhase.notAllowed, AppException(FailureKind.notAllowed, reason));
      return null;
    }
    if (_state.phase != MonitorPhase.connecting) _emit(_with(phase: MonitorPhase.connecting));
    final link = await source.open(profile);
    if (_disposed) {
      await link.release();
      return null;
    }
    return _link = link;
  }

  /// Read once per monitor. Kept even when the server is not supported, so
  /// the page can say what it is; [retry] reads them again.
  Future<HostFacts> _readFacts(MonitorLink link, CancellationToken cancel) async {
    final facts = _facts = await link.collector.facts(cancel: cancel);
    ensureSupported(facts, _profile?.name ?? 'The server');
    return facts;
  }

  Future<void> _failed(AppException e, StackTrace st) async {
    switch (e.kind) {
      case FailureKind.notAllowed:
        await _stop(MonitorPhase.notAllowed, e);
        return;
      case FailureKind.unsupported:
        await _stop(MonitorPhase.unsupported, e);
        return;
      default:
        break;
    }
    _log.info('Monitoring ${_profile?.name ?? connectionId} failed: ${e.message}');
    // The connection may be gone: the next attempt opens one, and rates
    // start again from a fresh snapshot.
    await _dropLink();
    _previous = null;
    _failures++;
    final delay = reconnect.delayBefore(_failures, failure: e);
    _emit(_with(phase: MonitorPhase.failed, error: e, retryAt: delay == null ? null : _clock().add(delay)));
    if (delay != null && _shouldRun) _schedule(delay);
  }

  Future<void> _stop(MonitorPhase phase, AppException e) async {
    _timer?.cancel();
    _timer = null;
    await _flush();
    await _dropLink();
    _previous = null;
    _emit(_with(phase: phase, error: e, retryAt: null));
  }

  Future<void> _dropLink() async {
    final link = _link;
    _link = null;
    if (link == null) return;
    try {
      await link.release();
    } on Object catch (e) {
      _log.fine('Releasing the monitoring connection failed: $e');
    }
  }

  void _remember(ServerReading reading) {
    _recent.add(reading.withoutProcesses());
    final cutoff = reading.at.subtract(window);
    var drop = 0;
    while (drop < _recent.length && _recent[drop].at.isBefore(cutoff)) {
      drop++;
    }
    if (drop > 0) _recent.removeRange(0, drop);
  }

  // ------------------------------------------------------------ history

  Future<void> _record(ServerReading reading) async {
    // Minutes since the epoch: the same in every time zone, and across a
    // change of clocks.
    final minute = reading.at.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute;
    final current = _minute;
    if (current == null || current.start == minute) {
      (_minute ??= _Minute(minute)).add(reading);
      return;
    }
    // The new minute starts before the old one is saved, so a pause or a
    // dispose meanwhile saves it too.
    _minute = _Minute(minute)..add(reading);
    await _save(current);
  }

  Future<void> _flush() async {
    final m = _minute;
    _minute = null;
    if (m != null) await _save(m);
  }

  Future<void> _save(_Minute m) async {
    try {
      await history.add(m.toSample(connectionId));
      _written++;
    } on Object catch (e, st) {
      _log.warning('A monitoring sample could not be saved', e, st);
    }
  }

  // ------------------------------------------------------------ state

  void _emit(MonitorState s) {
    _state = s;
    if (!_changes.isClosed) _changes.add(s);
  }

  /// The current state with another [phase]; [error] and [retryAt] are
  /// replaced, not kept.
  MonitorState _with({required MonitorPhase phase, AppException? error, DateTime? retryAt}) => MonitorState(
    phase: phase,
    profile: _profile ?? _state.profile,
    facts: _facts ?? _state.facts,
    latest: _state.latest,
    recent: _state.recent,
    error: error,
    retryAt: retryAt,
    samplesWritten: _written,
  );

  static Duration _atLeast(Duration d) => d < shortestInterval ? shortestInterval : d;
}

/// One minute of readings, saved as one history sample.
class _Minute {
  _Minute(this.start);

  /// Minutes since the epoch.
  final int start;
  final _cpu = _Mean();
  final _steal = _Mean();
  final _ioWait = _Mean();
  final _rx = _Mean();
  final _tx = _Mean();
  late ServerReading _last;

  void add(ServerReading r) {
    _cpu.add(r.cpuPercent);
    _steal.add(r.stealPercent);
    _ioWait.add(r.ioWaitPercent);
    _rx.add(r.rxPerSecond);
    _tx.add(r.txPerSecond);
    _last = r;
  }

  MetricSample toSample(String connectionId) {
    final s = _last.snapshot;
    final memory = s.memory;
    final disks = [
      for (final f in s.filesystems)
        if (!f.isPseudo) {'mount': f.mountPoint, 'used': f.usedBytes, 'size': f.sizeBytes},
    ];
    double? hottest;
    for (final t in s.temperatures) {
      if (hottest == null || t.celsius > hottest) hottest = t.celsius;
    }
    return MetricSample(
      connectionId: connectionId,
      at: s.at,
      cpuPercent: _cpu.value,
      memoryUsed: memory?.used,
      memoryTotal: memory?.total,
      swapUsed: memory?.swapUsed,
      swapTotal: memory?.swapTotal,
      load1: s.load?.one,
      load5: s.load?.five,
      load15: s.load?.fifteen,
      networkRx: _rx.value,
      networkTx: _tx.value,
      extra: {
        'stealPercent': ?_steal.value,
        'ioWaitPercent': ?_ioWait.value,
        if (disks.isNotEmpty) 'filesystems': disks.take(32).toList(),
        'temperatureMax': ?hottest,
        if (s.uptime case final u?) 'uptimeSeconds': u.inSeconds,
      },
    );
  }
}

class _Mean {
  double _sum = 0;
  int _count = 0;

  void add(double? v) {
    if (v == null || !v.isFinite) return;
    _sum += v;
    _count++;
  }

  double? get value => _count == 0 ? null : _sum / _count;
}
