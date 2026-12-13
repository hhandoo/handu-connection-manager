/// Classification of shell commands by what they can do to a system.
///
/// Used wherever a command was not typed by the user in a terminal: snippets,
/// multi-server execution, scripts, the local AI assistant and MCP clients.
///
/// This is a heuristic that helps the user decide; it is not a security
/// boundary. It is deliberately one-sided: a command is called read-only only
/// when every part of it is known to be read-only, so mistakes make it ask
/// for approval more often, not less. Approval by the user, per-server
/// policies and the audit trail are what protect the system.
library;

/// How much a command can change the system it runs on.
enum CommandRisk {
  readOnly('Read-only'),
  modifying('Changes the system'),
  destructive('Destructive');

  const CommandRisk(this.label);
  final String label;
}

/// The result of [CommandPolicy.assess].
class CommandAssessment {
  const CommandAssessment({required this.risk, this.reasons = const [], this.sensitive = const []});

  final CommandRisk risk;

  /// Why the command is destructive, or why it is not read-only.
  final List<String> reasons;

  /// Why the command's output may contain secrets (keys, password hashes,
  /// environment variables). Such output is never sent anywhere without
  /// approval, even when the command is read-only.
  final List<String> sensitive;

  bool get isReadOnly => risk == CommandRisk.readOnly;
  bool get isDestructive => risk == CommandRisk.destructive;
  bool get readsSecrets => sensitive.isNotEmpty;
}

abstract final class CommandPolicy {
  /// Reasons the command looks destructive; empty when none matched.
  static List<String> destructiveReasons(String command) => [
    for (final (re, reason) in _destructive)
      if (re.hasMatch(command)) reason,
  ];

  static CommandAssessment assess(String command) {
    final destructive = destructiveReasons(command);
    final lexed = _lex(command);
    final notReadOnly = <String>[...lexed.problems];
    final sensitive = <String>{};
    for (final target in lexed.writes) {
      if (!_harmlessWriteTargets.contains(target)) notReadOnly.add('writes to $target');
    }
    for (final source in lexed.reads) {
      final s = _sensitivePath(source);
      if (s != null) sensitive.add(s);
    }
    for (final words in lexed.commands) {
      for (final w in words) {
        final s = _sensitivePath(w);
        if (s != null) sensitive.add(s);
      }
      final reason = _checkCommand(words, sensitive);
      if (reason != null) notReadOnly.add(reason);
    }
    final risk = destructive.isNotEmpty
        ? CommandRisk.destructive
        : notReadOnly.isNotEmpty
        ? CommandRisk.modifying
        : CommandRisk.readOnly;
    return CommandAssessment(
      risk: risk,
      reasons: destructive.isNotEmpty ? destructive : notReadOnly.toSet().toList(),
      sensitive: sensitive.toList(),
    );
  }

  // ------------------------------------------------------------ destructive

