import '../errors/app_exception.dart';

/// Validation of values that end up in remote commands, file paths or
/// network operations.
///
/// Each method returns `null` when the value is acceptable and otherwise a
/// short message for the user, so forms can show it. [Validators.ensure]
/// turns a message into an [AppException] for service code.
///
/// Validation narrows what reaches a command; quoting (`shell.dart`) makes it
/// safe. Services do both: validation catches mistakes early with a clear
/// message, quoting is what prevents injection.
abstract final class Validators {
  /// Throws a validation [AppException] when [error] is not null.
  static void ensure(String? error) {
    if (error != null) throw AppException(FailureKind.validation, error);
  }

  /// Linux allows process ids up to 2^22.
  static const maxPid = 4194304;

  static String? pid(String value) {
    final n = int.tryParse(value.trim());
    if (n == null || n < 1 || n > maxPid) return '"$value" is not a valid process id.';
    return null;
  }

  /// Signals offered by the process manager, by name without the SIG prefix.
  static const signals = ['TERM', 'KILL', 'HUP', 'INT', 'QUIT', 'STOP', 'CONT', 'USR1', 'USR2'];

  static String? signal(String value) =>
      signals.contains(value.toUpperCase()) ? null : '"$value" is not a supported signal.';

  static final _unit = RegExp(r'^[A-Za-z0-9:_.@\\-]+$');

  /// A systemd unit name such as `nginx.service` or `getty@tty1.service`.
  static String? unitName(String value) {
    if (value.isEmpty || value.length > 256 || value.startsWith('-') || !_unit.hasMatch(value)) {
      return '"$value" is not a valid systemd unit name.';
    }
    return null;
  }

