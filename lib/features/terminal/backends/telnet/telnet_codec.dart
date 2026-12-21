import 'dart:convert';
import 'dart:typed_data';

/// Telnet command and option codes (RFC 854, 855 and the option RFCs).
abstract final class TelnetCode {
  static const se = 240;
  static const nop = 241;
  static const dataMark = 242;
  static const breakCode = 243;
  static const goAhead = 249;
  static const sb = 250;
  static const will = 251;
  static const wont = 252;
  static const doo = 253;
  static const dont = 254;
  static const iac = 255;

  /// RFC 856.
  static const binary = 0;

  /// RFC 857.
  static const echo = 1;

  /// RFC 858.
  static const suppressGoAhead = 3;

  /// RFC 1091.
  static const terminalType = 24;

  /// RFC 1073.
  static const naws = 31;

  /// RFC 1079.
  static const terminalSpeed = 32;

  /// RFC 1184.
  static const linemode = 34;

  /// RFC 1096.
  static const xDisplayLocation = 35;

  /// RFC 1572. Refused: it would send this computer's environment.
  static const newEnviron = 39;

  /// TERMINAL-TYPE subnegotiation verbs.
  static const ttypeIs = 0;
  static const ttypeSend = 1;
}

/// Which side an option is about: `him` (the server does it) or `us` (this
/// client does it).
enum TelnetSide { remote, local }

/// The RFC 1143 state of one side of one option.
enum _Q { no, yes, wantNo, wantYes }

class _OptionState {
  _Q state = _Q.no;

  /// The "opposite" queue bit: a change back was asked for while waiting.
  bool queued = false;
}

/// A Telnet protocol engine with no I/O of its own (RFC 854), negotiating
/// options by the Q method of RFC 1143, so two ends can never loop.
///
/// Feed what the server sent to [receive]; it returns the application data
/// and hands every reply to [send]. Encode what the user typed with
/// [encode], and report the screen size with [setWindowSize].
///
/// Options accepted:
/// * the server may ECHO, SUPPRESS-GO-AHEAD and send BINARY;
/// * this client does TERMINAL-TYPE (XTERM-256COLOR, then XTERM, then
///   VT100, RFC 1091 cycling), NAWS (window size), SUPPRESS-GO-AHEAD and
///   BINARY.
///
/// Everything else is refused, in particular NEW-ENVIRON (it would send
/// this computer's environment), TERMINAL-SPEED, X-DISPLAY-LOCATION and
/// LINEMODE.
class TelnetCodec {
  TelnetCodec({required this.send, this.onOptionChanged, this.terminalTypes = defaultTerminalTypes})
    : assert(terminalTypes.isNotEmpty);

  /// Bytes to send to the server: negotiation replies and subnegotiations.
  final void Function(List<int> bytes) send;

  /// Hears an option turning on or off on either side.
  final void Function(TelnetSide side, int option, bool enabled)? onOptionChanged;

  /// Offered in turn each time the server asks (RFC 1091).
  final List<String> terminalTypes;

  static const defaultTerminalTypes = ['XTERM-256COLOR', 'XTERM', 'VT100'];

  /// Options the server may turn on.
  static const acceptedRemote = {TelnetCode.echo, TelnetCode.suppressGoAhead, TelnetCode.binary};

  /// Options this client turns on when asked.
  static const acceptedLocal = {
    TelnetCode.terminalType,
    TelnetCode.naws,
    TelnetCode.suppressGoAhead,
    TelnetCode.binary,
  };

  /// A subnegotiation longer than this is dropped: no option we accept
  /// needs more, and a server must not make us buffer without end.
  static const maxSubnegotiation = 1024;

  final _remote = <int, _OptionState>{};
  final _local = <int, _OptionState>{};

  // Receive parser state.
  _Parse _state = _Parse.data;
  int _verb = 0;
  final _sub = BytesBuilder(copy: false);
  bool _subOverflow = false;
  bool _lastWasCr = false;

  int _ttypeIndex = 0;
  (int, int)? _windowSize;

  /// Whether the server has agreed to do [option].
  bool remoteEnabled(int option) => _remote[option]?.state == _Q.yes;

  /// Whether this client does [option].
  bool localEnabled(int option) => _local[option]?.state == _Q.yes;

  /// Whether the server echoes what is typed.
  bool get serverEchoes => remoteEnabled(TelnetCode.echo);

  /// Turns the server's [option] on or off from this end (RFC 1143
  /// "asking him"). Nothing is sent when it is already so or a change is
  /// already under way.
  void requestRemote(int option, bool enable) =>
      _ask(_stateOf(_remote, option), enable, TelnetCode.doo, TelnetCode.dont, option);