  static final List<(RegExp, String)> _destructive = [
    (RegExp(r'\brm\s+(-[a-zA-Z]*[rf][a-zA-Z]*\s+)+'), 'recursive or forced file deletion (rm -r/-f)'),
    (RegExp(r'\bmkfs(\.\w+)?\b'), 'formats a filesystem (mkfs)'),
    (RegExp(r'\bdd\s+.*\bof='), 'raw disk write (dd of=)'),
    (RegExp(r'>\s*/dev/(sd|nvme|hd|xvd|vd|disk|mmcblk)'), 'writes directly to a block device'),
    (RegExp(r'\b(shutdown|poweroff|halt|reboot)\b'), 'shuts down or reboots the machine'),
    (RegExp(r'\binit\s+[06]\b'), 'changes runlevel to halt/reboot'),
    (RegExp(r'\bdrop\s+(database|table|schema)\b', caseSensitive: false), 'drops a database object'),
    (RegExp(r'\btruncate\s+table\b', caseSensitive: false), 'truncates a database table'),
    (RegExp(r':\(\)\s*\{\s*:\|:&\s*\};:'), 'fork bomb'),
    (RegExp(r'\bchmod\s+(-R\s+)?[0-7]*777\s+/(\s|$)'), 'makes the root filesystem world-writable'),
    (RegExp(r'\bchown\s+-R\s+\S+\s+/(\s|$)'), 'recursively changes ownership of /'),
    (RegExp(r'\b(wipefs|shred|fdisk|parted|sgdisk)\b'), 'modifies or wipes disks/partitions'),
    (RegExp(r'\bgit\s+(push\s+.*--force|reset\s+--hard|clean\s+-[a-z]*f)'), 'discards or overwrites git history'),
    (RegExp(r'\bkubectl\s+delete\b'), 'deletes Kubernetes resources'),
    (RegExp(r'\bdocker\s+(system\s+prune|rm\s+-f|volume\s+rm)'), 'removes Docker data'),
    (RegExp(r'\bsystemctl\s+(stop|disable|mask)\b'), 'stops or disables a service'),
    (RegExp(r'\biptables\s+(-F|--flush)\b'), 'flushes firewall rules'),
    // Added for automation, the assistant and MCP.
    (
      RegExp(r'\bdocker\s+(container\s+rm|rm|rmi|image\s+rm|network\s+rm)\b'),
      'removes Docker containers, images or networks',
    ),
    (RegExp(r'\bdocker\s+(container|image|volume|network|builder)\s+prune\b'), 'removes Docker data'),
    (RegExp(r'\bdocker[ -]compose\b.*\bdown\b.*\s(-v|--volumes)\b'), 'removes Docker Compose volumes'),
    (RegExp(r'\bfind\b.*\s-delete\b'), 'deletes the files it finds (find -delete)'),
    (RegExp(r'\bmv\s+.*\s/dev/null\b'), 'moves files to /dev/null'),
    (RegExp(r'\btruncate\s+(-s|--size)'), 'truncates files'),
    (RegExp(r'>\s*/proc/sysrq-trigger'), 'triggers a kernel action (sysrq)'),
    (RegExp(r'\bcrontab\s+(-\w*r\w*)(\s|$)'), 'removes all scheduled jobs (crontab -r)'),
    (RegExp(r'\b(userdel|deluser|groupdel|delgroup)\b'), 'deletes user accounts or groups'),
    (RegExp(r'\b(lvremove|vgremove|pvremove)\b'), 'removes LVM volumes'),
    (RegExp(r'\b(zfs|zpool)\s+destroy\b'), 'destroys ZFS datasets or pools'),
    (RegExp(r'\bmdadm\b.*--(zero-superblock|fail|remove|stop)\b'), 'changes a RAID array'),
    (
      RegExp(r'\b(apt|apt-get|aptitude|yum|dnf|zypper)\s+(-\S+\s+)*(remove|purge|autoremove|erase)\b'),
      'removes software packages',
    ),
    (RegExp(r'\bpacman\s+-R|\bapk\s+del\b|\bsnap\s+remove\b|\brpm\s+-e'), 'removes software packages'),
    (RegExp(r'\bkubectl\s+(drain|replace\s+--force)\b'), 'evicts or replaces Kubernetes workloads'),
    (RegExp(r'\bkubectl\s+scale\b.*--replicas[= ]0\b'), 'scales a Kubernetes workload to zero'),
    (RegExp(r'\bhelm\s+(uninstall|delete|del)\b'), 'uninstalls a Helm release'),
    (RegExp(r'\bterraform\s+destroy\b'), 'destroys Terraform-managed infrastructure'),
    (RegExp(r'\bgit\s+branch\s+.*-D\b|\bgit\s+push\s+.*--delete\b'), 'deletes git branches'),
    (RegExp(r'\bflush(all|db)\b', caseSensitive: false), 'deletes Redis keys'),
    (RegExp(r'\bdelete\s+from\s+[\w."`\[\]]+\s*(;|$)', caseSensitive: false), 'deletes every row of a table'),
    (RegExp(r'\balter\s+table\s+\S+\s+drop\b', caseSensitive: false), 'drops a column or constraint'),
    (RegExp(r'\bdropDatabase\s*\(|\.drop\s*\(\s*\)'), 'drops a database object'),
    (RegExp(r'\b(virsh\s+(destroy|undefine)|qm\s+destroy|pct\s+destroy)\b'), 'stops or deletes a virtual machine'),
    (RegExp(r'\bufw\s+(disable|reset)\b|\bnft\s+flush\b|\bfirewall-cmd\b.*--remove-'), 'removes firewall rules'),
    (RegExp(r'\bservice\s+\S+\s+stop\b'), 'stops a service'),
    (
      RegExp(r'\b(Remove-Item\b.*-Recurse|Format-Volume|Clear-Disk|Remove-Partition)\b', caseSensitive: false),
      'deletes data or formats disks (PowerShell)',
    ),
    (RegExp(r'\b(Stop-Computer|Restart-Computer)\b', caseSensitive: false), 'shuts down or reboots the machine'),
    (RegExp(r'\bStop-Service\b', caseSensitive: false), 'stops a service'),
  ];

  static const _harmlessWriteTargets = {'/dev/null', '/dev/stdout', '/dev/stderr'};

  // ------------------------------------------------------------- sensitivity

  static final _secretExtensions = RegExp(r'\.(pem|key|p12|pfx|jks|keystore|kdbx|ppk)$');
  static const _secretFiles = [
    '.aws/credentials',
    '.kube/config',
    '.docker/config.json',
    '.netrc',
    '.pgpass',
    '.my.cnf',
    '.git-credentials',
    '.npmrc',
    '.pypirc',
    '.vault-token',
    '.htpasswd',
    '/etc/ssl/private',
    '.gnupg',
    '/run/secrets',
    '/var/run/secrets',
    'credentials.json',
  ];
  static const _historyFiles = ['_history', '.history'];

