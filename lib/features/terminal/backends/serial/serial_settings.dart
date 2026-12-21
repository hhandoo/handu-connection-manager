import '../../../../core/errors/app_exception.dart';
import '../../../../domain/entities/endpoint.dart';

/// The POSIX systems the serial code knows the termios layout of.
enum PosixFlavor { linux, macos }

/// Where the fields of `struct termios` (or Linux's `struct termios2`) are,
/// and how wide its flag words are, per system. Linux uses the kernel's
/// termios2 through TCGETS2/TCSETS2, which carries any baud rate; macOS
/// uses libc's tcgetattr/tcsetattr.
class TermiosLayout {
  const TermiosLayout({
    required this.size,
    required this.flagBytes,
    required this.iflag,
    required this.oflag,
    required this.cflag,
    required this.lflag,
    required this.cc,
    required this.vmin,
    required this.vtime,
    required this.ispeed,
    required this.ospeed,
    required this.speedBytes,
  });

  /// `struct termios2` (asm-generic, x86-64 and arm64): four 32-bit flag
  /// words, c_line, c_cc[19], then two 32-bit speeds.
  static const linux = TermiosLayout(
    size: 44,
    flagBytes: 4,
    iflag: 0,
    oflag: 4,
    cflag: 8,
    lflag: 12,
    cc: 17,
    vmin: 6,
    vtime: 5,
    ispeed: 36,
    ospeed: 40,
    speedBytes: 4,
  );

  /// `struct termios` on macOS (64-bit): four `unsigned long` flag words,
  /// c_cc[20], padding, then two `unsigned long` speeds.
  static const macos = TermiosLayout(
    size: 72,
    flagBytes: 8,
    iflag: 0,
    oflag: 8,
    cflag: 16,
    lflag: 24,
    cc: 32,
    vmin: 16,
    vtime: 17,
    ispeed: 56,
    ospeed: 64,
    speedBytes: 8,
  );

  static TermiosLayout of(PosixFlavor flavor) => flavor == PosixFlavor.linux ? linux : macos;

  final int size;
  final int flagBytes;
  final int iflag;
  final int oflag;
  final int cflag;
  final int lflag;
  final int cc;
  final int vmin;
  final int vtime;
  final int ispeed;
  final int ospeed;
  final int speedBytes;
}

/// termios flag values per system (from the system headers).
class TermiosFlags {
  const TermiosFlags._({
    required this.csize,
    required this.cs5,
    required this.cs6,
    required this.cs7,
    required this.cs8,
    required this.cstopb,
    required this.cread,
    required this.parenb,
    required this.parodd,
    required this.clocal,
    required this.crtscts,
    required this.cmspar,
    required this.cbaud,
    required this.bother,
    required this.ignbrk,
    required this.brkint,
    required this.ignpar,
    required this.parmrk,
    required this.inpck,
    required this.istrip,
    required this.inlcr,
    required this.igncr,
    required this.icrnl,
    required this.ixon,
    required this.ixoff,
    required this.ixany,
    required this.opost,
    required this.isig,
    required this.icanon,
    required this.echo,
    required this.echoe,
    required this.echok,
    required this.echonl,
    required this.iexten,
  });

  static const linux = TermiosFlags._(
    csize: 0x30,
    cs5: 0x00,
    cs6: 0x10,
    cs7: 0x20,
    cs8: 0x30,
    cstopb: 0x40,
    cread: 0x80,
    parenb: 0x100,
    parodd: 0x200,
    clocal: 0x800,
    crtscts: 0x80000000,
    cmspar: 0x40000000,
    // CBAUD | CIBAUD: the speed bits of both directions.
    cbaud: 0x100F | 0x100F0000,
    bother: 0x1000,
    ignbrk: 0x1,
    brkint: 0x2,
    ignpar: 0x4,
    parmrk: 0x8,
    inpck: 0x10,
    istrip: 0x20,
    inlcr: 0x40,
    igncr: 0x80,
    icrnl: 0x100,
    ixon: 0x400,
    ixoff: 0x1000,
    ixany: 0x800,
    opost: 0x1,
    isig: 0x1,
    icanon: 0x2,
    echo: 0x8,
    echoe: 0x10,
    echok: 0x20,
    echonl: 0x40,
    iexten: 0x8000,
  );

  static const macos = TermiosFlags._(
    csize: 0x300,
    cs5: 0x000,
    cs6: 0x100,
    cs7: 0x200,
    cs8: 0x300,
    cstopb: 0x400,
    cread: 0x800,
    parenb: 0x1000,
    parodd: 0x2000,
    clocal: 0x8000,
    // CCTS_OFLOW | CRTS_IFLOW.
    crtscts: 0x30000,
    // macOS has no mark or space parity.
    cmspar: 0,
    // The speed lives in c_ispeed and c_ospeed, not in c_cflag.
    cbaud: 0,
    bother: 0,
    ignbrk: 0x1,
    brkint: 0x2,
    ignpar: 0x4,
    parmrk: 0x8,
    inpck: 0x10,
    istrip: 0x20,
    inlcr: 0x40,
    igncr: 0x80,
    icrnl: 0x100,
    ixon: 0x200,
    ixoff: 0x400,
    ixany: 0x800,
    opost: 0x1,
    isig: 0x80,
    icanon: 0x100,
    echo: 0x8,
    echoe: 0x2,
    echok: 0x4,
    echonl: 0x10,
    iexten: 0x400,
  );