  /// Offers or withdraws this client's [option] (RFC 1143 "asking us").
  void requestLocal(int option, bool enable) =>
      _ask(_stateOf(_local, option), enable, TelnetCode.will, TelnetCode.wont, option);

  void _ask(_OptionState s, bool enable, int yesVerb, int noVerb, int option) {
    if (enable) {
      switch (s.state) {
        case _Q.no:
          s.state = _Q.wantYes;
          _sendCommand(yesVerb, option);
        case _Q.yes:
          break;
        case _Q.wantNo:
          s.queued = true;
        case _Q.wantYes:
          s.queued = false;
      }
    } else {
      switch (s.state) {
        case _Q.no:
          break;
        case _Q.yes:
          s.state = _Q.wantNo;
          _sendCommand(noVerb, option);
        case _Q.wantNo:
          s.queued = false;
        case _Q.wantYes:
          s.queued = true;
      }
    }
  }

  static _OptionState _stateOf(Map<int, _OptionState> map, int option) => map.putIfAbsent(option, _OptionState.new);

  /// Returns the application data in [bytes], acting on the Telnet
  /// commands among them. A command split across calls is put back
  /// together.
  Uint8List receive(List<int> bytes) {
    final out = BytesBuilder(copy: false);
    for (final b in bytes) {
      switch (_state) {
        case _Parse.data:
          if (b == TelnetCode.iac) {
            _state = _Parse.iac;
          } else if (_lastWasCr && b == 0) {
            // CR NUL is a bare carriage return (RFC 854).
            _lastWasCr = false;
          } else {
            _lastWasCr = b == 13 && !remoteEnabled(TelnetCode.binary);
            out.addByte(b);
          }
        case _Parse.iac:
          _lastWasCr = false;
          switch (b) {
            case TelnetCode.iac:
              out.addByte(TelnetCode.iac);
              _state = _Parse.data;
            case TelnetCode.will || TelnetCode.wont || TelnetCode.doo || TelnetCode.dont:
              _verb = b;
              _state = _Parse.option;
            case TelnetCode.sb:
              _sub.clear();
              _subOverflow = false;
              _state = _Parse.sub;
            default:
              // NOP, GA, DM, BRK, IP, AO, AYT, EC, EL: nothing to show.
              _state = _Parse.data;
          }
        case _Parse.option:
          _negotiation(_verb, b);
          _state = _Parse.data;
        case _Parse.sub:
          if (b == TelnetCode.iac) {
            _state = _Parse.subIac;
          } else {
            _subByte(b);
          }
        case _Parse.subIac:
          if (b == TelnetCode.se) {
            if (!_subOverflow) _subnegotiation(_sub.takeBytes());
            _sub.clear();
            _state = _Parse.data;
          } else if (b == TelnetCode.iac) {
            _subByte(TelnetCode.iac);
            _state = _Parse.sub;
          } else {
            // A malformed subnegotiation: drop it and read the command.
            _sub.clear();
            _state = _Parse.iac;
            final rest = receive([b]);
            out.add(rest);
          }
      }
    }
    return out.takeBytes();
  }

  void _subByte(int b) {
    if (_sub.length >= maxSubnegotiation) {
      _subOverflow = true;
      return;
    }
    _sub.addByte(b);
  }

  void _negotiation(int verb, int option) {
    switch (verb) {
      case TelnetCode.will:
        _received(
          _stateOf(_remote, option),
          true,
          acceptedRemote.contains(option),
          TelnetCode.doo,
          TelnetCode.dont,
          TelnetSide.remote,
          option,
        );
      case TelnetCode.wont:
        _received(_stateOf(_remote, option), false, false, TelnetCode.doo, TelnetCode.dont, TelnetSide.remote, option);
      case TelnetCode.doo:
        _received(
          _stateOf(_local, option),
          true,
          acceptedLocal.contains(option),
          TelnetCode.will,
          TelnetCode.wont,
          TelnetSide.local,
          option,
        );
      case TelnetCode.dont:
        _received(_stateOf(_local, option), false, false, TelnetCode.will, TelnetCode.wont, TelnetSide.local, option);
    }
  }

