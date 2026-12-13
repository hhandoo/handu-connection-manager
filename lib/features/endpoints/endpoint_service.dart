import '../../core/errors/app_exception.dart';
import '../../core/utilities/cancellation.dart';
import '../../domain/entities/entities.dart';
import '../../domain/interfaces/repositories.dart';
import '../../domain/protocols/check_result.dart';
import '../../domain/protocols/protocol.dart';
import '../activity/activity_recorder.dart';
import '../protocols/http_check.dart';

/// Saves, checks and trusts endpoints, and records what was done in the
/// activity history.
class EndpointService {
  EndpointService({required this.repository, required this.http, this.activity, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final EndpointRepository repository;
  final HttpCheck http;
  final ActivityRecorder? activity;
  final DateTime Function() _now;

  /// Problems that keep [endpoint] from being saved; empty when it can be.
  static List<String> validate(Endpoint endpoint) {
    final descriptor = endpoint.descriptor;
    return [
      if (endpoint.name.trim().isEmpty) 'Enter a name.',
      if (endpoint.name.length > 200) 'The name is too long (200 characters at most).',
      if (descriptor == null || descriptor.store != ProtocolStore.endpoints) 'Unknown protocol "${endpoint.protocol}".',
      if (endpoint.host.trim().isEmpty) 'Enter the address.',
    ];
  }

  Future<Endpoint> save(Endpoint endpoint) async {
    final problems = validate(endpoint);
    if (problems.isNotEmpty) throw AppException(FailureKind.validation, problems.join(' '));
    final existing = await repository.getById(endpoint.id);
    final saved = endpoint.copyWith(name: endpoint.name.trim(), updatedAt: _now());
    await repository.upsert(saved);
    await activity?.record(
      ActivityCategory.configuration,
      existing == null ? 'endpoint_added' : 'endpoint_updated',
      outcome: ActivityOutcome.success,
      summary: '${existing == null ? 'Added' : 'Updated'} the endpoint "${saved.name}"',
      target: _address(saved),
    );
    return saved;
  }

  Future<void> delete(Endpoint endpoint) async {
    await repository.delete(endpoint.id);
    await activity?.record(
      ActivityCategory.configuration,
      'endpoint_deleted',
      outcome: ActivityOutcome.success,
      summary: 'Deleted the endpoint "${endpoint.name}"',
      target: _address(endpoint),
    );
  }

  Future<CheckResult> check(Endpoint endpoint, {CancellationToken? cancel}) async {
    if (!endpoint.isHttp) {
      throw AppException(
        FailureKind.unsupported,
        '${endpoint.descriptor?.label ?? endpoint.protocol} cannot be checked.',
      );
    }
    final result = await http.run(endpoint.uri, pinned: endpoint.http.pinnedCertificate, cancel: cancel);
    await repository.markUsed(endpoint.id, _now());
    await activity?.record(
      ActivityCategory.connection,
      'endpoint_check',
      outcome: switch (result.outcome) {
        _ when result.failure?.kind == FailureKind.cancelled => ActivityOutcome.cancelled,
        CheckOutcome.ok => ActivityOutcome.success,
        CheckOutcome.warning => ActivityOutcome.info,
        CheckOutcome.failed => ActivityOutcome.failure,
      },
      summary: 'Checked "${endpoint.name}": ${result.summary}',
      target: result.target,
      duration: result.latency,
      details: {
        'status': ?result.statusCode,
        if (result.certificate != null) 'certificate': result.certificate!.trust.label,
        if (result.notes.isNotEmpty) 'notes': result.notes.join(' '),
      },
    );
    return result;
  }

  /// Trusts [certificate] for [endpoint] from now on, replacing any
  /// certificate trusted before. Only for a certificate the user has seen
  /// and confirmed.
  Future<Endpoint> trust(Endpoint endpoint, CertificateInfo certificate) async {
    final previous = endpoint.http.pinnedCertificate;
    final updated = endpoint.copyWith(
      options: {
        ...endpoint.options,
        ...endpoint.http.copyWith(pinnedCertificate: () => certificate.sha256).toJson(),
      },
      updatedAt: _now(),
    );
    await repository.upsert(updated);
    await activity?.record(
      ActivityCategory.security,
      previous == null ? 'certificate_trusted' : 'certificate_replaced',
      outcome: ActivityOutcome.success,
      summary: previous == null
          ? 'Trusted the certificate of "${endpoint.name}"'
          : 'Trusted a new certificate for "${endpoint.name}"',
      target: _address(endpoint),
      details: {
        'fingerprint': certificate.fingerprint,
        'subject': certificate.subject,
        'issuer': certificate.issuer,
        if (previous != null) 'replaced': CertificateInfo.formatFingerprint(previous),
      },
    );
    return updated;
  }

  /// Stops trusting the certificate pinned for [endpoint].
  Future<Endpoint> forgetTrust(Endpoint endpoint) async {
    final previous = endpoint.http.pinnedCertificate;
    if (previous == null) return endpoint;
    final options = {...endpoint.options}..remove('pinnedCertificate');
    final updated = endpoint.copyWith(options: options, updatedAt: _now());
    await repository.upsert(updated);
    await activity?.record(
      ActivityCategory.security,
      'certificate_trust_removed',
      outcome: ActivityOutcome.success,
      summary: 'Stopped trusting the certificate of "${endpoint.name}"',
      target: _address(endpoint),
      details: {'fingerprint': CertificateInfo.formatFingerprint(previous)},
    );
    return updated;
  }

  Future<void> markOpened(Endpoint endpoint) => repository.markUsed(endpoint.id, _now());

  static String _address(Endpoint e) => e.isHttp ? e.uri.toString() : '${e.host}:${e.effectivePort}';
}
