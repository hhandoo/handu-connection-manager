import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/endpoint.dart';
import 'package:handu_link/features/terminal/backends/line_text.dart';
import 'package:handu_link/features/terminal/backends/telnet/telnet_codec.dart';

const iac = TelnetCode.iac;
const will = TelnetCode.will;
const wont = TelnetCode.wont;
const doo = TelnetCode.doo;
const dont = TelnetCode.dont;
const sb = TelnetCode.sb;
const se = TelnetCode.se;

void main() {
  late List<List<int>> sent;
  late TelnetCodec codec;
  List<int> all() => [for (final s in sent) ...s];

  setUp(() {
    sent = [];
    codec = TelnetCodec(send: sent.add);
  });

  group('negotiation', () {
    test('accepts the options it supports and answers once', () {
      codec.receive([iac, will, TelnetCode.echo, iac, will, TelnetCode.suppressGoAhead]);
      expect(sent, [
        [iac, doo, TelnetCode.echo],
        [iac, doo, TelnetCode.suppressGoAhead],
      ]);
      expect(codec.serverEchoes, isTrue);
      expect(codec.remoteEnabled(TelnetCode.suppressGoAhead), isTrue);

      // A repeated WILL is not answered again: no loop (RFC 1143).
      sent.clear();
      codec.receive([iac, will, TelnetCode.echo]);
      expect(sent, isEmpty);
    });

    test('refuses NEW-ENVIRON, TERMINAL-SPEED, X-DISPLAY-LOCATION and LINEMODE', () {
      codec.receive([
        iac, doo, TelnetCode.newEnviron, //
        iac, doo, TelnetCode.terminalSpeed,
        iac, doo, TelnetCode.xDisplayLocation,
        iac, doo, TelnetCode.linemode,
        iac, will, TelnetCode.linemode,
      ]);
      expect(sent, [
        [iac, wont, TelnetCode.newEnviron],
        [iac, wont, TelnetCode.terminalSpeed],
        [iac, wont, TelnetCode.xDisplayLocation],
        [iac, wont, TelnetCode.linemode],
        [iac, dont, TelnetCode.linemode],
      ]);
      expect(codec.localEnabled(TelnetCode.newEnviron), isFalse);
      // A NEW-ENVIRON SEND gets nothing back.
      sent.clear();
      codec.receive([iac, sb, TelnetCode.newEnviron, 1, iac, se]);
      expect(sent, isEmpty);
    });

    test('a refused option asked again is refused again, without a loop', () {
      codec.receive([iac, doo, TelnetCode.newEnviron]);
      codec.receive([iac, dont, TelnetCode.newEnviron]);
      codec.receive([iac, doo, TelnetCode.newEnviron]);
      expect(sent, [
        [iac, wont, TelnetCode.newEnviron],
        [iac, wont, TelnetCode.newEnviron],
      ]);
    });

    test('WONT turns a server option off and is acknowledged once', () {
      codec.receive([iac, will, TelnetCode.echo]);
      sent.clear();
      codec.receive([iac, wont, TelnetCode.echo]);
      expect(sent, [
        [iac, dont, TelnetCode.echo],
      ]);
      expect(codec.serverEchoes, isFalse);
      sent.clear();
      codec.receive([iac, wont, TelnetCode.echo]);
      expect(sent, isEmpty);
    });

    test('asking: our request and the answer settle without a second request', () {
      final changes = <(TelnetSide, int, bool)>[];
      codec = TelnetCodec(send: sent.add, onOptionChanged: (s, o, e) => changes.add((s, o, e)));
      codec.requestRemote(TelnetCode.echo, true);
      codec.requestRemote(TelnetCode.echo, true);
      expect(sent, [
        [iac, doo, TelnetCode.echo],
      ]);
      codec.receive([iac, will, TelnetCode.echo]);
      expect(sent, hasLength(1), reason: 'the WILL answers our DO');
      expect(changes, [(TelnetSide.remote, TelnetCode.echo, true)]);

      // Refused: the state goes back to no, nothing more is sent.
      codec.requestLocal(TelnetCode.binary, true);
      codec.receive([iac, dont, TelnetCode.binary]);
      expect(codec.localEnabled(TelnetCode.binary), isFalse);
      expect(sent.last, [iac, will, TelnetCode.binary]);
    });

    test('a change back queued while waiting is sent once the answer comes', () {
      codec.requestRemote(TelnetCode.echo, true);
      codec.requestRemote(TelnetCode.echo, false); // queued
      codec.receive([iac, will, TelnetCode.echo]);
      expect(sent, [
        [iac, doo, TelnetCode.echo],
        [iac, dont, TelnetCode.echo],
      ]);
      codec.receive([iac, wont, TelnetCode.echo]);
      expect(codec.serverEchoes, isFalse);
      expect(sent, hasLength(2));
    });
  });

  group('data', () {
    test('IAC IAC from the server is one 0xFF byte; commands are removed', () {
      final out = codec.receive([65, iac, iac, 66, iac, TelnetCode.nop, 67, iac, TelnetCode.goAhead]);
      expect(out, [65, 0xff, 66, 67]);
    });

    test('a command split across reads is put back together', () {
      expect(codec.receive([72, iac]), [72]);
      expect(codec.receive([will]), isEmpty);
      expect(codec.receive([TelnetCode.echo, 73]), [73]);
      expect(codec.serverEchoes, isTrue);
    });

    test('CR NUL is a bare carriage return; CR LF stays', () {
      expect(codec.receive([13, 0, 65, 13, 10]), [13, 65, 13, 10]);
      // Split across reads.
      expect(codec.receive([66, 13]), [66, 13]);
      expect(codec.receive([0, 67]), [67]);
    });

    test('typed 0xFF is doubled, and a lone CR becomes CR NUL', () {
      expect(codec.encode([65, 0xff, 66]), [65, 0xff, 0xff, 66]);
      expect(codec.encode([13]), [13, 0]);
      expect(codec.encode([13, 10]), [13, 10]);
      expect(codec.encode([13, 65]), [13, 0, 65]);
    });

    test('in BINARY a lone CR is sent as it is', () {
      codec.receive([iac, doo, TelnetCode.binary]);
      expect(codec.localEnabled(TelnetCode.binary), isTrue);
      expect(codec.encode([13]), [13]);
    });
  });

  group('subnegotiation', () {
    test('TERMINAL-TYPE cycles through the list and starts again (RFC 1091)', () {
      codec.receive([iac, doo, TelnetCode.terminalType]);
      sent.clear();
      List<String> types(int n) {
        final out = <String>[];
        for (var i = 0; i < n; i++) {
          sent.clear();
          codec.receive([iac, sb, TelnetCode.terminalType, TelnetCode.ttypeSend, iac, se]);
          final bytes = sent.single;
          expect(bytes.sublist(0, 4), [iac, sb, TelnetCode.terminalType, TelnetCode.ttypeIs]);
          expect(bytes.sublist(bytes.length - 2), [iac, se]);
          out.add(String.fromCharCodes(bytes.sublist(4, bytes.length - 2)));
        }
        return out;
      }

      expect(types(5), ['XTERM-256COLOR', 'XTERM', 'VT100', 'VT100', 'XTERM-256COLOR']);
    });

    test('TERMINAL-TYPE is not sent before the option is agreed', () {
      codec.receive([iac, sb, TelnetCode.terminalType, TelnetCode.ttypeSend, iac, se]);
      expect(sent, isEmpty);
    });

    test('a subnegotiation split across reads is read whole', () {
      codec.receive([iac, doo, TelnetCode.terminalType]);
      sent.clear();
      expect(codec.receive([iac, sb]), isEmpty);
      expect(codec.receive([TelnetCode.terminalType]), isEmpty);
      expect(codec.receive([TelnetCode.ttypeSend, iac]), isEmpty);
      expect(codec.receive([se, 65]), [65]);
      expect(sent, hasLength(1));
    });

    test('NAWS is sent once agreed, again on a resize, never for the same size', () {
      codec.setWindowSize(80, 24);
      expect(sent, isEmpty, reason: 'not agreed yet');
      codec.receive([iac, doo, TelnetCode.naws]);
      expect(sent, [
        [iac, will, TelnetCode.naws],
        [iac, sb, TelnetCode.naws, 0, 80, 0, 24, iac, se],
      ]);
      sent.clear();
      codec.setWindowSize(80, 24);
      expect(sent, isEmpty);
      codec.setWindowSize(132, 50);
      expect(sent, [
        [iac, sb, TelnetCode.naws, 0, 132, 0, 50, iac, se],
      ]);
    });

    test('NAWS doubles a 0xFF in the size', () {
      codec.receive([iac, doo, TelnetCode.naws]);
      sent.clear();
      codec.setWindowSize(255, 0x1ff);
      expect(sent.single, [iac, sb, TelnetCode.naws, 0, 0xff, 0xff, 0x01, 0xff, 0xff, iac, se]);
    });

    test('an overlong subnegotiation is dropped without growing', () {
      codec.receive([iac, doo, TelnetCode.terminalType]);
      sent.clear();
      final out = codec.receive([
        iac, sb, TelnetCode.terminalType, TelnetCode.ttypeSend, //
        ...List.filled(TelnetCodec.maxSubnegotiation + 10, 7),
        iac, se, 66,
      ]);
      expect(out, [66]);
      expect(sent, isEmpty);
    });
  });

  group('line text', () {
    test('the Enter key becomes what the line expects', () {
      expect(LineText(enterKey: EnterKey.crlf).encode('ls\r'), 'ls\r\n'.codeUnits);
      expect(LineText(enterKey: EnterKey.lf).encode('a\r'), 'a\n'.codeUnits);
      expect(LineText(enterKey: EnterKey.cr).encode('a\r'), 'a\r'.codeUnits);
    });

    test('characters a character set cannot hold are sent as ?', () {
      expect(LineText(enterKey: EnterKey.cr, encoding: 'us-ascii').encode('é€'), [0x3f, 0x3f]);
      expect(LineText(enterKey: EnterKey.cr, encoding: 'iso-8859-1').encode('é€'), [0xe9, 0x3f]);
      expect(LineText(enterKey: EnterKey.cr).encode('é'), [0xc3, 0xa9]);
    });

    test('a UTF-8 character split across reads is decoded whole', () async {
      final out = await Stream.fromIterable([
        [0xc3],
        [0xa9, 0x41],
      ]).transform(LineText(enterKey: EnterKey.cr).decoder()).join();
      expect(out, 'éA');
    });

    test('the local echo moves Enter to the next line', () {
      expect(LineText.echo('ab\r'), 'ab\r\n');
    });
  });
}