  static String? _sensitivePath(String word) {
    final w = word.toLowerCase();
    if (!w.contains('/') && !w.contains('.')) return null;
    if (RegExp(r'/etc/(g?shadow|master\.passwd)').hasMatch(w)) return 'reads password hashes';
    final base = w.split('/').last;
    final inSsh = w.contains('.ssh/') || w.startsWith('/etc/ssh/');
    if (inSsh && !base.endsWith('.pub') && (base.contains('*') || base.startsWith('id_') || base.endsWith('_key'))) {
      return 'reads private SSH keys';
    }
    if (_secretExtensions.hasMatch(base)) return 'reads key or certificate files';
    if (RegExp(r'^/proc/[^/]+/environ$').hasMatch(w)) return 'reads a process environment';
    if (base == '.env' || base.startsWith('.env.') || base.endsWith('.env')) return 'reads an environment file';
    for (final f in _secretFiles) {
      if (w.contains(f)) return 'reads stored credentials';
    }
    for (final f in _historyFiles) {
      if (base.endsWith(f)) return 'reads shell or client history';
    }
    return null;
  }

  // -------------------------------------------------------- simple commands

  /// Returns why the simple command [words] is not read-only, or null.
  static String? _checkCommand(List<String> words, Set<String> sensitive) {
    var i = 0;
    while (i < words.length && RegExp(r'^[A-Za-z_][A-Za-z0-9_]*=').hasMatch(words[i])) {
      i++;
    }
    // Wrappers that run the rest of the line.
    while (i < words.length) {
      final name = _base(words[i]);
      switch (name) {
        case 'sudo' || 'doas' || 'su' || 'pkexec' || 'run0':
          return 'runs with elevated privileges';
        case 'env':
          i++;
          while (i < words.length && RegExp(r'^[A-Za-z_][A-Za-z0-9_]*=').hasMatch(words[i])) {
            i++;
          }
          if (i < words.length && words[i].startsWith('-')) return 'uses env options that cannot be checked';
          if (i == words.length) {
            sensitive.add('prints environment variables');
            return null;
          }
          continue;
        case 'nice' || 'time' || 'stdbuf' || 'ionice':
          i++;
          while (i < words.length && (words[i].startsWith('-') || RegExp(r'^\d+$').hasMatch(words[i]))) {
            i++;
          }
          continue;
        case 'timeout':
          i++;
          while (i < words.length && words[i].startsWith('-')) {
            i += (words[i] == '-s' || words[i] == '-k') ? 2 : 1;
          }
          i++; // duration
          continue;
        case 'command':
          if (i + 1 < words.length && (words[i + 1] == '-v' || words[i + 1] == '-V')) return null;
          i++;
          continue;
      }
      break;
    }
    if (i >= words.length) return null;
    final name = _base(words[i]);
    final args = words.sublist(i + 1);
    final rule = _rules[name];
    if (rule == null) {
      if (_interpreters.contains(name)) return 'runs $name, which can do anything';
      return '$name is not known to be read-only';
    }
    return rule(name, args, sensitive);
  }

  static String _base(String word) => word.contains('/') ? word.split('/').last : word;

  static const _interpreters = {
    'sh', 'bash', 'zsh', 'dash', 'ksh', 'fish', 'eval', 'source', '.', 'exec', 'xargs', 'parallel', //
    'python', 'python3', 'perl', 'ruby', 'node', 'php', 'lua', 'pwsh', 'powershell', 'awk', 'gawk', 'sed',
  };

