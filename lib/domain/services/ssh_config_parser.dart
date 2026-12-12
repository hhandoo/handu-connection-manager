import 'dart:convert';

import 'package:path/path.dart' as p;

/// A forwarding directive from ssh_config.
class SshConfigForward {
  const SshConfigForward(this.kind, this.bindHost, this.bindPort, this.targetHost, this.targetPort);

  /// 'L', 'R' or 'D'.
  final String kind;
  final String bindHost;
  final int bindPort;
  final String targetHost;
  final int targetPort;
}

/// The effective configuration of one concrete `Host` alias.
class SshConfigHost {
  SshConfigHost(this.alias);

  final String alias;
  String? hostName;
  String? user;
  int? port;
  final List<String> identityFiles = [];
  String? proxyJump;
  int? serverAliveInterval;
  int? serverAliveCountMax;
  int? connectTimeout;
  bool? compression;
  String? preferredAuthentications;
  final List<SshConfigForward> forwards = [];

  /// Directives that change connection behaviour but are not supported.
  /// Shown to the user before import; never silently dropped.
  final List<String> warnings = [];

  String get effectiveHost => hostName ?? alias;
}

class SshConfigParseResult {
  SshConfigParseResult(this.hosts, this.warnings);
  final List<SshConfigHost> hosts;

  /// File-level warnings (unreadable includes, Match blocks...).
  final List<String> warnings;
}

/// Abstraction over the filesystem so the parser is testable.
abstract interface class SshConfigFileSystem {
  String? read(String path);
  List<String> glob(String pattern);
}

class _Line {
  _Line(this.key, this.args, this.source);
  final String key; // lower-case
  final List<String> args;
  final String source; // file:line for messages
}

class _Block {
  _Block(this.patterns, {this.isMatch = false});
  final List<String> patterns;
  final bool isMatch;
  final List<_Line> lines = [];
}

/// Parser for OpenSSH client configuration (ssh_config(5)).
///
/// Semantics follow OpenSSH: for each host, blocks are applied in file
/// order and the FIRST value obtained for a directive wins (except
/// IdentityFile/LocalForward/RemoteForward/DynamicForward, which
/// accumulate). `Host *` defaults therefore apply when placed last, as in
/// a normal config. Wildcard-only patterns never create entries.
class SshConfigParser {
  SshConfigParser({required this.fs, required this.homeDirectory, required this.localUser, p.Context? paths})
    : _paths = paths ?? p.context;

  final SshConfigFileSystem fs;
  final String homeDirectory;
  final String localUser;

  /// Path rules of the platform the config belongs to.
  final p.Context _paths;

  static const _maxIncludeDepth = 16;

  static const _unsupportedImportant = {
    'proxycommand': 'ProxyCommand is not supported; use ProxyJump instead. This host will connect directly.',
    'forwardagent': 'Agent forwarding is not supported; ForwardAgent is ignored.',
    'stricthostkeychecking': 'StrictHostKeyChecking is ignored: Handu Connection Manager always verifies host keys and asks before trusting new ones.',
    'userknownhostsfile': 'UserKnownHostsFile is ignored; import that file in Known Hosts instead.',
    'globalknownhostsfile': 'GlobalKnownHostsFile is ignored; import that file in Known Hosts instead.',
    'certificatefile': 'SSH certificates (CertificateFile) are not supported.',
    'pkcs11provider': 'PKCS#11 tokens (PKCS11Provider) are not supported.',
    'securitykeyprovider': 'FIDO security keys are not supported.',
    'controlmaster': 'Connection multiplexing (ControlMaster) is not used; tabs share connections automatically.',
    'controlpath': 'ControlPath is ignored.',
    'controlpersist': 'ControlPersist is ignored.',
    'remotecommand': 'RemoteCommand is not applied automatically; consider setting it as the startup command.',
    'requesttty': 'RequestTTY is ignored; terminals always request a PTY.',
    'forwardx11': 'X11 forwarding is not supported.',
    'forwardx11trusted': 'X11 forwarding is not supported.',
    'sendenv': 'SendEnv is not supported.',
    'setenv': 'SetEnv is not supported.',
    'ciphers': 'Custom cipher lists are not applied; the engine negotiates its built-in secure defaults.',
    'kexalgorithms': 'Custom key exchange lists are not applied.',
    'hostkeyalgorithms': 'Custom host key algorithm lists are not applied.',
    'macs': 'Custom MAC lists are not applied.',
    'pubkeyacceptedalgorithms': 'PubkeyAcceptedAlgorithms is not applied.',
    'bindaddress': 'BindAddress is not supported.',
    'bindinterface': 'BindInterface is not supported.',
    'localcommand': 'LocalCommand is not supported.',
    'permitlocalcommand': 'PermitLocalCommand is not supported.',
    'hostkeyalias': 'HostKeyAlias is not supported; host keys are checked against the real host name.',
    'canonicalizehostname': 'Host name canonicalisation is not supported.',
    'addressfamily': 'AddressFamily is not applied.',
  };

