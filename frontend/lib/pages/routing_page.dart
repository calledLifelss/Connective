import 'package:flutter/material.dart';

import '../state/app_store.dart';
import '../stitch/live_state.dart';
import '../stitch/pages/routing_page.dart' as stitch;

/// Desktop routing page: the Stitch-generated page (lib/stitch) backed
/// by the real store via [StitchLiveState]. Pass [state] to share one
/// live adapter across pages (the desktop shell does).
class RoutingPage extends StatefulWidget {
  final AppStore store;
  final ValueChanged<int>? onNavigate;
  final StitchLiveState? state;

  const RoutingPage(
      {super.key, required this.store, this.onNavigate, this.state});

  @override
  State<RoutingPage> createState() => _RoutingPageState();
}

class _RoutingPageState extends State<RoutingPage> {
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
    return stitch.RoutingPage(
      state: _state,
      onNavigate: widget.onNavigate ?? (_) {},
    );
  }
}