  static final Map<String, String? Function(String name, List<String> args, Set<String> sensitive)> _rules = {
    for (final n in _anyArgs) n: _ok,
    for (final n in _optionsOnly) n: _noPositionals,
    'printenv': _printsEnvironment,
    'set': _printsEnvironment,
    'export': _printsEnvironment,
    'declare': _printsEnvironment,
    'history': (_, _, s) {
      s.add('reads shell history');
      return null;
    },
    'date': (_, args, _) {
      if (args.any((a) => a == '-s' || a.startsWith('--set'))) return 'sets the clock';
      if (_positionals(args).any((a) => !a.startsWith('+'))) return 'sets the clock';
      return null;
    },
    'sort': _forbid({'-o', '--output', '--compress-program'}),
    'uniq': _maxPositionals(1),
    'xxd': (_, args, _) =>
        args.contains('-r') ? 'reverses a hex dump into a file' : _maxPositionals(1)('xxd', args, <String>{}),
    'find': _forbid({'-delete', '-exec', '-execdir', '-ok', '-okdir', '-fprint', '-fprint0', '-fprintf', '-fls'}),
    'journalctl': (_, args, _) {
      for (final a in args) {
        for (final bad in const [
          '--vacuum',
          '--rotate',
          '--flush',
          '--sync',
          '--relinquish-var',
          '--smart-relinquish-var',
          '--setup-keys',
          '--update-catalog',
          '--cursor-file',
        ]) {
          if (a.startsWith(bad)) return 'journalctl $bad changes the journal';
        }
      }
      return null;
    },
    'dmesg': _forbid({
      '-c',
      '-C',
      '--clear',
      '--read-clear',
      '-D',
      '-E',
      '--console-off',
      '--console-on',
      '-n',
      '--console-level',
    }),
    'ss': _forbid({'-K', '--kill'}),
    'tcpdump': _forbid({'-w', '-z', '-Z'}),
    'ifconfig': _maxPositionals(1),
    'arp': _forbid({'-d', '-s', '-f', '--delete', '--set', '--file'}),
    'route': (_, args, _) => _positionals(args).isEmpty ? null : 'changes the routing table',
    'mount': (_, args, _) => args.every((a) => a == '-l' || a == '--show-labels') ? null : 'mounts a filesystem',
    'top': (_, args, _) =>
        args.any((a) => RegExp(r'^-[a-zA-Z0-9]*b').hasMatch(a)) ? null : 'top is interactive; use top -b',
    'crontab': (_, args, _) => args.length == 1 && args.first == '-l' ? null : 'changes scheduled jobs',
    'curl': _curl,
    'ip': _ip,
    'systemctl': _subcommands(
      const {
        'status',
        'show',
        'cat',
        'list-units',
        'list-unit-files',
        'list-dependencies',
        'list-timers',
        'list-sockets',
        'list-jobs',
        'list-machines',
        'is-active',
        'is-enabled',
        'is-failed',
        'is-system-running',
        'get-default',
        'show-environment',
      },
      valueOptions: const {
        '-t',
        '--type',
        '--state',
        '-p',
        '--property',
        '-n',
        '--lines',
        '-o',
        '--output',
        '-H',
        '--host',
        '-M',
        '--machine',
      },
      emptyOk: true,
    ),
    'hostnamectl': _subcommands(const {'status'}, emptyOk: true),
    'timedatectl': _subcommands(const {
      'status',
      'show',
      'list-timezones',
      'timesync-status',
      'show-timesync',
    }, emptyOk: true),
    'localectl': _subcommands(const {'status', 'list-locales', 'list-keymaps'}, emptyOk: true),
    'loginctl': _subcommands(const {
      'list-sessions',
      'list-users',
      'list-seats',
      'session-status',
      'user-status',
      'show-session',
      'show-user',
      'seat-status',
    }, emptyOk: true),
    'resolvectl': _subcommands(const {'status', 'query', 'statistics', 'dns', 'domain'}, emptyOk: true),
    'systemd-analyze': _subcommands(const {
      'time',
      'blame',
      'critical-chain',
      'security',
      'verify',
      'calendar',
      'timespan',
    }, emptyOk: true),
    'apt': _subcommands(const {'list', 'show', 'search', 'policy', 'depends', 'rdepends'}),
    'yum': _subcommands(const {'list', 'info', 'search', 'repolist', 'check-update', 'provides'}),
    'dnf': _subcommands(const {'list', 'info', 'search', 'repolist', 'check-update', 'provides', 'repoquery'}),
    'apk': _subcommands(const {'info', 'search', 'list', 'policy'}),
    'snap': _subcommands(const {'list', 'info', 'services', 'version'}),
    'flatpak': _subcommands(const {'list', 'info', 'remotes'}),
    'zpool': _subcommands(const {'status', 'list', 'iostat', 'history', 'get'}),
    'zfs': _subcommands(const {'list', 'get'}),
    'virsh': _subcommands(const {
      'list',
      'dominfo',
      'domstate',
      'nodeinfo',
      'capabilities',
      'version',
      'domblklist',
      'domiflist',
    }),
    'nvme': _subcommands(const {'list', 'smart-log', 'id-ctrl', 'id-ns', 'error-log', 'fw-log'}),
    'ufw': _subcommands(const {'status'}),
    'nft': _subcommands(const {'list'}),
    'openssl': (_, args, _) {
      final sub = _positionals(args).firstOrNull;
      if (!const {'version', 'x509', 'verify', 's_client', 'ciphers'}.contains(sub)) {
        return 'openssl $sub is not known to be read-only';
      }
      if (args.contains('-out')) return 'writes a file';
      return null;
    },
    'dpkg': (_, args, _) {
      const readOnly = {
        '-l',
        '-L',
        '-s',
        '-S',
        '-p',
        '--list',
        '--listfiles',
        '--status',
        '--search',
        '--print-avail',
        '--get-selections',
        '-c',
        '-I',
        '--contents',
        '--info',
      };
      return args.isNotEmpty && readOnly.contains(args.first) ? null : 'dpkg changes installed packages';
    },
    'rpm': (_, args, _) {
      final query = args.any((a) => a == '--query' || RegExp(r'^-q[a-zA-Z]*$').hasMatch(a));
      final change = args.any(
        (a) =>
            RegExp(r'^-[eiUF]|^--(erase|install|upgrade|freshen|import|rebuilddb|initdb|setperms|setugids)')
                .hasMatch(a),
      );
      return query && !change ? null : 'rpm changes installed packages';
    },
    'pacman': (_, args, _) {
      final first = args.firstOrNull ?? '';
      return first.startsWith('-Q') || first == '-Ss' || first == '-Si' ? null : 'pacman changes installed packages';
    },
    'mdadm': (_, args, _) =>
        args.any((a) => const {'--detail', '-D', '--examine', '-E', '--query', '-Q'}.contains(a)) &&
            !args.any(
              (a) => RegExp(r'^--(create|assemble|build|grow|manage|zero-superblock|fail|remove|stop|add)').hasMatch(a),
            )
        ? null
        : 'mdadm changes RAID arrays',
    'smartctl': (_, args, _) {
      const allowed = {
        '-a',
        '-A',
        '-H',
        '-i',
        '-x',
        '-c',
        '-l',
        '-j',
        '-d',
        '--all',
        '--attributes',
        '--health',
        '--info',
        '--xall',
        '--capabilities',
        '--log',
        '--json',
        '--device',
        '--scan',
        '--scan-open',
      };
      for (final a in args) {
        if (!a.startsWith('-')) continue;
        if (!allowed.contains(a.split('=').first)) return 'smartctl $a changes drive settings or starts a test';
      }
      return null;
    },
    'firewall-cmd': (_, args, _) =>
        args.every((a) => !a.startsWith('--') || RegExp(r'^--(state|list-|get-|query-|zone=|permanent$)').hasMatch(a))
        ? null
        : 'firewall-cmd changes the firewall',
    'iptables': _iptables,
    'ip6tables': _iptables,
    'docker': _docker,
    'podman': _docker,
    'kubectl': _kubectl,
    'git': _git,
  };