  static TermiosFlags of(PosixFlavor flavor) => flavor == PosixFlavor.linux ? linux : macos;

  final int csize, cs5, cs6, cs7, cs8, cstopb, cread, parenb, parodd, clocal, crtscts, cmspar, cbaud, bother;
  final int ignbrk, brkint, ignpar, parmrk, inpck, istrip, inlcr, igncr, icrnl, ixon, ixoff, ixany;
  final int opost;
  final int isig, icanon, echo, echoe, echok, echonl, iexten;
}

/// The four termios flag words.
typedef TermiosWords = ({int iflag, int oflag, int cflag, int lflag});

/// Baud rates macOS's tcsetattr takes; others are set with IOSSIOSPEED.
const macosStandardBaudRates = {
  50,
  75,
  110,
  134,
  150,
  200,
  300,
  600,
  1200,
  1800,
  2400,
  4800,
  9600,
  19200,
  38400,
  57600,
  76800,
  115200,
  230400,
};

/// Linux's `Bxxx` codes for the standard rates (asm-generic/termbits.h).
/// A standard rate is set with its code, so programs that read the line
/// with the older termios calls see it; any other rate uses BOTHER with
/// the number in c_ispeed/c_ospeed.
const linuxBaudCodes = {
  50: 0x1,
  75: 0x2,
  110: 0x3,
  134: 0x4,
  150: 0x5,
  200: 0x6,
  300: 0x7,
  600: 0x8,
  1200: 0x9,
  1800: 0xa,
  2400: 0xb,
  4800: 0xc,
  9600: 0xd,
  19200: 0xe,
  38400: 0xf,
  57600: 0x1001,
  115200: 0x1002,
  230400: 0x1003,
  460800: 0x1004,
  500000: 0x1005,
  576000: 0x1006,
  921600: 0x1007,
  1000000: 0x1008,
  1152000: 0x1009,
  1500000: 0x100a,
  2000000: 0x100b,
  2500000: 0x100c,
  3000000: 0x100d,
  3500000: 0x100e,
  4000000: 0x100f,
};

/// Checks [options] before a port is opened. Throws a validation
/// [AppException] for a line this system cannot set up.
void checkSerialOptions(SerialEndpointOptions options, {required bool windows, PosixFlavor? flavor}) {
  if (options.baudRate < SerialEndpointOptions.minBaudRate || options.baudRate > SerialEndpointOptions.maxBaudRate) {
    throw AppException(FailureKind.validation, 'The baud rate ${options.baudRate} is out of range.');
  }
  if (options.dataBits < 5 || options.dataBits > 8) {
    throw AppException(FailureKind.validation, 'Data bits must be 5, 6, 7 or 8.');
  }
  if (windows) {
    if (options.stopBits == SerialStopBits.onePointFive && options.dataBits != 5) {
      throw AppException(FailureKind.validation, '1.5 stop bits work only with 5 data bits.');
    }
    return;
  }
  if (options.stopBits == SerialStopBits.onePointFive) {
    throw AppException(
      FailureKind.validation,
      '1.5 stop bits are available on Windows only.',
      hint: 'Choose 1 or 2 stop bits.',
    );
  }
  if (flavor == PosixFlavor.macos && (options.parity == SerialParity.mark || options.parity == SerialParity.space)) {
    throw AppException(
      FailureKind.validation,
      'Mark and space parity are not available on macOS.',
      hint: 'Choose none, odd or even parity.',
    );
  }
}

