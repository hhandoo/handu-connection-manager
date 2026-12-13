import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/core/security/command_policy.dart';
import 'package:handu_connection_manager/domain/entities/server_metrics.dart';
import 'package:handu_connection_manager/domain/services/linux_probe.dart';

List<String> lines(String s) => s.split('\n');

void main() {
  const nonce = 'abcdef1234567890';
  final all = ProbeSection.values.toSet();

  group('scripts', () {
    test('are read-only and read nothing secret, so a read-only server runs them', () {
      for (final script in [LinuxProbe.factsScript(nonce), LinuxProbe.snapshotScript(nonce, all)]) {
        final a = CommandPolicy.assess(script);
        expect(a.risk, CommandRisk.readOnly, reason: '${a.reasons}');
        expect(a.readsSecrets, isFalse, reason: '${a.sensitive}');
      }
      for (final section in ProbeSection.values) {
        expect(
          CommandPolicy.assess(LinuxProbe.snapshotScript(nonce, {section})).isReadOnly,
          isTrue,
          reason: '$section',
        );
      }
    });

    test('read only what is asked for, and never command lines, environments or serial numbers', () {
      final memory = LinuxProbe.snapshotScript(nonce, {ProbeSection.memory});
      expect(memory, contains('/proc/meminfo'));
      expect(memory, contains('/proc/uptime'), reason: 'rates are timed with the server clock');
      for (final other in ['/proc/stat', '/proc/[0-9]*/stat', 'df -P', '/proc/net/dev', 'hwmon']) {
        expect(memory, isNot(contains(other)));
      }
      final everything = '${LinuxProbe.factsScript(nonce)}\n${LinuxProbe.snapshotScript(nonce, all)}';
      for (final secret in ['cmdline', 'environ', 'product_serial', 'product_uuid', 'board_serial', 'shadow']) {
        expect(everything, isNot(contains(secret)));
      }
      expect(everything, contains('timeout 5 df'), reason: 'a hung network filesystem must not hang the probe');
    });

    test('refuse a nonce that would need quoting', () {
      for (final bad in ['short', "abc'; rm -rf /; echo '", 'ABCDEF1234567890', 'a' * 33]) {
        expect(() => LinuxProbe.factsScript(bad), throwsArgumentError, reason: bad);
        expect(() => LinuxProbe.snapshotScript(bad, all), throwsArgumentError, reason: bad);
      }
    });
  });

  group('sections', () {
    test('split at this poll\'s markers only; a forged marker is data', () {
      const output =
          'motd text before any marker\r\n'
          '@@hcm-$nonce:procstat\r\n'
          '1 (init) S 0\r\n'
          '@@hcm-0000000000000000:meminfo\r\n'
          '@@hcm-$nonce:end\r\n';
      final s = LinuxProbe.sections(output, nonce);
      expect(s.keys, ['procstat', 'end']);
      expect(s['procstat'], ['1 (init) S 0', '@@hcm-0000000000000000:meminfo']);
    });

    test('a snapshot without its end marker says it was cut short; missing parts are named', () {
      const output = '@@hcm-$nonce:uptime\n12.5 3.0\n@@hcm-$nonce:meminfo\n';
      final s = LinuxProbe.parseSnapshot(output, nonce, {ProbeSection.memory, ProbeSection.load}, at: DateTime(2026));
      expect(s.uptime, const Duration(milliseconds: 12500));
      expect(s.memory, isNull);
      expect(s.problems, contains('The answer was cut short.'));
      expect(s.problems, contains('Memory use could not be read.'));
      expect(s.problems, contains('The load average could not be read.'));
      expect(s.processes, isNull, reason: 'not asked for');
    });
  });

  group('cpu', () {
    test('/proc/stat with steal and guest columns; guest time is not counted twice', () {
      final cpu = LinuxProbe.parseCpu(
        lines('''
cpu  21287 0 3896 115057 1804 0 727 171 900 0
cpu0 5332 0 988 28907 300 0 279 43 0 0
cpu2 4579 0 963 29717 266 0 150 40 0 0
cpu1 6076 0 1058 27477 894 0 211 45 0 0
intr 1234 0 0'''),
      )!;
      expect(cpu.total.total, 21287 + 3896 + 115057 + 1804 + 727 + 171);
      expect(cpu.total.steal, 171);
      expect(cpu.total.idleAll, 115057 + 1804);
      expect(cpu.cores.map((c) => c.user), [5332, 6076, 4579], reason: 'in processor order');
    });

    test('old kernels with fewer columns, and junk', () {
      final cpu = LinuxProbe.parseCpu(lines('cpu 10 20 30 40\ncpu0 10 20 30 40\ncpux 1 2\ncpu1 a b c d'))!;
      expect((cpu.total.total, cpu.total.iowait, cpu.cores.length), (100, 0, 1));
      expect(LinuxProbe.parseCpu(lines('intr 1 2 3\nctxt 4')), isNull);
    });
  });

  group('memory, load, uptime', () {
    test('meminfo uses MemAvailable', () {
      final m = LinuxProbe.parseMeminfo(
        lines('''
MemTotal:       16473228 kB
MemFree:        13779380 kB
MemAvailable:   14747028 kB
Buffers:           43684 kB
Cached:          1128916 kB
SwapTotal:       2097148 kB
SwapFree:        1048574 kB
HugePages_Total:       0'''),
      )!;
      expect(m.total, 16473228 * 1024);
      expect(m.used, (16473228 - 14747028) * 1024);
      expect(m.swapUsed, (2097148 - 1048574) * 1024);
      expect(m.usedPercent, closeTo(10.48, 0.01));
    });

    test('meminfo before kernel 3.14 estimates what is available; no swap is not a percentage', () {
      final m = LinuxProbe.parseMeminfo(
        lines('MemTotal: 1000 kB\nMemFree: 100 kB\nBuffers: 50 kB\nCached: 250 kB\nSwapTotal: 0 kB\nSwapFree: 0 kB'),
      )!;
      expect(m.available, 400 * 1024);
      expect(m.swapPercent, isNull);
      expect(LinuxProbe.parseMeminfo(lines('MemFree: 1 kB')), isNull);
    });

    test('loadavg and uptime', () {
      final l = LinuxProbe.parseLoadavg('1.90 0.76 0.30 3/201 2633')!;
      expect((l.one, l.five, l.fifteen, l.running, l.tasks), (1.90, 0.76, 0.30, 3, 201));
      expect(LinuxProbe.parseLoadavg('1.0 2.0'), isNull);
      expect(LinuxProbe.parseLoadavg('1.0 x 2.0'), isNull);
      expect(LinuxProbe.parseUptime('357.38 1150.58'), const Duration(seconds: 357, milliseconds: 380));
      expect(LinuxProbe.parseUptime(''), isNull);
      expect(LinuxProbe.parseUptime('-1 0'), isNull);
    });
  });

  test('net/dev, including the old layout without a space after the colon', () {
    final n = LinuxProbe.parseNetDev(
      lines('''
Inter-|   Receive                                                |  Transmit
 face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls carrier compressed
    lo: 21917721   15728    0    0    0     0          0         0 21917721   15728    0    0    0     0       0          0
  eth0: 1690800    3597    1    2    0     0          0         0  6450280    3603    3    4    0     0       0          0
eth1:123 1 0 0 0 0 0 0 456 2 0 0 0 0 0 0'''),
    );
    expect(n.map((x) => x.name), ['lo', 'eth0', 'eth1']);
    final eth0 = n[1];
    expect((eth0.rxBytes, eth0.rxPackets, eth0.rxErrors, eth0.rxDropped), (1690800, 3597, 1, 2));
    expect((eth0.txBytes, eth0.txPackets, eth0.txErrors, eth0.txDropped), (6450280, 3603, 3, 4));
    expect((n[2].rxBytes, n[2].txBytes), (123, 456));
    expect(n.first.isLoopback, isTrue);
    expect(LinuxProbe.parsePhysicalInterfaces(['/sys/class/net/eth0/device', '/sys/class/net/eno1/device', 'junk']), {
      'eth0',
      'eno1',
    });
  });

  group('filesystems', () {
    test('df, inodes and types are joined by mount point; spaces in mount points survive', () {
      final fs = LinuxProbe.parseFilesystems(
        df: lines(r'''
Filesystem     1024-blocks     Used Available Capacity Mounted on
/dev/vda         264212084 13604684  58475904      19% /
tmpfs             16473228        0  16473228       0% /dev/shm
/dev/sdb1          1000000   500000    450000      53% /mnt/my disk
/dev/loop3           65536    65536         0     100% /snap/core/123
//nas/share name  2000000  1000000   1000000      50% /mnt/nas
/dev/vdc            328560   298000     23968      93% /srv
/dev/vdd             50060    33000     16040      68% /srv'''),
        inodes: lines('''
Filesystem       Inodes  IUsed    IFree IUse% Mounted on
/dev/vda       16777216 288236 16488980    2% /
/dev/sdb1             0      0        0     - /mnt/my disk
//nas/share name      -      -        -     - /mnt/nas'''),
        mounts: lines(r'''
/dev/vda / ext4 rw,relatime 0 0
tmpfs /dev/shm tmpfs rw,nosuid,nodev 0 0
/dev/sdb1 /mnt/my\040disk btrfs rw 0 0
/dev/loop3 /snap/core/123 squashfs ro 0 0
//nas/share\040name /mnt/nas cifs rw 0 0
/dev/vdc /srv ext4 rw 0 0
/dev/vdd /srv xfs rw 0 0'''),
      );
      expect(fs.map((f) => f.mountPoint), ['/', '/dev/shm', '/mnt/my disk', '/snap/core/123', '/mnt/nas', '/srv']);
      final root = fs.first;
      expect((root.device, root.type, root.sizeBytes, root.inodes), ('/dev/vda', 'ext4', 264212084 * 1024, 16777216));
      expect(root.usedPercent, closeTo(13604684 * 100 / (13604684 + 58475904), 1e-9));
      expect(root.inodesPercent, closeTo(288236 * 100 / 16777216, 1e-9));
      final disk = fs[2];
      expect((disk.type, disk.inodes, disk.inodesPercent), ('btrfs', null, null));
      expect(fs[4].device, '//nas/share name');
      expect((fs[5].device, fs[5].type), ('/dev/vdd', 'xfs'), reason: 'the later mount hides the earlier one');
      expect(fs.where((f) => f.isPseudo).map((f) => f.mountPoint), ['/dev/shm', '/snap/core/123']);
    });

    test('a mount point with a line break cannot carry a made-up row', () {
      // Someone mounted a FUSE filesystem at "/home/u/x", a line break, then
      // a row that would say /var is empty. /proc/mounts escapes the line
      // break but not a carriage return.
      const fake = '/dev/vdb 999 0 999 0% /var';
      const rows = '''
Filesystem 1024-blocks Used Available Capacity Mounted on
/dev/vda 1000 500 500 50% /
/dev/vdb 2000 1900 100 95% /var
me 100 50 50 50% ''';
      final cases = [
        // busybox prints the name as it is.
        (r'/home/u/x\012', '/home/u/x\n$fake', '/home/u/x?$fake'),
        // GNU df prints control characters as "?".
        (r'/home/u/x\012', '/home/u/x?$fake', '/home/u/x?$fake'),
        // busybox, with the carriage return that [LinuxProbe.sections] drops.
        ('/home/u/x\r\\012', '/home/u/x\n$fake', '/home/u/x??$fake'),
      ];
      for (final (inMounts, inDf, shown) in cases) {
        final fs = LinuxProbe.parseFilesystems(
          df: lines('$rows$inDf'),
          mounts: lines(
            '/dev/vda / ext4 rw 0 0\n/dev/vdb /var ext4 rw 0 0\n'
            'me $inMounts${fake.replaceAll(' ', r'\040')} fuse.evil rw 0 0',
          ),
        );
        expect(fs.map((f) => (f.mountPoint, f.usedBytes ~/ 1024)), [('/', 500), ('/var', 1900), (shown, 50)]);
        expect(fs.last.type, 'fuse.evil');
      }
    });

    test('rows for mount points that /proc/mounts does not list are dropped', () {
      final fs = LinuxProbe.parseFilesystems(
        df: lines('/dev/vda 1000 500 500 50% /\n/dev/vdz 10 1 9 10% /gone'),
        mounts: lines('/dev/vda / ext4 rw 0 0'),
      );
      expect(fs.map((f) => f.mountPoint), ['/']);
    });

    test('without /proc/mounts, memory filesystems are still recognised by their device name', () {
      final fs = LinuxProbe.parseFilesystems(
        df: lines('tmpfs 100 0 100 0% /run\noverlay 100 50 50 50% /\n/dev/vda1 10 5 5 50% /boot'),
      );
      expect(fs.map((f) => f.isPseudo), [true, false, false]);
      expect(LinuxProbe.unescapeMountField(r'/a\040b\011c\134d'), '/a b\tc\\d');
    });
  });

  test('os-release quoting', () {
    final os = LinuxProbe.parseOsRelease(
      lines(r'''
# comment
PRETTY_NAME="Debian GNU/Linux 13 (trixie)"
NAME='Debian GNU/Linux'
VERSION_ID="13"
ID=debian
QUOTED="say \"hi\" \$HOME \\ \`x\`"
lowercase=ignored
BROKEN'''),
    );
    expect(os['PRETTY_NAME'], 'Debian GNU/Linux 13 (trixie)');
    expect(os['NAME'], 'Debian GNU/Linux');
    expect((os['VERSION_ID'], os['ID']), ('13', 'debian'));
    expect(os['QUOTED'], r'say "hi" $HOME \ `x`');
    expect(os.containsKey('lowercase'), isFalse);
  });

  test('cpuinfo on x86 and on a Raspberry Pi', () {
    final x86 = LinuxProbe.parseCpuInfo(
      lines(
        'processor\t: 0\nmodel name\t: Intel(R)  Xeon(R)   Processor\nprocessor\t: 1\nmodel name\t: Intel(R) Xeon(R) Processor',
      ),
    );
    expect((x86.model, x86.processors), ('Intel(R) Xeon(R) Processor', 2));
    final pi = LinuxProbe.parseCpuInfo(
      lines('processor\t: 0\nprocessor\t: 1\nHardware\t: BCM2835\nModel\t\t: Raspberry Pi 4 Model B Rev 1.4'),
    );
    expect((pi.model, pi.processors), ('Raspberry Pi 4 Model B Rev 1.4', 2));
  });

  group('temperatures', () {
    test('hwmon sensors with labels, in natural order; faulty readings dropped', () {
      final t = LinuxProbe.parseTemperatures(
        hwmon: lines('''
/sys/class/hwmon/hwmon10/name:nvme
/sys/class/hwmon/hwmon10/temp1_input:38850
/sys/class/hwmon/hwmon2/name:coretemp
/sys/class/hwmon/hwmon2/temp2_input:45000
/sys/class/hwmon/hwmon2/temp1_input:47000
/sys/class/hwmon/hwmon2/temp1_label:Package id 0
/sys/class/hwmon/hwmon3/name:broken
/sys/class/hwmon/hwmon3/temp1_input:-273150
/sys/class/hwmon/hwmon3/temp2_input:255000'''),
        thermal: lines('/sys/class/thermal/thermal_zone0/type:acpitz\n/sys/class/thermal/thermal_zone0/temp:40000'),
      );
      expect(t.map((x) => (x.source, x.label, x.celsius)), [
        ('coretemp', 'Package id 0', 47.0),
        ('coretemp', 'coretemp', 45.0),
        ('nvme', 'nvme', 38.85),
      ]);
    });

    test('thermal zones when there is no hwmon sensor', () {
      final t = LinuxProbe.parseTemperatures(
        thermal: lines('''
/sys/class/thermal/thermal_zone10/type:soc
/sys/class/thermal/thermal_zone10/temp:51000
/sys/class/thermal/thermal_zone1/type:cpu-thermal
/sys/class/thermal/thermal_zone1/temp:48312'''),
      );
      expect(t.map((x) => (x.label, x.celsius)), [('cpu-thermal', 48.312), ('soc', 51.0)]);
      expect(LinuxProbe.parseTemperatures(), isEmpty);
    });
  });

  test('processes: names with spaces and parentheses, owners, short lines', () {
    String stat(int pid, String name, {int utime = 10, int stime = 5, int start = 100, int rss = 250, int ppid = 1}) =>
        '$pid ($name) S $ppid $pid $pid 0 -1 4194560 1000 0 0 0 $utime $stime 0 0 20 0 3 0 $start 104857600 $rss '
        '18446744073709551615 1 1 0 0 0 0 0 0 0 0 0 0 17 1 0 0 0 0 0';
    final p = LinuxProbe.parseProcesses(
      [
        stat(1, 'systemd'),
        stat(42, 'tmux: server'),
        stat(43, 'a) S 1 (b'),
        stat(44, '(sd-pam)'),
        stat(42, 'duplicate'),
        '45 (short) S 1 2 3',
        'garbage',
      ],
      owners: ['0 /proc/1', '1000 /proc/42', '1000 /proc/43', 'x /proc/44'],
    );
    expect(p.map((x) => (x.pid, x.name)), [(1, 'systemd'), (42, 'tmux: server'), (43, 'a) S 1 (b'), (44, '(sd-pam)')]);
    final tmux = p[1];
    expect((tmux.ppid, tmux.state, tmux.cpuTicks, tmux.threads), (1, 'S', 15, 3));
    expect((tmux.startTicks, tmux.virtualBytes, tmux.rssPages, tmux.uid), (100, 104857600, 250, 1000));
    expect(p.last.uid, isNull);
  });

  test('processes: a name with line breaks cannot pass for another process or push one out', () {
    String stat(int pid, String name, {int utime = 10}) =>
        '$pid ($name) S 1 $pid $pid 0 -1 4194560 1000 0 0 0 $utime 5 0 0 20 0 3 0 100 104857600 250 '
        '18446744073709551615 1 1 0 0 0 0 0 0 0 0 0 0 17 1 0 0 0 0 0';
    // Any program can rename itself; /proc/4272/stat is then two lines, the
    // second like process 7's, and comes before /proc/7/stat.
    final p = LinuxProbe.parseProcesses([
      ...lines(stat(4272, 'x\n7 (fake', utime: 99)),
      stat(7, 'real'),
      ...lines(stat(4273, 'y) S 1 2 3\n8 (z')),
      stat(8, 'eight'),
      ...lines(stat(4274, '\n\n\n')),
    ]);
    expect(p.map((x) => (x.pid, x.name)), [
      (4272, 'x?7 (fake'),
      (7, 'real'),
      (4273, 'y) S 1 2 3?8 (z'),
      (8, 'eight'),
      (4274, '???'),
    ]);
    expect(p.first.cpuTicks, 99 + 5);
    final rlo = String.fromCharCode(0x202e);
    expect(LinuxProbe.parseProcesses([stat(9, 'a${rlo}fdp.exe')]).single.name, 'a?fdp.exe');
  });

  group('facts', () {
    String factsOutput(String uname, {String extra = ''}) => [
      '@@hcm-$nonce:uname',
      uname,
      '@@hcm-$nonce:os',
      'PRETTY_NAME="Ubuntu 24.04.5 LTS"',
      'ID=ubuntu',
      'VERSION_ID="24.04"',
      '@@hcm-$nonce:cpuinfo',
      'processor\t: 0',
      'model name\t: Intel(R) Xeon(R) Processor @ 2.30GHz',
      'processor\t: 1',
      '@@hcm-$nonce:nproc',
      '4',
      '@@hcm-$nonce:pagesize',
      '16384',
      '@@hcm-$nonce:clktck',
      '250',
      '@@hcm-$nonce:dmi',
      '/sys/class/dmi/id/sys_vendor:QEMU',
      '/sys/class/dmi/id/product_name:Standard PC (Q35 + ICH9, 2009)',
      '/sys/class/dmi/id/board_vendor:To be filled by O.E.M.',
      '/sys/class/dmi/id/board_name:Default string',
      '/sys/class/dmi/id/bios_version:1.16.3',
      '@@hcm-$nonce:users',
      'root:0',
      'deploy:1000',
      'broken',
      extra,
      '@@hcm-$nonce:end',
    ].join('\n');

    test('a Linux server', () {
      final f = LinuxProbe.parseFacts(factsOutput('Linux web-1 6.8.0-45-generic x86_64'), nonce);
      expect(f.isLinux, isTrue);
      expect((f.hostname, f.kernelRelease, f.machine), ('web-1', '6.8.0-45-generic', 'x86_64'));
      expect((f.osName, f.osId, f.osVersion), ('Ubuntu 24.04.5 LTS', 'ubuntu', '24.04'));
      expect(f.systemLabel, 'Ubuntu 24.04.5 LTS (Linux 6.8.0-45-generic, x86_64)');
      expect(
        (f.cpuModel, f.cpuCount, f.pageSize, f.clockTicks),
        ('Intel(R) Xeon(R) Processor @ 2.30GHz', 4, 16384, 250),
      );
      expect((f.vendor, f.product, f.board, f.biosVersion), ('QEMU', 'Standard PC (Q35 + ICH9, 2009)', '', '1.16.3'));
      expect(f.hardwareLabel, 'QEMU Standard PC (Q35 + ICH9, 2009)');
      expect(f.users, {0: 'root', 1000: 'deploy'});
    });

    test('other systems and silence are told apart from Linux', () {
      expect(LinuxProbe.parseFacts(factsOutput('FreeBSD fw 14.1-RELEASE amd64'), nonce).kernelName, 'FreeBSD');
      expect(LinuxProbe.parseFacts(factsOutput('FreeBSD fw 14.1-RELEASE amd64'), nonce).isLinux, isFalse);
      final none = LinuxProbe.parseFacts("'sh' is not recognized as an internal or external command", nonce);
      expect((none.kernelName, none.isLinux, none.cpuCount, none.pageSize), ('', false, 0, 4096));
    });
  });
}