  static const _anyArgs = {
    'ls', 'cat', 'head', 'tail', 'grep', 'egrep', 'fgrep', 'zgrep', 'zcat', 'bzcat', 'xzcat', 'wc', 'cut', 'tr', //
    'column', 'nl', 'rev', 'tac', 'fold', 'paste', 'join', 'comm', 'diff', 'cmp', 'stat', 'file', 'which',
    'whereis', 'type', 'realpath', 'readlink', 'basename', 'dirname', 'pwd', 'echo', 'printf', 'true', 'false',
    'test', '[', 'sleep', 'seq', 'nproc', 'getconf', 'arch', 'uname', 'whoami', 'id', 'groups', 'w', 'who',
    'last', 'lastb', 'lastlog', 'ps', 'pgrep', 'pstree', 'pidof', 'vmstat', 'iostat', 'mpstat', 'pidstat', 'sar',
    'free', 'uptime', 'df', 'du', 'lsblk', 'blkid', 'lscpu', 'lsmem', 'lspci', 'lsusb', 'lsmod', 'lsof', 'lsns',
    'findmnt', 'sensors', 'getent', 'locale', 'tty', 'cal', 'ping', 'ping6', 'traceroute', 'traceroute6',
    'tracepath', 'mtr', 'dig', 'nslookup', 'host', 'whois', 'netstat', 'sha1sum', 'sha224sum', 'sha256sum',
    'sha384sum', 'sha512sum', 'md5sum', 'b2sum', 'cksum', 'base64', 'od', 'hexdump', 'strings', 'jq',
    'dpkg-query', 'apt-cache', 'pvs', 'vgs', 'lvs', 'pvdisplay', 'vgdisplay', 'lvdisplay', 'lvmdiskscan',
    'getfacl', 'namei', 'ulimit', 'cd', 'pushd', 'popd',
  };

  static const _optionsOnly = {'hostname', 'dnsdomainname', 'domainname'};

  static String? _ok(String name, List<String> args, Set<String> sensitive) => null;

  static String? _noPositionals(String name, List<String> args, Set<String> sensitive) =>
      _positionals(args).isEmpty && !args.contains('-F') && !args.contains('--file')
      ? null
      : '$name with arguments changes settings';

  static String? _printsEnvironment(String name, List<String> args, Set<String> sensitive) {
    if (name == 'export' && args.isNotEmpty && args.first != '-p') return null; // sets a variable in this shell only
    if (name == 'declare' && args.isNotEmpty && !args.first.startsWith('-p')) return null;
    sensitive.add('prints environment variables');
    return null;
  }

  static String? Function(String, List<String>, Set<String>) _forbid(Set<String> options) => (name, args, _) {
    for (final a in args) {
      final key = a.split('=').first;
      if (options.contains(key)) return '$name $key changes the system';
    }
    return null;
  };

  static String? Function(String, List<String>, Set<String>) _maxPositionals(int n) =>
      (name, args, _) => _positionals(args).length <= n ? null : '$name with an output file writes to it';

  static String? Function(String, List<String>, Set<String>) _subcommands(
    Set<String> allowed, {
    Set<String> valueOptions = const {},
    bool emptyOk = false,
  }) => (name, args, sensitive) {
    final pos = _positionals(args, valueOptions: valueOptions);
    if (pos.isEmpty) {
      if (args.contains('--version') || args.contains('-h') || args.contains('--help')) return null;
      return emptyOk ? null : '$name without a subcommand is not known to be read-only';
    }
    if (!allowed.contains(pos.first)) return '$name ${pos.first} is not known to be read-only';
    if (name == 'systemctl' && pos.first == 'show-environment') sensitive.add('prints environment variables');
    return null;
  };