  static const _ignoredQuietly = {
    'identitiesonly',
    'addkeystoagent',
    'usekeychain',
    'hashknownhosts',
    'loglevel',
    'visualhostkey',
    'serveralivecountmax',
    'tcpkeepalive',
    'checkhostip',
    'updatehostkeys',
    'batchmode',
    'numberofpasswordprompts',
    'gssapiauthentication',
    'gssapidelegatecredentials',
    'kbdinteractiveauthentication',
    'passwordauthentication',
    'pubkeyauthentication',
    'escapechar',
    'exitonforwardfailure',
    'identityagent',
  };

  SshConfigParseResult parseFile(String path) {
    final warnings = <String>[];
    final blocks = <_Block>[
      _Block(const ['*']),
    ];
    final text = fs.read(path);
    if (text == null) {
      return SshConfigParseResult(const [], ['Could not read $path']);
    }
    _parseInto(text, path, blocks, warnings, 0);
    return _resolve(blocks, warnings);
  }

  SshConfigParseResult parseString(String content, {String sourceName = 'config'}) {
    final warnings = <String>[];
    final blocks = <_Block>[
      _Block(const ['*']),
    ];
    _parseInto(content, sourceName, blocks, warnings, 0);
    return _resolve(blocks, warnings);
  }

  void _parseInto(String text, String source, List<_Block> blocks, List<String> warnings, int depth) {
    final lines = const LineSplitter().convert(text);
    for (var i = 0; i < lines.length; i++) {
      final where = '${_paths.basename(source)}:${i + 1}';
      final tokens = tokenize(lines[i]);
      if (tokens.isEmpty) continue;
      var key = tokens.first;
      var args = tokens.sublist(1);
      // "Key=value" and "Key = value" forms.
      final eq = key.indexOf('=');
      if (eq > 0) {
        final rest = key.substring(eq + 1);
        key = key.substring(0, eq);
        args = [if (rest.isNotEmpty) rest, ...args];
      } else if (args.isNotEmpty && args.first == '=') {
        args = args.sublist(1);
      } else if (args.isNotEmpty && args.first.startsWith('=')) {
        args = [args.first.substring(1), ...args.sublist(1)].where((a) => a.isNotEmpty).toList();
      }
      final lower = key.toLowerCase();
      if (lower == 'host') {
        blocks.add(_Block(args));
      } else if (lower == 'match') {
        warnings.add(
          '$where: "Match ${args.join(' ')}" blocks are not supported; directives inside it were not applied.',
        );
        blocks.add(_Block(args, isMatch: true));
      } else if (lower == 'include') {
        if (depth >= _maxIncludeDepth) {
          warnings.add('$where: Include nesting is too deep; stopped.');
          continue;
        }
        for (final pattern in args) {
          final resolved = _resolveIncludePath(pattern);
          final files = fs.glob(resolved)..sort();
          if (files.isEmpty && !resolved.contains('*') && !resolved.contains('?')) {
            warnings.add('$where: included file $pattern was not found.');
          }
          for (final f in files) {
            final content = fs.read(f);
            if (content == null) {
              warnings.add('$where: could not read included file $f.');
              continue;
            }
            _parseInto(content, f, blocks, warnings, depth + 1);
          }
        }
      } else {
        blocks.last.lines.add(_Line(lower, args, where));
      }
    }
  }

  String _resolveIncludePath(String pattern) {
    var path = pattern;
    if (path.startsWith('~')) path = _expandHome(path);
    if (!_paths.isAbsolute(path)) path = _paths.join(homeDirectory, '.ssh', path);
    return _paths.normalize(path);
  }

  /// `~/x` (or `~\x` on Windows) to a path in the home directory. The
  /// separator is dropped first: joining `\x` would discard the home part.
  String _expandHome(String path) {
    var rest = path.substring(1);
    while (rest.startsWith('/') || rest.startsWith(_paths.separator)) {
      rest = rest.substring(1);
    }
    return _paths.normalize(_paths.join(homeDirectory, rest));
  }

