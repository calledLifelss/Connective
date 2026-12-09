import 'dart:async';
import 'dart:io';

/// Launches and supervises the Go backend (connectived) for the desktop
/// app: if no daemon answers the socket, start the bundled (or
/// configured) binary; kill our child on app exit so no backend is ever
/// orphaned. An already-running daemon (second window, manual start) is
/// attached to, never duplicated.
class BackendLauncher {
  Process? _child;

  /// Socket path the UI will use. Must mirror the daemon's
  /// `platform.SocketPath()` exactly, or the UI can never find its
  /// backend:
  /// - `CONNECTIVE_SOCK` wins (tests, portable layouts);
  /// - else `CONNECTIVE_DATA_DIR/connectived.sock` (the daemon honors
  ///   this override on every OS);
  /// - else the platform default: `%LOCALAPPDATA%\Connective` on
  ///   Windows (the daemon ignores $HOME there), `$HOME/.local/share`
  ///   elsewhere.
  static String socketPath() {
    final override = Platform.environment['CONNECTIVE_SOCK'];
    if (override != null && override.isNotEmpty) return override;
    final dataDir = Platform.environment['CONNECTIVE_DATA_DIR'];
    if (dataDir != null && dataDir.isNotEmpty) {
      return _join(dataDir, 'connectived.sock');
    }
    if (Platform.isWindows) {
      final base = Platform.environment['LOCALAPPDATA'] ??
          Platform.environment['USERPROFILE'] ??
          Platform.environment['HOME'] ??
          Directory.systemTemp.path;
      return _join(_join(base, 'Connective'), 'connectived.sock');
    }
    final home = Platform.environment['HOME'] ?? '/tmp';
    return '$home/.local/share/connective/connectived.sock';
  }

  static String _join(String a, String b) {
    final sep = Platform.pathSeparator;
    if (a.endsWith(sep)) return '$a$b';
    return '$a$sep$b';
  }

  /// First line of a `current.txt` version pointer, trimmed; null when
  /// empty. Pure — unit-tested.
  static String? parseCurrentVersion(String content) {
    final v = content.trim().split('\n').first.trim();
    return v.isEmpty ? null : v;
  }

  /// Installed-layout resolution via `<root>/current.txt`: the exe runs
  /// from `<root>/versions/<ver>/connective.exe`, so the pointer is two
  /// levels up and the daemon sits in `versions/<ver>/` next to it.
  /// Falls back to a flat layout (`current.txt` beside the exe). Returns
  /// the daemon path only when it exists.
  static String? _backendViaCurrentTxt(String exeDir) {
    final candidates = <String>[
      '$exeDir${Platform.pathSeparator}current.txt',
      '$exeDir${Platform.pathSeparator}..${Platform.pathSeparator}..${Platform.pathSeparator}current.txt',
    ];
    for (final pointer in candidates) {
      try {
        final f = File(pointer);
        if (!f.existsSync()) continue;
        final ver = parseCurrentVersion(f.readAsStringSync());
        if (ver == null) continue;
        // Root = the directory holding versions/: pointer's grandparent
        // for the two-levels-up layout, exeDir for the flat layout.
        final root = pointer.contains('..')
            ? File(exeDir).parent.parent.path
            : exeDir;
        for (final name in ['connectived.exe', 'connectived']) {
          final cand =
              '$root${Platform.pathSeparator}versions${Platform.pathSeparator}$ver${Platform.pathSeparator}$name';
          if (File(cand).existsSync()) return cand;
        }
      } catch (_) {}
    }
    return null;
  }

  /// Backend binary resolution: explicit path, sibling of the Flutter
  /// executable (bundled layout), installed-layout `current.txt`, then
  /// PATH.
  static String? resolveBackend([String? explicit]) {
    if (explicit != null && explicit.isNotEmpty) {
      final f = File(explicit);
      if (f.existsSync()) return f.path;
    }
    try {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      for (final name in ['connectived', 'connectived.exe']) {
        final f = File('$exeDir/$name');
        if (f.existsSync()) return f.path;
      }
      final viaPointer = _backendViaCurrentTxt(exeDir);
      if (viaPointer != null) return viaPointer;
    } catch (_) {}
    try {
      final which = Process.runSync(
          Platform.isWindows ? 'where' : 'which', ['connectived']);
      if (which.exitCode == 0) {
        // `where` emits CRLF lines; trim each candidate.
        for (final line in (which.stdout as String).split('\n')) {
          final out = line.trim();
          if (out.isNotEmpty) return out;
        }
      }
    } catch (_) {}
    return null;
  }

  /// True when `tasklist` CSV output names connectived for the queried
  /// PID. The no-match output ("INFO: No tasks...") returns false.
  /// Pure — unit-tested.
  static bool tasklistNamesConnectived(String out) {
    for (final line in out.split('\n')) {
      final t = line.trim().toLowerCase();
      if (t.startsWith('"connectived')) return true;
    }
    return false;
  }