  /// Arguments that are not options or option values.
  static List<String> _positionals(List<String> args, {Set<String> valueOptions = const {}}) {
    final out = <String>[];
    var i = 0;
    while (i < args.length) {
      final a = args[i];
      if (a == '--') {
        out.addAll(args.sublist(i + 1));
        break;
      }
      if (a.startsWith('-') && a.length > 1) {
        i += valueOptions.contains(a) ? 2 : 1;
        continue;
      }
      out.add(a);
      i++;
    }
    return out;
  }

  static String? _curl(String name, List<String> args, Set<String> sensitive) {
    const writes = {
      '-o', '--output', '-O', '--remote-name', '--remote-name-all', '-T', '--upload-file', '-F', '--form', //
      '--form-string', '--json', '-K', '--config', '-c', '--cookie-jar', '--trace', '--trace-ascii', '--libcurl',
      '--output-dir', '--create-dirs', '--etag-save',
    };
    for (var i = 0; i < args.length; i++) {
      final a = args[i];
      final key = a.split('=').first;
      if (writes.contains(key) || key.startsWith('--data') || key == '-d') {
        return 'curl $key sends data or writes files';
      }
      if (key == '-D' || key == '--dump-header') {
        if (i + 1 >= args.length || args[i + 1] != '-') return 'curl $key writes a file';
      }
      if (key == '-X' || key == '--request') {
        final method = a.contains('=') ? a.split('=').last : (i + 1 < args.length ? args[i + 1] : '');
        if (!const {'GET', 'HEAD', 'OPTIONS'}.contains(method.toUpperCase())) return 'curl sends a $method request';
      }
      if (RegExp(r'^-[a-zA-Z]*[oOTFdKc][a-zA-Z]*$').hasMatch(a) && !a.startsWith('--')) {
        return 'curl $a sends data or writes files';
      }
    }
    return null;
  }

  static String? _ip(String name, List<String> args, Set<String> sensitive) {
    final pos = _positionals(args);
    if (pos.isEmpty) return null;
    if (pos.first == 'netns' || pos.first == 'vrf') return 'ip ${pos.first} can run other commands';
    if (pos.length >= 2 && !const {'show', 'list', 'ls', 'lst', 'get'}.contains(pos[1])) {
      // `ip addr dev eth0` is not valid; anything after the object that is not a
      // read action (add, del, set, flush, ...) changes the network.
      return 'ip ${pos.first} ${pos[1]} changes the network configuration';
    }
    return null;
  }

  static String? _iptables(String name, List<String> args, Set<String> sensitive) {
    const listing = {
      '-L',
      '--list',
      '-S',
      '--list-rules',
      '-n',
      '--numeric',
      '-v',
      '--verbose',
      '-t',
      '--table',
      '--line-numbers',
      '-x',
      '--exact',
    };
    for (var i = 0; i < args.length; i++) {
      final a = args[i];
      if (a == '-t' || a == '--table') {
        i++;
        continue;
      }
      if (a.startsWith('-') && !listing.contains(a) && !RegExp(r'^-[LSnvx]+$').hasMatch(a)) {
        return '$name $a changes the firewall';
      }
    }
    return args.any(
          (a) =>
              a == '-L' ||
              a == '--list' ||
              a == '-S' ||
              a == '--list-rules' ||
              RegExp(r'^-[nvx]*[LS][nvx]*$').hasMatch(a),
        )
        ? null
        : '$name without a listing option changes the firewall';
  }

  static String? _docker(String name, List<String> args, Set<String> sensitive) {
    const globalValues = {
      '-H',
      '--host',
      '-c',
      '--context',
      '--config',
      '-l',
      '--log-level',
      '--tlscacert',
      '--tlscert',
      '--tlskey',
    };
    final pos = _positionals(args, valueOptions: globalValues);
    if (pos.isEmpty) return null;
    const top = {
      'ps',
      'images',
      'logs',
      'stats',
      'version',
      'info',
      'top',
      'port',
      'diff',
      'history',
      'events',
      'search',
    };
    const nested = {
      'container': {'ls', 'list', 'ps', 'inspect', 'logs', 'top', 'stats', 'port', 'diff'},
      'image': {'ls', 'list', 'inspect', 'history'},
      'volume': {'ls', 'list', 'inspect'},
      'network': {'ls', 'list', 'inspect'},
      'system': {'df', 'info', 'events'},
      'context': {'ls', 'list', 'inspect', 'show'},
      'compose': {'ps', 'ls', 'config', 'logs', 'top', 'images', 'version', 'port'},
    };
    final sub = pos.first;
    if (sub == 'inspect') {
      sensitive.add('may print container environment variables');
      return null;
    }
    if (top.contains(sub)) return null;
    final allowed = nested[sub];
    if (allowed == null) return '$name $sub is not known to be read-only';
    final next = sub == 'compose'
        ? _positionals(
            args.sublist(args.indexOf('compose') + 1),
            valueOptions: const {
              '-f',
              '--file',
              '-p',
              '--project-name',
              '--project-directory',
              '--env-file',
              '--profile',
            },
          ).firstOrNull
        : pos.length > 1
        ? pos[1]
        : null;
    if (next == null) return null;
    if (!allowed.contains(next)) return '$name $sub $next is not known to be read-only';
    if (next == 'inspect' || (sub == 'compose' && next == 'config')) sensitive.add('may print environment variables');
    return null;
  }

