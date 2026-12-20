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
