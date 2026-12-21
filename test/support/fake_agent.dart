import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

/// An SSH agent in memory, spoken to through `SshAgentClient(transport:)`.
/// Records every request; signatures are fake bytes.
class FakeAgent {
  FakeAgent(this.keys);

  /// (blob, comment) in the order the agent lists them.
  final List<(Uint8List, String)> keys;

  /// Every request, without its length prefix.
  final requests = <Uint8List>[];

  /// The flags of each sign request, in order.
  final signFlags = <int>[];

  /// Delay before each answer.
  Duration delay = Duration.zero;

  /// Requests being answered right now, and the most at once.
  int inFlight = 0;
  int maxInFlight = 0;

  /// Answers SIGN_REQUEST with SSH_AGENT_FAILURE.
  bool refuseSigning = false;

  Future<Uint8List> transport(Uint8List framed) async {
    final request = Uint8List.sublistView(framed, 4);
    requests.add(Uint8List.fromList(request));
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    try {
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      return _answer(request);
    } finally {
      inFlight--;
    }
  }

  Uint8List _answer(Uint8List request) {
    switch (request[0]) {
      case 11:
        final b = BytesBuilder()
          ..addByte(12)
          ..add(u32(keys.length));
        for (final (blob, comment) in keys) {
          b
            ..add(str(blob))
            ..add(str(utf8.encode(comment)));
        }
        return b.toBytes();
      case 13:
        if (refuseSigning) return Uint8List.fromList([5]);
        final len = ByteData.sublistView(request, 1, 5).getUint32(0);
        final dataLen = ByteData.sublistView(request, 5 + len, 9 + len).getUint32(0);
        signFlags.add(ByteData.sublistView(request, 9 + len + dataLen, 13 + len + dataLen).getUint32(0));
        final sig = BytesBuilder()
          ..add(str(utf8.encode('fake-sig')))
          ..add(str(Uint8List(8)));
        return (BytesBuilder()
              ..addByte(14)
              ..add(str(sig.toBytes())))
            .toBytes();
      default:
        // SSH_AGENT_SUCCESS: what a real agent says to add/remove/lock.
        return Uint8List.fromList([6]);
    }
  }

  static Uint8List u32(int v) => (ByteData(4)..setUint32(0, v)).buffer.asUint8List();

  static Uint8List str(List<int> v) =>
      (BytesBuilder()
            ..add(u32(v.length))
            ..add(v))
          .toBytes();

  /// A public key blob of [type] with made-up key bytes.
  static Uint8List blob(String type, {int seed = 1}) =>
      (BytesBuilder()
            ..add(str(utf8.encode(type)))
            ..add(str(List.filled(32, seed))))
          .toBytes();

  /// The public key blob of an sk-ssh-ed25519 security key (FIDO2), with
  /// made-up key bytes and the usual `ssh:` application.
  static Uint8List securityKeyBlob({int seed = 7, String application = 'ssh:'}) =>
      (BytesBuilder()
            ..add(str(utf8.encode('sk-ssh-ed25519@openssh.com')))
            ..add(str(List.filled(32, seed)))
            ..add(str(utf8.encode(application))))
          .toBytes();

  /// An agent SIGN_REQUEST for [keyBlob].
  static Uint8List signRequest(Uint8List keyBlob, {int flags = 0}) =>
      (BytesBuilder()
            ..addByte(13)
            ..add(str(keyBlob))
            ..add(str(utf8.encode('challenge')))
            ..add(u32(flags)))
          .toBytes();
}