  static String? _kubectl(String name, List<String> args, Set<String> sensitive) {
    const values = {
      '-n',
      '--namespace',
      '--context',
      '--kubeconfig',
      '-o',
      '--output',
      '-l',
      '--selector',
      '-c',
      '--container',
      '--since',
      '--tail',
      '--cluster',
      '--user',
      '-f',
      '--filename',
    };
    final pos = _positionals(args, valueOptions: values);
    if (pos.isEmpty) return null;
    const read = {
      'get',
      'describe',
      'logs',
      'top',
      'explain',
      'version',
      'api-resources',
      'api-versions',
      'cluster-info',
      'events',
    };
    final sub = pos.first;
    if (sub == 'get' && pos.length > 1 && RegExp(r'^secrets?($|/)').hasMatch(pos[1])) {
      final output = _optionValue(args, const {'-o', '--output'});
      if (output != null && !output.startsWith('name') && output != 'wide') {
        sensitive.add('prints Kubernetes Secret values');
      }
    }
    if (read.contains(sub)) return null;
    if (sub == 'auth' && pos.length > 1 && (pos[1] == 'can-i' || pos[1] == 'whoami')) return null;
    if (sub == 'rollout' && pos.length > 1 && (pos[1] == 'status' || pos[1] == 'history')) return null;
    if (sub == 'config' &&
        pos.length > 1 &&
        const {'view', 'get-contexts', 'current-context', 'get-clusters', 'get-users'}.contains(pos[1])) {
      if (args.contains('--raw') || args.contains('--flatten')) sensitive.add('prints cluster credentials');
      return null;
    }
    return 'kubectl $sub is not known to be read-only';
  }

  static String? _optionValue(List<String> args, Set<String> names) {
    for (var i = 0; i < args.length; i++) {
      final a = args[i];
      for (final n in names) {
        if (a == n && i + 1 < args.length) return args[i + 1];
        if (a.startsWith('$n=')) return a.substring(n.length + 1);
      }
    }
    return null;
  }

  static String? _git(String name, List<String> args, Set<String> sensitive) {
    // `-c key=value` can point core.pager, core.fsmonitor and similar at any program.
    if (args.contains('-c') || args.any((a) => a.startsWith('--config-env') || a.startsWith('--exec-path='))) {
      return 'git -c sets configuration that can run programs';
    }
    final pos = _positionals(args, valueOptions: const {'-C', '--git-dir', '--work-tree', '--namespace'});
    if (pos.isEmpty) return null;
    final sub = pos.first;
    final rest = args.sublist(args.indexOf(sub) + 1);
    final restPos = _positionals(rest);
    switch (sub) {
      case 'status' ||
          'log' ||
          'show' ||
          'rev-parse' ||
          'ls-files' ||
          'ls-tree' ||
          'ls-remote' ||
          'blame' ||
          'describe' ||
          'shortlog' ||
          'cat-file' ||
          'rev-list' ||
          'grep' ||
          'whatchanged' ||
          'count-objects' ||
          'version':
        return null;
      case 'diff':
        return rest.any((a) => a.startsWith('--output')) ? 'git diff --output writes a file' : null;
      case 'branch':
        const changes = {
          '-d',
          '-D',
          '-m',
          '-M',
          '-c',
          '-C',
          '-f',
          '-u',
          '--delete',
          '--move',
          '--copy',
          '--force',
          '--set-upstream-to',
          '--unset-upstream',
          '--edit-description',
        };
        if (rest.any((a) => changes.contains(a.split('=').first))) return 'git branch changes branches';
        return restPos.isEmpty || rest.any((a) => a == '--list' || a == '-l') ? null : 'git branch creates a branch';
      case 'tag':
        return restPos.isEmpty || rest.any((a) => a == '-l' || a == '--list') ? null : 'git tag creates a tag';
      case 'remote':
        return restPos.isEmpty || const {'show', 'get-url'}.contains(restPos.first)
            ? null
            : 'git remote changes remotes';
      case 'stash':
        return restPos.isNotEmpty && const {'list', 'show'}.contains(restPos.first)
            ? null
            : 'git stash changes the working tree';
      case 'reflog':
        return restPos.isEmpty || restPos.first == 'show' ? null : 'git reflog changes the reflog';
      case 'worktree':
        return restPos.isNotEmpty && restPos.first == 'list' ? null : 'git worktree changes worktrees';
      case 'submodule':
        return restPos.isNotEmpty && restPos.first == 'status' ? null : 'git submodule changes submodules';
      case 'config':
        if (rest.any((a) => const {'--get', '--get-all', '--get-regexp', '--list', '-l'}.contains(a))) {
          sensitive.add('may print stored credentials');
          return null;
        }
        return 'git config changes configuration';
    }
    return 'git $sub is not known to be read-only';
  }
}

