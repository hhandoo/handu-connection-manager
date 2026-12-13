import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/server_monitoring/monitor_export.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 13, 14, 5);
  final samples = [
    MetricSample(
      connectionId: 'web',
      at: t0,
      cpuPercent: 12.5,
      memoryUsed: 3 << 30,
      memoryTotal: 8 << 30,
      swapUsed: 0,
      swapTotal: 1 << 30,
      load1: 0.5,
      load5: 0.4,
      load15: 0.3,
      networkRx: 1024,
      networkTx: 512.25,
      extra: const {
        'ioWaitPercent': 1.5,
        'temperatureMax': 61,
        'uptimeSeconds': 3600,
        'filesystems': [
          {'mount': '/', 'used': 40, 'size': 100},
        ],
      },
    ),
    MetricSample(connectionId: 'web', at: t0.add(const Duration(minutes: 1)), cpuPercent: 37.5),
  ];

  test('CSV: a header, one row per sample, UTC times, empty cells for figures not read', () {
    final csv = MonitorExport.csv(samples);
    final lines = csv.split('\r\n');
    expect(lines.first, startsWith('time,cpu_percent,io_wait_percent,steal_percent,memory_used_bytes'));
    expect(
      lines[1],
      '2026-12-13T14:05:00.000Z,12.500,1.500,,3221225472,8589934592,0,1073741824,0.500,0.400,0.300,1024,'
      '512.250,61,3600',
    );
    expect(lines[2], '2026-12-13T14:06:00.000Z,37.500,,,,,,,,,,,,,');
    expect(lines[3], isEmpty, reason: 'every row ends with a line break');
    // Every cell is a number or a time: nothing a spreadsheet would run.
    for (final cell in lines.skip(1).expand((l) => l.split(','))) {
      expect(cell, matches(RegExp(r'^$|^[0-9][0-9TZ:.\-]*$')));
    }
  });

  test('JSON: figures by name, disks included, nothing that was not read', () {
    final out = jsonDecode(
      MonitorExport.json(server: 'web-1', samples: samples, live: false, exportedAt: t0),
    ) as Map<String, Object?>;
    expect(out['server'], 'web-1');
    expect(out['kind'], contains('one a minute'));
    final rows = (out['samples']! as List<Object?>).cast<Map<String, Object?>>();
    expect(rows.first['cpuPercent'], 12.5);
    expect(rows.first['filesystems'], [
      {'mount': '/', 'usedBytes': 40, 'sizeBytes': 100},
    ]);
    expect(rows.last.keys, ['time', 'cpuPercent']);
  });

  test('JSON: a server name cannot carry control characters into the file', () {
    final esc = String.fromCharCode(0x1b), rlo = String.fromCharCode(0x202e);
    final out = jsonDecode(
      MonitorExport.json(server: 'web$esc[2J$rlo-1', samples: const [], live: true),
    ) as Map<String, Object?>;
    expect(out['server'], 'web?[2J?-1');
  });

  test('Markdown: lowest, average and highest of each figure that was read', () {
    final md = MonitorExport.markdown(server: 'web_1 *prod*', samples: samples, live: true);
    expect(md, startsWith('# web\\_1 \\*prod\\*: monitoring summary'));
    expect(md, contains('| CPU | 13% | 25% | 38% |'));
    expect(md, contains('| Memory used | 38% | 38% | 38% |'));
    expect(md, isNot(contains('Steal')), reason: 'never read');
    expect(md, contains('2 live readings'));
    expect(MonitorExport.markdown(server: 'x', samples: const [], live: true), contains('No figures in this period.'));
  });

  test('live readings become one sample each, with what each reading had', () {
    final reading = ServerReading(
      snapshot: ProbeSnapshot(
        at: t0,
        uptime: const Duration(hours: 2),
        memory: const MemoryInfo(total: 100, available: 40),
        temperatures: const [
          Temperature(source: 'a', label: 'a', celsius: 50),
          Temperature(source: 'b', label: 'b', celsius: 70),
        ],
      ),
      cpuPercent: 10,
      stealPercent: 2,
    );
    final s = MonitorExport.fromReadings('web', [reading]).single;
    expect(s.cpuPercent, 10);
    expect(s.memoryUsed, 60);
    expect(s.extra, {'stealPercent': 2.0, 'uptimeSeconds': 7200, 'temperatureMax': 70.0});
  });

  test('file names name the server and the time, without characters file systems refuse', () {
    final name = MonitorExport.fileName('web/1: "prod"', DateTime(2026, 12, 13, 14, 5), MonitorExportFormat.csv);
    expect(name, 'web-1- -prod- 2026-12-13 1405.csv');
    expect(MonitorExport.fileName('', DateTime(2026), MonitorExportFormat.json), startsWith('server '));
  });
}