  static final _containerName = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]*$');

  /// A Docker container, volume or network name or id.
  static String? dockerName(String value) {
    if (value.isEmpty || value.length > 255 || !_containerName.hasMatch(value)) {
      return '"$value" is not a valid Docker name or id.';
    }
    return null;
  }

  static final _imageRef = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._/:@+-]*$');

  /// A Docker image reference: `[registry[:port]/]name[:tag][@digest]`.
  static String? imageReference(String value) {
    if (value.isEmpty || value.length > 512 || !_imageRef.hasMatch(value) || value.contains('//')) {
      return '"$value" is not a valid image reference.';
    }
    return null;
  }

  static final _dns1123 = RegExp(r'^[a-z0-9]([-a-z0-9.]*[a-z0-9])?$');

  /// A Kubernetes object or namespace name (DNS-1123 subdomain).
  static String? kubernetesName(String value) {
    if (value.isEmpty || value.length > 253 || !_dns1123.hasMatch(value)) {
      return '"$value" is not a valid Kubernetes name.';
    }
    return null;
  }

  static final _envName = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

  /// An environment variable name.
  static String? environmentName(String value) =>
      _envName.hasMatch(value) ? null : '"$value" is not a valid environment variable name.';

  static final _userName = RegExp(r'^[A-Za-z0-9._][A-Za-z0-9._@-]*\$?$');

  /// A system user or group name.
  static String? systemUser(String value) {
    if (value.isEmpty || value.length > 64 || !_userName.hasMatch(value)) {
      return '"$value" is not a valid user name.';
    }
    return null;
  }

  static String? port(int value) => value >= 1 && value <= 65535 ? null : 'Ports range from 1 to 65535.';

  static final _label = RegExp(r'^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$');

  /// A host name (RFC 1123) or an IPv4 or IPv6 address, as typed by a user.
  static String? host(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Enter a host name or address.';
    if (v.length > 253) return 'The host name is too long.';
    if (isIpAddress(v)) return null;
    final name = v.endsWith('.') ? v.substring(0, v.length - 1) : v;
    // A name whose last label is numeric is a mistyped address (256.1.1.1).
    if (name.isEmpty || !name.split('.').every(_label.hasMatch) || RegExp(r'^\d+$').hasMatch(name.split('.').last)) {
      return '"$value" is not a valid host name or address.';
    }
    return null;
  }

  static final _sshLabel = RegExp(r'^[\p{L}\p{N}_]([\p{L}\p{N}_-]{0,61}[\p{L}\p{N}_])?$', unicode: true);

  /// A host to connect to over SSH: a host name, an IPv4 address or an IPv6
  /// address (without brackets). Laxer than [host], as people name their own
  /// machines: underscores and an all-digit last label are accepted. Never
  /// allows what a known_hosts or ssh_config pattern treats specially
  /// (`* ? ! , [ ]`), whitespace, or a leading `-`.
  static String? sshHost(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Enter a host name or address.';
    if (v.length > 253) return 'The host name is too long.';
    if (isIpAddress(v)) return null;
    final name = v.endsWith('.') ? v.substring(0, v.length - 1) : v;
    if (name.isEmpty || !name.split('.').every(_sshLabel.hasMatch)) {
      return '"$value" is not a valid host name or address.';
    }
    return null;
  }

  /// Whether [value] is an IPv4 or IPv6 literal (without brackets).
  static bool isIpAddress(String value) => _ipv4(value) || _ipv6(value);

  /// Whether a listening socket bound to [bindHost] accepts connections on
  /// every interface (`0.0.0.0`, `::`, `*` or an empty address), so other
  /// machines can reach it.
  static bool bindsAllInterfaces(String bindHost) {
    var h = bindHost.trim();
    if (h.startsWith('[') && h.endsWith(']')) h = h.substring(1, h.length - 1);
    if (h.isEmpty || h == '*' || h == '0.0.0.0') return true;
    return _ipv6(h) && h.split(':').every((g) => g.isEmpty || RegExp(r'^0+$').hasMatch(g));
  }

  /// Whether [bindHost] is a loopback address or `localhost`.
  static bool isLoopback(String bindHost) {
    var h = bindHost.trim().toLowerCase();
    if (h.startsWith('[') && h.endsWith(']')) h = h.substring(1, h.length - 1);
    if (h == 'localhost' || h == '::1') return true;
    return _ipv4(h) && h.startsWith('127.');
  }

  static bool _ipv4(String v) {
    final parts = v.split('.');
    if (parts.length != 4) return false;
    for (final p in parts) {
      if (p.isEmpty || p.length > 3 || !RegExp(r'^\d+$').hasMatch(p)) return false;
      if (p.length > 1 && p.startsWith('0')) return false;
      if (int.parse(p) > 255) return false;
    }
    return true;
  }

  static bool _ipv6(String v) {
    var s = v;
    final zone = s.indexOf('%');
    if (zone >= 0) {
      if (zone == s.length - 1) return false;
      s = s.substring(0, zone);
    }
    if (!s.contains(':')) return false;
    // An embedded IPv4 tail (::ffff:192.0.2.1) stands for two groups.
    final lastColon = s.lastIndexOf(':');
    final tail = s.substring(lastColon + 1);
    if (tail.contains('.')) {
      if (!_ipv4(tail)) return false;
      s = '${s.substring(0, lastColon + 1)}0:0';
    }
    final doubleColon = s.indexOf('::');
    if (doubleColon >= 0 && doubleColon != s.lastIndexOf('::')) return false;
    final hex = RegExp(r'^[0-9A-Fa-f]{1,4}$');
    List<String> groups(String part) => part.isEmpty ? const [] : part.split(':');
    if (doubleColon >= 0) {
      final head = groups(s.substring(0, doubleColon));
      final rest = groups(s.substring(doubleColon + 2));
      if (!head.every(hex.hasMatch) || !rest.every(hex.hasMatch)) return false;
      return head.length + rest.length <= 7;
    }
    final all = groups(s);
    return all.length == 8 && all.every(hex.hasMatch);
  }

  /// An argument that must not be mistaken for an option by the program
  /// receiving it.
  static String? notAnOption(String value) => value.startsWith('-') ? '"$value" cannot start with "-".' : null;

  /// A path to be used on a remote POSIX system: absolute, no NUL, no
  /// newline (some tools split output on newlines).
  static String? remotePath(String value) {
    if (value.isEmpty || !value.startsWith('/')) return 'Use an absolute path starting with "/".';
    if (value.contains('\u0000') || value.contains('\n')) return 'The path contains characters that are not allowed.';
    if (value.length > 4096) return 'The path is too long.';
    return null;
  }
}
