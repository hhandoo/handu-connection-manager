import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Telnet command bytes (RFC 854) used by [FakeTelnetServer].
abstract final class Telnet {
  static const iac = 255;
  static const dont = 254;
  static const doo = 253;
  static const wont = 252;
  static const will = 251;
  static const sb = 250;
  static const se = 240;

  static const echo = 1;
  static const suppressGoAhead = 3;
  static const terminalType = 24;
  static const naws = 31;
}

/// A negotiation the client sent: `IAC <command> <option>`.
typedef TelnetNegotiation = (int command, int option);

/// A small Telnet server for tests. On connect it asks for the terminal
/// type and window size, offers to echo and to suppress go-ahead, then
/// shows `login:` and `Password:` prompts and a `$ ` prompt that answers
/// `echo <text>` with `<text>`. It records what the client negotiated and
/// every line it typed (without Telnet commands).
class FakeTelnetServer {
  FakeTelnetServer._(this._server) {
    _server.listen(_accept);
  }

  final ServerSocket _server;
  final _clients = <Socket>{};

  int get port => _server.port;

  /// Negotiations the clients sent, in order.
  final negotiations = <TelnetNegotiation>[];

  /// Window sizes reported through NAWS, as (columns, rows).
  final windowSizes = <(int, int)>[];

  /// Terminal types reported through TERMINAL-TYPE IS.
  final terminalTypes = <String>[];

  /// Lines typed, without line endings or Telnet commands.
  final lines = <String>[];

  /// The username and password given at the prompts.
  String? user;
  String? password;

  static Future<FakeTelnetServer> start() async =>
      FakeTelnetServer._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0));

  void _accept(Socket client) {
    _clients.add(client);
    // A client that goes away mid-write is no error of the server's.
    client.done.ignore();
    client.add([
      Telnet.iac, Telnet.doo, Telnet.terminalType, //
      Telnet.iac, Telnet.doo, Telnet.naws,
      Telnet.iac, Telnet.will, Telnet.echo,
      Telnet.iac, Telnet.will, Telnet.suppressGoAhead,
    ]);
    client.write('login: ');
    final parser = _Parser(this, client);
    client.listen(parser.feed, onDone: () => _clients.remove(client), onError: (Object _) => client.destroy());
  }

  void _line(Socket client, String line) {
    lines.add(line);
    if (user == null) {
      user = line;
      client.write('\r\nPassword: ');
    } else if (password == null) {
      password = line;
      client.write('\r\nWelcome\r\n\$ ');
    } else if (line.startsWith('echo ')) {
      client.write('\r\n${line.substring(5)}\r\n\$ ');
    } else if (line == 'exit') {
      client.write('\r\nbye\r\n');
      unawaited(client.close());
    } else {
      client.write('\r\n\$ ');
    }
  }

  Future<void> close() async {
    await _server.close();
    for (final c in List.of(_clients)) {
      c.destroy();
    }
  }
}

class _Parser {
  _Parser(this.server, this.client);
  final FakeTelnetServer server;
  final Socket client;
  final _line = BytesBuilder();
  final _sub = BytesBuilder();
  // 0 data, 1 after IAC, 2 after IAC+verb, 3 in SB, 4 in SB after IAC.
  int _state = 0;
  int _verb = 0;

  void feed(Uint8List chunk) {
    for (final b in chunk) {
      switch (_state) {
        case 0:
          if (b == Telnet.iac) {
            _state = 1;
          } else if (b == 13 || b == 10) {
            // CR LF, CR NUL or a bare LF end a line; the second byte of a
            // pair arrives on an empty line and is dropped.
            if (_line.isNotEmpty) server._line(client, utf8.decode(_line.takeBytes(), allowMalformed: true));
          } else if (b != 0) {
            _line.addByte(b);
          }
        case 1:
          if (b == Telnet.sb) {
            _state = 3;
          } else if (b >= Telnet.will && b <= Telnet.dont) {
            _verb = b;
            _state = 2;
          } else {
            if (b == Telnet.iac) _line.addByte(b);
            _state = 0;
          }
        case 2:
          server.negotiations.add((_verb, b));
          if (_verb == Telnet.will && b == Telnet.terminalType) {
            // Ask for it: IAC SB TERMINAL-TYPE SEND IAC SE.
            client.add([Telnet.iac, Telnet.sb, Telnet.terminalType, 1, Telnet.iac, Telnet.se]);
          }
          _state = 0;
        case 3:
          if (b == Telnet.iac) {
            _state = 4;
          } else {
            _sub.addByte(b);
          }
        case 4:
          if (b == Telnet.se) {
            _subnegotiation(_sub.takeBytes());
            _state = 0;
          } else {
            _sub.addByte(b);
            _state = 3;
          }
      }
    }
  }

  void _subnegotiation(Uint8List data) {
    if (data.isEmpty) return;
    if (data[0] == Telnet.naws && data.length >= 5) {
      server.windowSizes.add((data[1] << 8 | data[2], data[3] << 8 | data[4]));
    } else if (data[0] == Telnet.terminalType && data.length >= 2 && data[1] == 0) {
      server.terminalTypes.add(ascii.decode(data.sublist(2), allowInvalid: true));
    }
  }
}
