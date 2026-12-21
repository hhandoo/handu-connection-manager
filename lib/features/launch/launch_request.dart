/// How a launch request reached the app.
enum LaunchSource {
  /// `handu_link --open …` typed or scripted on this computer.
  commandLine,

  /// A `handulink://` link, from a browser, a document or another app.
  url,
}

/// Which kind of saved record a request names.
enum LaunchKind { ssh, sftp }

/// A request to open one saved connection. It names the connection only:
/// it never carries a host, a user, a password, a key or a command, so a
/// link can do nothing but offer to open something already saved.
class LaunchRequest {
  const LaunchRequest.byId(this.source, this.kind, String this.id) : name = null;
  const LaunchRequest.byName(this.source, String this.name) : kind = LaunchKind.ssh, id = null;

  final LaunchSource source;
  final LaunchKind kind;

  /// The saved record's id (a UUID).
  final String? id;

  /// A saved SSH connection's name, from `--open <name>` or `--open-name`.
  final String? name;

  @override
  bool operator ==(Object other) =>
      other is LaunchRequest && other.source == source && other.kind == kind && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(source, kind, id, name);

  @override
  String toString() => 'LaunchRequest(${source.name}, ${kind.name}, ${id ?? '"$name"'})';
}

/// The result of reading launch arguments: a request, or why there is none.
class LaunchParse {
  const LaunchParse.ok(LaunchRequest this.request) : error = null;
  const LaunchParse.refused(String this.error) : request = null;

  final LaunchRequest? request;
  final String? error;

  bool get ok => request != null;
}

/// Reads `--open` arguments and `handulink://` links, strictly.
///
/// Accepted:
/// - `--open <uuid>` or `--open <name>`, `--open=<…>`;
/// - `--open-name <name>`;
/// - `--open-sftp <uuid>`;
/// - `handulink://open/ssh/<uuid>` and `handulink://open/sftp/<uuid>`.
///
/// Refused: anything with a host other than `open`, a user, a port, a query,
/// a fragment, percent-encoding, extra path segments, a malformed UUID, a
/// control character, or more than [maxLength] characters. Only one
/// connection can be named at a time.
abstract final class LaunchRequestParser {
  static const scheme = 'handulink';
  static const maxLength = 256;
  static const maxNameLength = 100;

  static final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
  // C0/C1 controls, DEL, zero-width and bidirectional formatting characters.
  static final _unsafe = RegExp('[\u0000-\u001F\u007F-\u009F\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]');

  static bool isUuid(String value) => _uuid.hasMatch(value);

  /// Whether [arg] looks like a `handulink:` link (any letter case).
  static bool isLink(String arg) =>
      arg.length >= scheme.length + 1 && arg.substring(0, scheme.length + 1).toLowerCase() == '$scheme:';

  /// The request in a program's arguments; null when they hold none.
  /// Arguments the app does not know are left alone.
  static LaunchParse? fromArguments(List<String> args) {
    final found = <LaunchParse>[];
    for (var i = 0; i < args.length; i++) {
      final arg = args[i];
      String? flag;
      String? value;
      for (final f in const ['--open-name', '--open-sftp', '--open']) {
        if (arg == f) {
          flag = f;
          value = i + 1 < args.length ? args[++i] : null;
          break;
        }
        if (arg.startsWith('$f=')) {
          flag = f;
          value = arg.substring(f.length + 1);
          break;
        }
      }
      if (flag == null) {
        if (isLink(arg)) found.add(parseUrl(arg));
        continue;
      }
      if (value == null || value.isEmpty) {
        found.add(LaunchParse.refused('$flag needs the id or name of a saved connection.'));
        continue;
      }
      found.add(switch (flag) {
        '--open-sftp' =>
          isUuid(value)
              ? LaunchParse.ok(LaunchRequest.byId(LaunchSource.commandLine, LaunchKind.sftp, value.toLowerCase()))
              : const LaunchParse.refused('--open-sftp needs the id of a saved SFTP connection.'),
        '--open-name' => _name(value),
        _ =>
          isUuid(value)
              ? LaunchParse.ok(LaunchRequest.byId(LaunchSource.commandLine, LaunchKind.ssh, value.toLowerCase()))
              : isLink(value)
              ? const LaunchParse.refused('Pass a handulink:// link on its own, not after --open.')
              : _name(value),
      });
    }
    if (found.isEmpty) return null;
    if (found.length > 1) return const LaunchParse.refused('Only one connection can be opened at a time.');
    return found.single;
  }

  static LaunchParse _name(String raw) {
    if (raw.length > maxNameLength) return const LaunchParse.refused('The connection name is too long.');
    if (_unsafe.hasMatch(raw)) return const LaunchParse.refused('The connection name contains control characters.');
    final name = raw.trim();
    if (name.isEmpty) return const LaunchParse.refused('--open needs the id or name of a saved connection.');
    return LaunchParse.ok(LaunchRequest.byName(LaunchSource.commandLine, name));
  }

  /// Reads one `handulink://open/<ssh|sftp>/<uuid>` link.
  static LaunchParse parseUrl(String raw) {
    const bad = LaunchParse.refused('The link is not a handuLINK launch link.');
    if (raw.length > maxLength) return const LaunchParse.refused('The link is too long.');
    if (_unsafe.hasMatch(raw) || raw.contains(' ')) return bad;
    // No percent-encoding, query, fragment, user or port: none is ever
    // needed, so none can hide anything.
    if (raw.contains('%') || raw.contains('?') || raw.contains('#') || raw.contains('@') || raw.contains('\\')) {
      return bad;
    }
    if (!isLink(raw)) return bad;
    final rest = raw.substring(scheme.length + 1);
    if (!rest.startsWith('//')) return bad;
    final parts = rest.substring(2).split('/');
    if (parts.length != 3) return bad;
    final [host, kind, id] = parts;
    if (host.toLowerCase() != 'open') return bad;
    final k = switch (kind.toLowerCase()) {
      'ssh' => LaunchKind.ssh,
      'sftp' => LaunchKind.sftp,
      _ => null,
    };
    if (k == null || !isUuid(id)) return bad;
    return LaunchParse.ok(LaunchRequest.byId(LaunchSource.url, k, id.toLowerCase()));
  }

  /// The link that opens a saved record.
  static String linkFor(LaunchKind kind, String id) => '$scheme://open/${kind.name}/$id';
}
