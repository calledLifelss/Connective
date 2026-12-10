import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Shared live-backend harness: loopback sing-box servers + real
/// connectived, proxy-only (no privileges, no system changes).
/// Nothing is mocked; ports are unique per run.
///
/// Tests that connect must guard with
/// `if (skipIfHostTunPolluted(lab)) return;` first: a dev host
/// running the real app (connective0 up) makes proxy-only connects
/// fail routing verification by design. Returns true when skipped
/// (markTestSkipped alone does not abort execution in plain test()).
bool skipIfHostTunPolluted(Lab lab) {
  if (!lab.hostTunPolluted) return false;
  markTestSkipped(
      'host has a live connective0 TUN (real Connective running?) — '
      'proxy-only lab connect cannot pass routing verification here');
  return true;
}

class Lab {
  late Directory dir;
  late String sock;
  Process? daemon;

  /// PID of the test daemon for precise signaling (never pattern-match).
  int? get daemonPid => daemon?.pid;
  final List<Process> procs = [];

  late int ss1Port;
  late int ss2Port;
  late int subPort;
  late int mixedPort;
  late int clashPort;

  static Future<int> _freePort() async {
    final s = await ServerSocket.bind('127.0.0.1', 0);
    final p = s.port;
    await s.close();
    return p;
  }

  static String get home {
    // GitHub Windows runners (and Windows generally) have no $HOME;
    // PowerShell ~ and our CI layout use USERPROFILE instead.
    return Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.systemTemp.path;
  }

  /// True when the HOST already has our TUN adapter up (a real
  /// Connective install running on this dev machine). Connect tests
  /// run proxy-only, and the daemon's routing verification then
  /// (correctly) refuses: "egress unexpectedly via TUN connective0".
  /// Such a host cannot run connect tests — skip with a reason
  /// instead of failing cryptically. CI runners never have it.
  bool get hostTunPolluted {
    try {
      if (Platform.isWindows) {
        final r =
            Process.runSync('netsh', ['interface', 'show', 'interface']);
        return (r.stdout as String).toLowerCase().contains('connective0');
      }
      // Directory, not File: /sys/class/net/<if> is a symlink to a
      // directory, and File.existsSync() returns false for it.
      return Directory('/sys/class/net/connective0').existsSync();
    } catch (_) {
      return false;
    }
  }

  String get labBin => '$home/.local/share/connective/lab-bin';

  String get daemonBin =>
      Platform.isWindows ? '$labBin/connectived.exe' : '$labBin/connectived';

  String get singBox {
    final dir = Platform.isWindows
        ? 'sing-box-1.14.1-windows-amd64'
        : 'sing-box-1.14.1-linux-amd64';
    final bin = Platform.isWindows ? 'sing-box.exe' : 'sing-box';
    return '$labBin/$dir/$bin';
  }

  /// DNS config for the loopback test servers.
  ///
  /// `type: local` resolves through the OS interface DNS, which is empty in
  /// sandboxed/containerized CI (sing-box reports "link has no DNS servers
  /// configured"). Prefer an explicit upstream from resolv.conf when the OS
  /// exposes one; fall back to `local` on machines where it works.
  static List<Map<String, String>> _labDnsServers() {
    for (final path in const [
      '/run/systemd/resolve/resolv.conf',
      '/etc/resolv.conf',
    ]) {
      try {
        final file = File(path);
        if (!file.existsSync()) continue;
        for (final line in file.readAsLinesSync()) {
          final match =
              RegExp(r'^nameserver\s+(\S+)').firstMatch(line.trim());
          final address = match?.group(1);
          if (address == null || address.startsWith('127.')) continue;
          if (!address.contains('.')) continue; // skip IPv6 for the harness
          return [
            {'tag': 'local-dns', 'type': 'udp', 'server': address},
          ];
        }
      } catch (_) {
        // Unreadable resolv.conf: try the next path, then fall back.
      }
    }
    return [
      {'tag': 'local-dns', 'type': 'local'},
    ];
  }