// ------------------------------------------------------------------- lexer

class _Lexed {
  final commands = <List<String>>[];
  final problems = <String>[];
  final reads = <String>[];
  final writes = <String>[];
}

/// Splits a POSIX shell command line into simple commands and notes every
/// construct that prevents calling it read-only.
_Lexed _lex(String input) {
  final out = _Lexed();
  var words = <String>[];
  final word = StringBuffer();
  var inWord = false;
  var quoted = false;
  String? redirect; // 'read' or 'write' while waiting for a target

  void endWord() {
    if (!inWord) return;
    final w = word.toString();
    word.clear();
    inWord = false;
    quoted = false;
    if (redirect != null) {
      (redirect == 'read' ? out.reads : out.writes).add(w);
      redirect = null;
    } else {
      words.add(w);
    }
  }

  void endCommand() {
    endWord();
    if (words.isNotEmpty) out.commands.add(words);
    words = [];
  }

  var i = 0;
  String? peek(int k) => i + k < input.length ? input[i + k] : null;

  while (i < input.length) {
    final c = input[i];
    switch (c) {
      case ' ' || '\t' || '\r':
        endWord();
        i++;
      case '\n' || ';':
        endCommand();
        i++;
      case '&':
        if (peek(1) == '&') {
          endCommand();
          i += 2;
        } else if (peek(1) == '>') {
          endWord();
          i += peek(2) == '>' ? 3 : 2;
          redirect = 'write';
        } else {
          out.problems.add('runs a command in the background');
          endCommand();
          i++;
        }
      case '|':
        endCommand();
        i += (peek(1) == '|' || peek(1) == '&') ? 2 : 1;
      case '>':
        // A file descriptor number directly before > (2>file) is not a word.
        if (inWord && !quoted && RegExp(r'^\d+$').hasMatch(word.toString())) {
          word.clear();
          inWord = false;
        } else {
          endWord();
        }
        i++;
        if (peek(0) == '>' || peek(0) == '|') i++;
        if (peek(0) == '&') {
          // >&1, >&2, >&- duplicate descriptors; no file is written.
          i++;
          while (i < input.length && RegExp(r'[0-9-]').hasMatch(input[i])) {
            i++;
          }
        } else if (peek(0) == '(') {
          out.problems.add('uses process substitution');
          i++;
        } else {
          redirect = 'write';
        }
      case '<':
        if (inWord && !quoted && RegExp(r'^\d+$').hasMatch(word.toString())) {
          word.clear();
          inWord = false;
        } else {
          endWord();
        }
        if (peek(1) == '<') {
          out.problems.add('uses a here-document');
          i += 2;
        } else if (peek(1) == '(') {
          out.problems.add('uses process substitution');
          i += 2;
        } else if (peek(1) == '&') {
          i += 2;
          while (i < input.length && RegExp(r'[0-9-]').hasMatch(input[i])) {
            i++;
          }
        } else if (peek(1) == '>') {
          redirect = 'write';
          i += 2;
        } else {
          redirect = 'read';
          i++;
        }
      case '`':
        out.problems.add('uses command substitution');
        inWord = true;
        i++;
      case r'$':
        if (peek(1) == '(') out.problems.add('uses command substitution');
        word.write(c);
        inWord = true;
        i++;
      case '(' || ')':
        out.problems.add('uses a subshell');
        endCommand();
        i++;
      case "'":
        inWord = true;
        quoted = true;
        final end = input.indexOf("'", i + 1);
        if (end < 0) {
          out.problems.add('has an unterminated quote');
          word.write(input.substring(i + 1));
          i = input.length;
        } else {
          word.write(input.substring(i + 1, end));
          i = end + 1;
        }
      case '"':
        inWord = true;
        quoted = true;
        i++;
        var closed = false;
        while (i < input.length) {
          final d = input[i];
          if (d == '"') {
            closed = true;
            i++;
            break;
          }
          if (d == r'\' && i + 1 < input.length && r'$`"\'.contains(input[i + 1])) {
            word.write(input[i + 1]);
            i += 2;
            continue;
          }
          if (d == '`' || (d == r'$' && i + 1 < input.length && input[i + 1] == '(')) {
            out.problems.add('uses command substitution');
          }
          word.write(d);
          i++;
        }
        if (!closed) out.problems.add('has an unterminated quote');
      case r'\':
        if (i + 1 < input.length) {
          if (input[i + 1] != '\n') {
            word.write(input[i + 1]);
            inWord = true;
          }
          i += 2;
        } else {
          i++;
        }
      case '#' when !inWord:
        while (i < input.length && input[i] != '\n') {
          i++;
        }
      default:
        word.write(c);
        inWord = true;
        i++;
    }
  }
  endCommand();
  if (redirect != null) out.problems.add('has a redirection without a target');
  return out;
}
