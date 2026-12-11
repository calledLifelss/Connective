import 'package:flutter/material.dart';

import '../state/app_store.dart';
import '../stitch/live_state.dart';
import '../stitch/pages/dashboard_page.dart' as stitch;

/// Desktop dashboard: the Stitch-generated page (lib/stitch) backed by
/// the real store via [StitchLiveState]. Constructor compatibility is
/// kept for the shell and tests; pass [state] to share one live adapter
/// across pages (the desktop shell does).
class DashboardPage extends StatefulWidget {
  final AppStore store;
  final ValueChanged<int>? onNavigate;
  final StitchLiveState? state;

  const DashboardPage(
      {super.key, required this.store, this.onNavigate, this.state});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late final StitchLiveState _state;
  late final bool _ownsState;

  @override
  void initState() {
    super.initState();
    _ownsState = widget.state == null;
    _state = widget.state ?? StitchLiveState(widget.store);
  }

  @override
  void dispose() {
    if (_ownsState) _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return stitch.DashboardPage(
      state: _state,
      onNavigate: widget.onNavigate ?? (_) {},
    );
  }
}