/// The termios flag words for [options], made from [current]: a raw line
/// (no echo, no line editing, no character translation, no signals), the
/// receiver on and modem control lines ignored, with the data bits,
/// parity, stop bits and flow control asked for. On Linux the baud rate is
/// its `Bxxx` code, or BOTHER for other rates; c_ispeed/c_ospeed are set by
/// the caller.
TermiosWords termiosFor(TermiosWords current, SerialEndpointOptions options, PosixFlavor flavor) {
  final f = TermiosFlags.of(flavor);
  var iflag = current.iflag;
  var oflag = current.oflag;
  var cflag = current.cflag;
  var lflag = current.lflag;

  // Raw mode, as cfmakeraw does, and no software flow control yet.
  iflag &=
      ~(f.ignbrk |
          f.brkint |
          f.parmrk |
          f.istrip |
          f.inlcr |
          f.igncr |
          f.icrnl |
          f.ixon |
          f.ixoff |
          f.ixany |
          f.inpck |
          f.ignpar);
  oflag &= ~f.opost;
  lflag &= ~(f.echo | f.echoe | f.echok | f.echonl | f.icanon | f.isig | f.iexten);
  cflag &= ~(f.csize | f.parenb | f.parodd | f.cstopb | f.crtscts | f.cmspar | f.cbaud);
  cflag |= f.cread | f.clocal;
  // Linux: the rate's code, or BOTHER for a rate that has none. The input
  // speed bits (CIBAUD) stay 0: the same as the output speed.
  if (flavor == PosixFlavor.linux) cflag |= linuxBaudCodes[options.baudRate] ?? f.bother;

  cflag |= switch (options.dataBits) {
    5 => f.cs5,
    6 => f.cs6,
    7 => f.cs7,
    _ => f.cs8,
  };
  cflag |= switch (options.parity) {
    SerialParity.none => 0,
    SerialParity.even => f.parenb,
    SerialParity.odd => f.parenb | f.parodd,
    SerialParity.mark => f.parenb | f.parodd | f.cmspar,
    SerialParity.space => f.parenb | f.cmspar,
  };
  if (options.stopBits == SerialStopBits.two) cflag |= f.cstopb;
  switch (options.flowControl) {
    case SerialFlowControl.none:
      break;
    case SerialFlowControl.xonXoff:
      iflag |= f.ixon | f.ixoff;
    case SerialFlowControl.rtsCts:
      cflag |= f.crtscts;
  }
  return (iflag: iflag, oflag: oflag, cflag: cflag, lflag: lflag);
}

/// What goes in a Windows DCB for [options] (the bit fields and bytes the
/// `win32` struct exposes), kept apart from the struct so it can be tested
/// anywhere.
typedef DcbFields = ({
  int baudRate,
  int byteSize,
  int parity,
  int stopBits,
  int fBinary,
  int fParity,
  int fOutxCtsFlow,
  int fOutxDsrFlow,
  int fDtrControl,
  int fDsrSensitivity,
  int fTXContinueOnXoff,
  int fOutX,
  int fInX,
  int fErrorChar,
  int fNull,
  int fRtsControl,
  int fAbortOnError,
  int xonChar,
  int xoffChar,
  int xonLim,
  int xoffLim,
});

/// The DCB of [options]: binary mode, the data bits, parity and stop bits
/// asked for, DTR and RTS raised as asked (RTS handed to the driver for
/// RTS/CTS flow control), XON/XOFF flow control in both directions when
/// chosen, and nothing replaced or discarded.
DcbFields dcbFor(SerialEndpointOptions options) {
  final rtsCts = options.flowControl == SerialFlowControl.rtsCts;
  final xon = options.flowControl == SerialFlowControl.xonXoff;
  return (
    baudRate: options.baudRate,
    byteSize: options.dataBits,
    // NOPARITY 0, ODDPARITY 1, EVENPARITY 2, MARKPARITY 3, SPACEPARITY 4.
    parity: switch (options.parity) {
      SerialParity.none => 0,
      SerialParity.odd => 1,
      SerialParity.even => 2,
      SerialParity.mark => 3,
      SerialParity.space => 4,
    },
    // ONESTOPBIT 0, ONE5STOPBITS 1, TWOSTOPBITS 2.
    stopBits: switch (options.stopBits) {
      SerialStopBits.one => 0,
      SerialStopBits.onePointFive => 1,
      SerialStopBits.two => 2,
    },
    fBinary: 1,
    fParity: options.parity == SerialParity.none ? 0 : 1,
    fOutxCtsFlow: rtsCts ? 1 : 0,
    fOutxDsrFlow: 0,
    // DTR_CONTROL_DISABLE 0, DTR_CONTROL_ENABLE 1.
    fDtrControl: options.dtr ? 1 : 0,
    fDsrSensitivity: 0,
    fTXContinueOnXoff: 1,
    fOutX: xon ? 1 : 0,
    fInX: xon ? 1 : 0,
    fErrorChar: 0,
    fNull: 0,
    // RTS_CONTROL_DISABLE 0, RTS_CONTROL_ENABLE 1, RTS_CONTROL_HANDSHAKE 2.
    fRtsControl: rtsCts ? 2 : (options.rts ? 1 : 0),
    fAbortOnError: 0,
    xonChar: 0x11,
    xoffChar: 0x13,
    xonLim: 2048,
    xoffLim: 512,
  );
}

/// Whether [name] is a port name this system can open: a path under
/// `/dev/` on Linux and macOS, `COM<n>` (or `\\.\COM<n>`) on Windows.
bool isSerialPortName(String name, {required bool windows}) {
  final n = name.trim();
  if (n.isEmpty || n.contains('\x00')) return false;
  if (windows) return RegExp(r'^(\\\\\.\\)?COM[1-9][0-9]{0,2}$', caseSensitive: false).hasMatch(n);
  return n.startsWith('/dev/') && !n.split('/').contains('..');
}

/// The path to open for the port [name]: Windows needs `\\.\COM10` for
/// ports above COM9, and takes it for every port.
String serialOpenPath(String name, {required bool windows}) {
  final n = name.trim();
  if (!windows || n.startsWith(r'\\.\')) return n;
  return '\\\\.\\${n.toUpperCase()}';
}