  SshConfigParseResult _resolve(List<_Block> blocks, List<String> warnings) {
    final aliases = <String>[];
    for (final b in blocks.skip(1)) {
      if (b.isMatch) continue;
      for (final pat in b.patterns) {
        if (pat.startsWith('!') || pat.contains('*') || pat.contains('?')) continue;
        if (!aliases.contains(pat)) aliases.add(pat);
      }
    }
    final hosts = <SshConfigHost>[];
    for (final alias in aliases) {
      final host = SshConfigHost(alias);
      final seen = <String>{};
      for (final block in blocks) {
        if (block.isMatch || !_blockMatches(block.patterns, alias)) continue;
        for (final line in block.lines) {
          _apply(host, line, seen);
        }
      }
      final identities = [for (final f in host.identityFiles) _expand(f, host)];
      host.identityFiles
        ..clear()
        ..addAll(identities);
      hosts.add(host);
    }
    return SshConfigParseResult(hosts, warnings);
  }

  static bool _blockMatches(List<String> patterns, String alias) {
    var matched = false;
    for (final raw in patterns) {
      final negated = raw.startsWith('!');
      final pat = negated ? raw.substring(1) : raw;
      if (_glob(pat.toLowerCase(), alias.toLowerCase())) {
        if (negated) return false;
        matched = true;
      }
    }
    return matched;
  }

  static bool _glob(String pattern, String text) {
    final re = StringBuffer('^');
    for (final ch in pattern.split('')) {
      re.write(
        ch == '*'
            ? '.*'
            : ch == '?'
            ? '.'
            : RegExp.escape(ch),
      );
    }
    re.write(r'$');
    return RegExp(re.toString()).hasMatch(text);
  }

  void _apply(SshConfigHost h, _Line line, Set<String> seen) {
    final key = line.key;
    final args = line.args;
    final value = args.isEmpty ? '' : args.first;
    bool first() => seen.add(key);

    switch (key) {
      case 'hostname':
        if (first()) h.hostName = _expand(value, h, hostOnly: true);
      case 'user':
        if (first()) h.user = value;
      case 'port':
        if (first()) {
          final port = int.tryParse(value);
          if (port == null || port < 1 || port > 65535) {
            h.warnings.add('${line.source}: invalid Port "$value"; using 22.');
          } else {
            h.port = port;
          }
        }
      case 'identityfile':
        // Expanded in _resolve, once HostName, User and Port are known.
        if (value.toLowerCase() != 'none') h.identityFiles.add(value);
      case 'proxyjump':
        if (first() && value.toLowerCase() != 'none') h.proxyJump = value;
      case 'serveraliveinterval':
        if (first()) h.serverAliveInterval = int.tryParse(value);
      case 'serveralivecountmax':
        if (first()) h.serverAliveCountMax = int.tryParse(value);
      case 'connecttimeout':
        if (first()) h.connectTimeout = int.tryParse(value);
      case 'compression':
        if (first()) {
          h.compression = value.toLowerCase() == 'yes';
          if (h.compression == true) {
            h.warnings.add(
              '${line.source}: Compression is saved but not negotiated (not supported by the SSH engine).',
            );
          }
        }
      case 'preferredauthentications':
        if (first()) h.preferredAuthentications = value;
      case 'localforward' || 'remoteforward':
        final fwd = _parseForward(key == 'localforward' ? 'L' : 'R', args);
        if (fwd == null) {
          h.warnings.add(
            '${line.source}: could not parse ${key == 'localforward' ? 'LocalForward' : 'RemoteForward'} "${args.join(' ')}".',
          );
        } else {
          h.forwards.add(fwd);
        }
      case 'dynamicforward':
        final bind = _parseBind(value);
        if (bind == null) {
          h.warnings.add('${line.source}: could not parse DynamicForward "$value".');
        } else {
          h.forwards.add(SshConfigForward('D', bind.$1, bind.$2, '', 0));
        }
      default:
        final message = _unsupportedImportant[key];
        if (message != null) {
          if (key == 'forwardagent' && value.toLowerCase() == 'no') return;
          if (key == 'stricthostkeychecking' && (value.toLowerCase() == 'yes' || value.toLowerCase() == 'ask')) return;
          if ((key == 'forwardx11' || key == 'forwardx11trusted') && value.toLowerCase() == 'no') return;
          if (key == 'proxycommand' && value.toLowerCase() == 'none') return;
          if (key == 'controlmaster' && value.toLowerCase() == 'no') return;
          final text = '${line.source}: $message';
          if (!h.warnings.contains(text)) h.warnings.add(text);
        } else if (!_ignoredQuietly.contains(key)) {
          h.warnings.add('${line.source}: directive "$key" is not supported and was ignored.');
        }
    }
  }

