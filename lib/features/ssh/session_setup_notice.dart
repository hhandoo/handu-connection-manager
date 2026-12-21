/// What a server refused while a terminal was being set up.
enum SessionNoticeKind {
  /// An environment variable (the server's AcceptEnv did not list it).
  environment,

  /// Agent forwarding (AllowAgentForwarding no, or no agent here).
  agentForwarding,

  /// Agent forwarding was asked for, but this computer has no agent.
  agentUnavailable,

  /// The terminal (PermitTTY no).
  terminal,

  /// X11 forwarding.
  x11,

  /// Something else, or a refusal whose wording was not recognised.
  other,
}

/// A refused session option, shown as a banner over the terminal. The
/// session itself carries on, as `ssh(1)` does.
///
/// [subject] (a variable name) is kept in memory for the banner only: it is
/// never written to a log.
class SessionSetupNotice {
  const SessionSetupNotice(this.kind, {this.subject});

  final SessionNoticeKind kind;

  /// The refused environment variable's name, when known.
  final String? subject;

  String get message => switch (kind) {
    SessionNoticeKind.environment =>
      subject == null
          ? 'The server refused an environment variable (it is not in the server\'s AcceptEnv).'
          : 'The server refused the environment variable $subject (it is not in the server\'s AcceptEnv).',
    SessionNoticeKind.agentForwarding => 'The server refused agent forwarding (AllowAgentForwarding).',
    SessionNoticeKind.agentUnavailable => 'Agent forwarding is on, but no SSH agent is running on this computer.',
    SessionNoticeKind.terminal => 'The server refused a terminal (PermitTTY).',
    SessionNoticeKind.x11 => 'The server refused X11 forwarding.',
    SessionNoticeKind.other => 'Some session options were refused by the server.',
  };

  /// Reads a debug message from the SSH library.
  ///
  /// dartssh2 reports a refused, pipelined session request as
  /// `SSHClient._setUpSession: the server refused to <what>, continuing`.
  /// That wording is not an API: anything that still reads as a refusal of
  /// a session request but does not match gives a generic notice, and every
  /// other message gives null. Update the patterns (and the guard test) when
  /// dartssh2 changes the text.
  static SessionSetupNotice? parse(String debug) {
    final lower = debug.toLowerCase();
    if (!lower.contains('refused')) return null;
    if (!(lower.contains('setupsession') || lower.contains('session') || lower.contains('channel request'))) {
      return null;
    }
    final match = _refusal.firstMatch(debug);
    if (match == null) return const SessionSetupNotice(SessionNoticeKind.other);
    final what = match.group(1)!.trim();
    final env = _environment.firstMatch(what);
    if (env != null) {
      final name = env.group(1)!.trim();
      // Only a plausible variable name is shown; anything else is generic.
      return SessionSetupNotice(SessionNoticeKind.environment, subject: _name.hasMatch(name) ? name : null);
    }
    final w = what.toLowerCase();
    if (w.contains('agent')) return const SessionSetupNotice(SessionNoticeKind.agentForwarding);
    if (w.contains('pty')) return const SessionSetupNotice(SessionNoticeKind.terminal);
    if (w.contains('x11')) return const SessionSetupNotice(SessionNoticeKind.x11);
    return const SessionSetupNotice(SessionNoticeKind.other);
  }

  static final _refusal = RegExp(r'refused to (.+?)(?:,\s*continuing)?\s*$', caseSensitive: false);
  static final _environment = RegExp(r'environment variable:?\s*(\S+)', caseSensitive: false);
  static final _name = RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$');

  @override
  bool operator ==(Object other) => other is SessionSetupNotice && other.kind == kind && other.subject == subject;

  @override
  int get hashCode => Object.hash(kind, subject);

  @override
  String toString() => 'SessionSetupNotice(${kind.name})';
}