  /// Windows identity check for a pid-file PID: `tasklist` must report
  /// the image as connectived.exe. Without this, PID reuse after a
  /// crash would let `forceStop` hard-kill an unrelated process
  /// (Windows `killPid` is TerminateProcess — no signal grace).
  static bool _pidIsConnectivedWindows(int pid) {
    try {
      final r = Process.runSync('tasklist', [
        '/FI',
        'PID eq $pid',
        '/FO',
        'CSV',
        '/NH',
      ]);
      if (r.exitCode != 0) return false;
      return tasklistNamesConnectived(r.stdout as String);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> socketAlive(String path) async {
    try {
      final s = await Socket.connect(
          InternetAddress(path, type: InternetAddressType.unix), 0);
      s.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Pid file the daemon writes next to its socket. Lets us stop an
  /// adopted daemon (one this process did not spawn) when the graceful
  /// IPC shutdown stalls.
  static String pidPath() => '${socketPath()}.pid';

  int? _readDaemonPid() {
    try {
      final f = File(pidPath());
      if (!f.existsSync()) return null;
      final pid = int.tryParse(f.readAsStringSync().trim());
      if (pid == null || pid <= 0) return null;
      // Guard against pid reuse: confirm the target really is
      // connectived before signalling it. This matters most on
      // Windows, where killPid is TerminateProcess with no grace —
      // a stale pid file + PID reuse would otherwise hard-kill an
      // unrelated process on the normal crash-recovery path.
      if (Platform.isWindows) {
        if (!_pidIsConnectivedWindows(pid)) return null;
      } else {
        try {
          final cmd = File('/proc/$pid/cmdline').readAsStringSync();
          if (!cmd.contains('connectived')) return null;
        } catch (_) {
          return null;
        }
      }
      return pid;
    } catch (_) {
      return null;
    }
  }

  /// Force-stop the daemon that answers [socketPath]: SIGTERM, wait for
  /// the socket to close, then SIGKILL (Windows: killPid is
  /// TerminateProcess immediately — identity was already verified in
  /// [_readDaemonPid], and graceful shutdown is the caller's IPC
  /// daemon.shutdown attempt before this fallback). Never touches a
  /// process that is not connectived.
  Future<void> forceStop() async {
    final pid = _readDaemonPid();
    final sock = socketPath();
    if (pid != null) {
      try {
        Process.killPid(pid, ProcessSignal.sigterm);
      } catch (_) {}
      for (var i = 0; i < 30; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (!await socketAlive(sock)) return;
      }
      try {
        Process.killPid(pid, ProcessSignal.sigkill);
      } catch (_) {
        try {
          Process.killPid(pid);
        } catch (_) {}
      }
    }
    // Owned child fallback (pid file missing or unreadable).
    final c = _child;
    if (c != null) {
      try {
        c.kill(ProcessSignal.sigkill);
      } catch (_) {
        try {
          c.kill();
        } catch (_) {}
      }
    }
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!await socketAlive(sock)) return;
    }
  }

  /// Ensure a daemon answers; spawn one if needed. Returns true when the
  /// socket answers afterwards.
  ///
  /// On Android there is no daemon process to spawn: the Go mobile
  /// engine runs in-process behind the Kotlin VpnService layer (see
  /// AndroidBridge). Returns true immediately so the Android boot path
  /// proceeds to attach via channels.
  Future<bool> ensure(String? explicitPath) async {
    if (Platform.isAndroid) return true;
    final sock = socketPath();
    if (await socketAlive(sock)) return true;
    // Stale endpoint from a crashed daemon: remove it so the fresh spawn
    // can bind, and never spawn a second daemon while one is alive.
    _cleanupStaleEndpoint(sock);
    final bin = resolveBackend(explicitPath);
    if (bin == null) return false;
    try {
      _child = await Process.start(bin, [],
          mode: ProcessStartMode.detachedWithStdio);
    } catch (_) {
      return false;
    }
    for (var i = 0; i < 50; i++) {
      await Future.delayed(const Duration(milliseconds: 200));
      if (await socketAlive(sock)) return true;
    }
    return await socketAlive(sock);
  }

  /// Remove a dead socket/pid pair left by a crashed daemon. A live
  /// daemon is never touched (socketAlive was checked by the caller).
  void _cleanupStaleEndpoint(String sock) {
    try {
      final pid = _readDaemonPid();
      if (pid != null) {
        // A running connectived that owns this pid but whose socket is
        // dead is broken; terminate it so we don't spawn a duplicate.
        try {
          Process.killPid(pid, ProcessSignal.sigterm);
        } catch (_) {}
      }
    } catch (_) {}
    try {
      final s = File(sock);
      if (s.existsSync()) s.deleteSync();
    } catch (_) {}
    try {
      final p = File(pidPath());
      if (p.existsSync()) p.deleteSync();
    } catch (_) {}
  }

  /// Stop a daemon WE started (never touch foreign ones).
  Future<void> stopOwned() async {
    final c = _child;
    _child = null;
    if (c == null) return;
    if (Platform.isWindows) {
      // killPid/kill on Windows is TerminateProcess (the signal
      // argument is ignored by Dart) and exitCode throws StateError
      // for detachedWithStdio children — so terminate and poll the
      // socket instead of awaiting exitCode. Graceful shutdown is
      // the IPC daemon.shutdown path in main's _quit, which runs
      // before this fallback.
      try {
        c.kill();
      } catch (_) {}
      final sock = socketPath();
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (!await socketAlive(sock)) return;
      }
      return;
    }
    try {
      // kill() without args sends SIGTERM on POSIX.
      c.kill();
      await c.exitCode.timeout(const Duration(seconds: 3),
          onTimeout: () {
        try {
          c.kill(ProcessSignal.sigkill);
        } catch (_) {
          c.kill();
        }
        return c.exitCode;
      });
    } catch (_) {}
  }
}
