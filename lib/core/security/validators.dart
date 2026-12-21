/// Validation of host names, addresses and ports that end up in connections,
/// configuration files or network operations.
///
/// Each method returns `null` when the value is acceptable and otherwise a
/// short message for the user, so forms can show it.
///
/// Validation narrows what reaches a command; quoting (`shell.dart`) makes it
/// safe. Services do both: validation catches mistakes early with a clear
/// message, quoting is what prevents injection.
abstract final class Validators {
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

  static final _cloudProfile = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.@+-]{0,127}$');

  /// The name of a cloud CLI profile, context or subscription (`aws
  /// --profile`, `doctl --context`, `az --subscription`). It is passed as
  /// one argument, never through a shell; the rule keeps it from looking
  /// like an option (a leading `-`) or carrying spaces and control
  /// characters.
  static String? cloudProfileName(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Enter a profile name.';
    if (!_cloudProfile.hasMatch(v)) {
      return 'Use letters, digits and . _ - @ +, starting with a letter or digit (at most 128 characters).';
    }
    return null;
  }

  static final _awsRegion = RegExp(r'^[a-z]{2}(-[a-z]+){1,2}-\d{1,2}$');

  /// An AWS region code such as `eu-west-1` or `us-gov-west-1`.
  static String? awsRegion(String value) =>
      _awsRegion.hasMatch(value.trim()) ? null : '"$value" is not an AWS region code such as eu-west-1.';

  /// What is wrong with the path of an SSH certificate file, or null. The
  /// file is read at every connection, so the path must name one local file:
  /// a full path from `/`, or from a drive letter on Windows ([windows]).
  /// Network shares (`\\server\share`, `//server`), device paths
  /// (`\\?\`, `\\.\`), alternate data streams (`a.pub:x`), names ending in
  /// a dot or space (Windows drops them) and control characters are refused:
  /// reading a share on Windows sends the user's login to that server.
  static String? certificatePath(String path, {required bool windows}) {
    if (path.isEmpty || path.length > 4096) return 'Enter the full path of the certificate file.';
    if (path.contains(RegExp(r'[\x00-\x1f\x7f]'))) return 'The path cannot contain line breaks or control characters.';
    if (path.startsWith(r'\\') || path.startsWith('//') || path.startsWith(r'/\') || path.startsWith(r'\/')) {
      return 'Choose a file on this computer, not on a network share.';
    }
    if (windows) {
      if (!RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path)) return 'Enter the full path, starting with the drive letter.';
      if (path.indexOf(':', 2) >= 0) return 'The path cannot contain ":" after the drive letter.';
      if (RegExp(r'[. ]$').hasMatch(path)) return 'The file name cannot end with a dot or a space.';
    } else if (!path.startsWith('/')) {
      return 'Enter the full path, starting with /.';
    }
    return null;
  }

  static final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

  /// Whether [value] is a UUID in its usual 8-4-4-4-12 form.
  static bool isUuid(String value) => _uuid.hasMatch(value);

  /// A UUID in its usual 8-4-4-4-12 form.
  static String? uuid(String value) => isUuid(value.trim()) ? null : '"$value" is not an id of the form 8-4-4-4-12.';

  static final _envName = RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$');

  /// An environment variable name: letters, digits and `_`, not starting
  /// with a digit, at most 64 characters.
  static String? environmentVariableName(String value) => _envName.hasMatch(value)
      ? null
      : '"$value" is not a valid variable name: use letters, digits and _, not starting with a digit.';

  static final _ansibleTag = RegExp(r'^[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}$');

  /// Ansible `--tags` / `--skip-tags`: names separated by commas. Empty is
  /// allowed (no filter).
  static String? ansibleTags(String value) {
    final v = value.trim();
    if (v.isEmpty) return null;
    if (v.length > 1024) return 'The list of tags is too long.';
    for (final tag in v.split(',')) {
      if (!_ansibleTag.hasMatch(tag.trim())) {
        return '"${tag.trim()}" is not a valid tag: use letters, digits and . _ -, separated by commas.';
      }
    }
    return null;
  }

  static final _ansibleLimit = RegExp(r'^[A-Za-z0-9_.:,*!&\[\]@~^$?+-]+$');

  /// Ansible `--limit`: host and group patterns such as `web*:&prod:!db1`.
  /// Empty is allowed (every selected host). Whitespace, quotes and a
  /// leading `-` or `@` (an option, or a file to read) are refused.
  static String? ansibleLimit(String value) {
    final v = value.trim();
    if (v.isEmpty) return null;
    if (v.length > 1024) return 'The limit is too long.';
    if (v.startsWith('-') || v.startsWith('@')) return 'A limit cannot start with - or @.';
    if (!_ansibleLimit.hasMatch(v)) {
      return 'Use host and group patterns only: letters, digits and . _ - : , * ! & [ ] ~ ^ \$ ? +';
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
}