  /// RFC 1143 section 7: what to do on receiving WILL/DO ([enable]) or
  /// WONT/DONT for one side of one option. [yes] and [no] are the verbs
  /// this end answers with (DO/DONT for the server's options, WILL/WONT
  /// for ours).
  void _received(_OptionState s, bool enable, bool agree, int yes, int no, TelnetSide side, int option) {
    final before = s.state == _Q.yes;
    if (enable) {
      switch (s.state) {
        case _Q.no:
          if (agree) {
            s.state = _Q.yes;
            _sendCommand(yes, option);
          } else {
            _sendCommand(no, option);
          }
        case _Q.yes:
          break;
        case _Q.wantNo:
          // An answer of "yes" to our "no" is an error; take it as no,
          // unless a change back was queued.
          if (s.queued) {
            s.state = _Q.yes;
            s.queued = false;
          } else {
            s.state = _Q.no;
          }
        case _Q.wantYes:
          if (s.queued) {
            s.state = _Q.wantNo;
            s.queued = false;
            _sendCommand(no, option);
          } else {
            s.state = _Q.yes;
          }
      }
    } else {
      switch (s.state) {
        case _Q.no:
          break;
        case _Q.yes:
          s.state = _Q.no;
          _sendCommand(no, option);
        case _Q.wantNo:
          if (s.queued) {
            s.state = _Q.wantYes;
            s.queued = false;
            _sendCommand(yes, option);
          } else {
            s.state = _Q.no;
          }
        case _Q.wantYes:
          s.state = _Q.no;
          s.queued = false;
      }
    }
    final after = s.state == _Q.yes;
    if (before != after) _changed(side, option, after);
  }

  void _changed(TelnetSide side, int option, bool enabled) {
    if (side == TelnetSide.local && option == TelnetCode.naws && enabled) _sendWindowSize();
    if (side == TelnetSide.local && option == TelnetCode.terminalType && !enabled) _ttypeIndex = 0;
    onOptionChanged?.call(side, option, enabled);
  }

  void _subnegotiation(Uint8List data) {
    if (data.isEmpty) return;
    final option = data[0];
    if (option == TelnetCode.terminalType &&
        data.length >= 2 &&
        data[1] == TelnetCode.ttypeSend &&
        localEnabled(TelnetCode.terminalType)) {
      _sendSub(TelnetCode.terminalType, [TelnetCode.ttypeIs, ...ascii.encode(_nextTerminalType())]);
    }
    // Every other subnegotiation is about an option we refused or that
    // needs no answer.
  }

  /// RFC 1091: each request gets the next type; the last one is sent twice
  /// to say the list is over, and the next request starts again.
  String _nextTerminalType() {
    if (_ttypeIndex < terminalTypes.length) return terminalTypes[_ttypeIndex++];
    _ttypeIndex = 0;
    return terminalTypes.last;
  }

  /// Records the screen size and, once NAWS is on, tells the server.
  void setWindowSize(int columns, int rows) {
    final size = (columns.clamp(0, 0xffff), rows.clamp(0, 0xffff));
    if (size == _windowSize) return;
    _windowSize = size;
    _sendWindowSize();
  }

  void _sendWindowSize() {
    final size = _windowSize;
    if (size == null || !localEnabled(TelnetCode.naws)) return;
    final (w, h) = size;
    _sendSub(TelnetCode.naws, [w >> 8, w & 0xff, h >> 8, h & 0xff]);
  }

  void _sendCommand(int verb, int option) => send([TelnetCode.iac, verb, option]);

  void _sendSub(int option, List<int> payload) =>
      send([TelnetCode.iac, TelnetCode.sb, option, ...escape(payload), TelnetCode.iac, TelnetCode.se]);

  /// Doubles every 0xFF in [data], as data and subnegotiation bytes must be.
  static List<int> escape(List<int> data) {
    if (!data.contains(TelnetCode.iac)) return data;
    final out = <int>[];
    for (final b in data) {
      out.add(b);
      if (b == TelnetCode.iac) out.add(TelnetCode.iac);
    }
    return out;
  }

  /// The bytes to send for [data] typed by the user: IAC doubled, and a
  /// carriage return not followed by a line feed sent as CR NUL, unless
  /// this client sends BINARY.
  Uint8List encode(List<int> data) {
    final binary = localEnabled(TelnetCode.binary);
    final out = BytesBuilder(copy: false);
    for (var i = 0; i < data.length; i++) {
      final b = data[i];
      out.addByte(b);
      if (b == TelnetCode.iac) {
        out.addByte(TelnetCode.iac);
      } else if (b == 13 && !binary && (i + 1 >= data.length || data[i + 1] != 10)) {
        out.addByte(0);
      }
    }
    return out.takeBytes();
  }
}

enum _Parse { data, iac, option, sub, subIac }