  /// Expands `~` and the common `%` tokens.
  String _expand(String value, SshConfigHost h, {bool hostOnly = false}) {
    var v = value;
    if (!hostOnly && v.startsWith('~')) {
      v = _expandHome(v);
    }
    final buffer = StringBuffer();
    for (var i = 0; i < v.length; i++) {
      final c = v[i];
      if (c == '%' && i + 1 < v.length) {
        final t = v[++i];
        buffer.write(switch (t) {
          '%' => '%',
          'h' => h.hostName ?? h.alias,
          'n' => h.alias,
          'r' => h.user ?? localUser,
          'u' => localUser,
          'd' => homeDirectory,
          'p' => '${h.port ?? 22}',
          _ => '%$t',
        });
      } else {
        buffer.write(c);
      }
    }
    return buffer.toString();
  }

  static (String, int)? _parseBind(String spec) {
    // [bind_address:]port  or  [ipv6]:port
    final m = RegExp(r'^(?:\[([^\]]+)\]:|([^:]+):)?(\d+)$').firstMatch(spec);
    if (m == null) return null;
    final host = m.group(1) ?? m.group(2) ?? '127.0.0.1';
    final port = int.parse(m.group(3)!);
    return (host == '*' ? '0.0.0.0' : host, port);
  }

  static SshConfigForward? _parseForward(String kind, List<String> args) {
    String bind;
    String target;
    if (args.length >= 2) {
      bind = args[0];
      target = args[1];
    } else if (args.length == 1) {
      // Single-argument form: [bind:]port:host:hostport
      final parts = args[0].split(':');
      if (parts.length < 3) return null;
      target = parts.sublist(parts.length - 2).join(':');
      bind = parts.sublist(0, parts.length - 2).join(':');
    } else {
      return null;
    }
    final b = _parseBind(bind);
    final t = RegExp(r'^(?:\[([^\]]+)\]|([^:]+)):(\d+)$').firstMatch(target);
    if (b == null || t == null) return null;
    return SshConfigForward(kind, b.$1, b.$2, t.group(1) ?? t.group(2)!, int.parse(t.group(3)!));
  }

  /// Splits a config line into tokens, honouring double quotes and comments.
  static List<String> tokenize(String line) {
    final tokens = <String>[];
    final current = StringBuffer();
    var inQuotes = false;
    var hasToken = false;
    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (c == '"') {
        inQuotes = !inQuotes;
        hasToken = true;
        continue;
      }
      // Like OpenSSH, '#' starts a comment only at the beginning of a word.
      if (!inQuotes && !hasToken && c == '#') break;
      if (!inQuotes && (c == ' ' || c == '\t')) {
        if (hasToken) {
          tokens.add(current.toString());
          current.clear();
          hasToken = false;
        }
        continue;
      }
      current.write(c);
      hasToken = true;
    }
    if (hasToken) tokens.add(current.toString());
    return tokens;
  }
}

/// Parses a ProxyJump spec (`[user@]host[:port][,next...]`) into hops.
class JumpHop {
  const JumpHop(this.host, this.port, this.user);
  final String host;
  final int port;
  final String? user;

  static List<JumpHop> parseList(String spec) {
    final hops = <JumpHop>[];
    for (final raw in spec.split(',')) {
      final s = raw.trim();
      if (s.isEmpty || s.toLowerCase() == 'none') continue;
      var rest = s;
      if (rest.startsWith('ssh://')) rest = rest.substring(6);
      String? user;
      final at = rest.lastIndexOf('@');
      if (at > 0) {
        user = rest.substring(0, at);
        rest = rest.substring(at + 1);
      }
      var port = 22;
      final v6 = RegExp(r'^\[([^\]]+)\](?::(\d+))?$').firstMatch(rest);
      String host;
      if (v6 != null) {
        host = v6.group(1)!;
        port = int.tryParse(v6.group(2) ?? '') ?? 22;
      } else {
        final colon = rest.lastIndexOf(':');
        if (colon > 0 && int.tryParse(rest.substring(colon + 1)) != null) {
          host = rest.substring(0, colon);
          port = int.parse(rest.substring(colon + 1));
        } else {
          host = rest;
        }
      }
      if (host.isEmpty) throw FormatException('Invalid jump host "$s"');
      hops.add(JumpHop(host, port, user));
    }
    return hops;
  }
}