  /// Extra environment for the daemon (merged over the test process
  /// environment). Update tests use it to point CONNECTIVE_UPDATE_PROVIDER
  /// at fixture dirs and enable CONNECTIVE_UPDATE_TEST_APPLY.
  Future<void> start({Map<String, String>? extraEnv}) async {
    ss1Port = await _freePort();
    ss2Port = await _freePort();
    subPort = await _freePort();
    mixedPort = await _freePort();
    clashPort = await _freePort();
    dir = await Directory.systemTemp.createTemp('conntest');
    final sub = File('${dir.path}/sub.txt');
    const b64 =
        'YWVzLTEyOC1nY206Y29ubmVjdGl2ZS1lMmUtdGVzdA==';
    await sub.writeAsString(
        'ss://$b64@127.0.0.1:$ss1Port#T1\nss://$b64@127.0.0.1:$ss2Port#T2\n');
    final srv = await HttpServer.bind('127.0.0.1', subPort);
    srv.listen((req) async {
      if (req.uri.path != '/sub') {
        req.response.statusCode = 404;
        await req.response.close();
        return;
      }
      final mode = req.uri.queryParameters['mode'] ?? 'ok';
      if (mode == 'garbage') {
        req.response.write('this is not a subscription {{{{{');
        await req.response.close();
        return;
      }
      if (mode == 'empty') {
        req.response.write('\n\n');
        await req.response.close();
        return;
      }
      final count =
          int.tryParse(req.uri.queryParameters['n'] ?? '0') ?? 0;
      if (count > 0) {
        // Deterministic synthetic nodes for large-list tests.
        final buf = StringBuffer();
        for (var i = 0; i < count.clamp(1, 2000); i++) {
          final uuid =
              '11111111-2222-4333-8444-${i.toRadixString(16).padLeft(12, '0')}';
          buf.writeln(
              'vless://$uuid@10.99.0.${(i % 250) + 1}:${1000 + (i % 60000)}?encryption=none#Perf-$i');
        }
        req.response.write(buf.toString());
        await req.response.close();
        return;
      }
      req.response.headers.set('subscription-userinfo',
          'upload=1; download=2; total=100; expire=1780000000');
      await req.response.addStream(sub.openRead());
      await req.response.close();
    });

    Future<Process> ss(int port) async {
      final cfg = File('${dir.path}/ss$port.json');
      await cfg.writeAsString(json.encode({
        'log': {'level': 'warning'},
        'dns': {
          'servers': _labDnsServers(),
          'final': 'local-dns'
        },
        'inbounds': [
          {
            'type': 'shadowsocks',
            'tag': 'ss-in',
            'listen': '127.0.0.1',
            'listen_port': port,
            'method': 'aes-128-gcm',
            'password': 'connective-e2e-test'
          }
        ],
        'outbounds': [
          {'type': 'direct', 'tag': 'direct'}
        ],
        'route': {'final': 'direct'}
      }));
      final p = await Process.start(singBox, ['run', '-c', cfg.path]);
      procs.add(p);
      return p;
    }

    await ss(ss1Port);
    await ss(ss2Port);
    await Future.delayed(const Duration(seconds: 1));

    // Windows daemons ignore $HOME (LOCALAPPDATA rules), so point the
    // data dir explicitly for isolation on every OS.
    dataDir = Platform.isWindows
        ? '${dir.path}/data'
        : '${dir.path}/.local/share/connective';
    daemon = await Process.start(daemonBin, [], environment: {
      'HOME': dir.path,
      'CONNECTIVE_DATA_DIR': dataDir,
      ...?extraEnv
    });
    // Daemon stderr -> file for post-mortem (flutter swallows child
    // stdio). Kept on failure via CONNECTIVE_KEEP_LAB=1.
    _daemonLog =
        File('${dir.path}/daemon-stderr.log').openWrite();
    daemon!.stderr.listen(_daemonLog!.add);
    sock = '$dataDir/connectived.sock';
    for (var i = 0; i < 50 && !await File(sock).exists(); i++) {
      await Future.delayed(const Duration(milliseconds: 200));
    }
    assert(await File(sock).exists(), 'daemon socket missing');

    // Listener to keep the HttpServer alive.
    _subServer = srv;
  }

  /// Data dir the daemon was pointed at (for tests that restart it).
  late String dataDir;

  HttpServer? _subServer;
  IOSink? _daemonLog;

  void _killQuietly(Process? p, {required bool force}) {
    if (p == null) return;
    try {
      // Windows: SIGTERM is unsupported (throws SignalException,
      // surfacing after test completion) — TerminateProcess only.
      if (Platform.isWindows || force) {
        p.kill(ProcessSignal.sigkill);
      } else {
        p.kill(ProcessSignal.sigterm);
      }
    } catch (_) {}
  }

  Future<void> stop() async {
    _killQuietly(daemon, force: false);
    for (final p in procs) {
      _killQuietly(p, force: false);
    }
    await Future.delayed(const Duration(seconds: 1));
    _killQuietly(daemon, force: true);
    for (final p in procs) {
      _killQuietly(p, force: true);
    }
    await _subServer?.close(force: true);
    await _daemonLog?.flush();
    await _daemonLog?.close();
    if (Platform.environment['CONNECTIVE_KEEP_LAB'] == '1') {
      // ignore: avoid_print
      print('LAB kept at ${dir.path}');
      return;
    }
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  }
}
