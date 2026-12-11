import 'package:flutter/material.dart';

import '../state/app_store.dart';
import '../stitch/live_state.dart';
import '../stitch/pages/settings_page.dart' as stitch;

/// Desktop settings page: the Stitch-generated page (lib/stitch)
/// backed by the real store via [StitchLiveState]. Tray/autostart
/// preferences are owned by the desktop shell: pass [state] (shared,
/// preconfigured) or the tray/launch params when the wrapper creates
/// its own adapter.
class SettingsPage extends StatefulWidget {
  final AppStore store;
  final ValueChanged<int>? onNavigate;
  final StitchLiveState? state;
  final bool? trayMode;
  final ValueChanged<bool>? onTrayModeChanged;
  final bool? launchOnLoginState;
  final ValueChanged<bool>? onLaunchOnLoginChanged;

  const SettingsPage({
    super.key,
    required this.store,
    this.onNavigate,
    this.state,
    this.trayMode,
    this.onTrayModeChanged,
    this.launchOnLoginState,
    this.onLaunchOnLoginChanged,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final StitchLiveState _state;
  late final bool _ownsState;

  @override
  void initState() {
    super.initState();
    _ownsState = widget.state == null;
    _state = widget.state ?? StitchLiveState(widget.store);
    _syncPrefs();
  }

  void _syncPrefs() {
    if (!_ownsState) return;
    if (widget.trayMode != null) _state.trayMode = widget.trayMode;
    if (widget.onTrayModeChanged != null) {
      _state.onTrayModeChanged = widget.onTrayModeChanged;
    }
    if (widget.launchOnLoginState != null) {
      _state.launchOnLoginState = widget.launchOnLoginState;
    }
    if (widget.onLaunchOnLoginChanged != null) {
      _state.onLaunchOnLoginChanged = widget.onLaunchOnLoginChanged;
    }
  }

  @override
  void didUpdateWidget(SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPrefs();
  }

  @override
  void dispose() {
    if (_ownsState) _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return stitch.SettingsPage(
      state: _state,
      onNavigate: widget.onNavigate ?? (_) {},
    );
  }
}
