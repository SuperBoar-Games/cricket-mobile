/// What goes on only while somebody sees it: building anew, asking the server, and the sounds of a page.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'frame.dart';
import 'session.dart';

/// Not behind another page, and not with the phone put away.
bool seenNow(BuildContext context) =>
    TickerMode.getValuesNotifier(context).value.enabled &&
    const {null, AppLifecycleState.resumed, AppLifecycleState.inactive}.contains(WidgetsBinding.instance.lifecycleState);

/// A part of a page that is built anew only when [by] speaks and [what] is not what it was, and painted apart from the rest.
/// The [builder] reads everything afresh: what its page knew may be from before.
class Told extends StatefulWidget {
  const Told(this.by, this.what, this.builder, {super.key});
  final Listenable by;
  final Object? Function() what;
  final WidgetBuilder builder;

  @override
  State<Told> createState() => _ToldState();
}

class _ToldState extends State<Told> {
  late Object? _was;
  late Widget _child;
  bool _seen = true;

  void _make() {
    _was = widget.what();
    _child = RepaintBoundary(child: Builder(builder: widget.builder));
  }

  void _hear() => _seen && widget.what() != _was ? setState(_make) : null;

  @override
  void initState() {
    super.initState();
    widget.by.addListener(_hear);
    _make();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _seen = TickerMode.valuesOf(context).enabled;
    if (_seen && widget.what() != _was) _make();
  }

  @override
  void didUpdateWidget(Told old) {
    super.didUpdateWidget(old);
    if (old.by != widget.by) {
      old.by.removeListener(_hear);
      widget.by.addListener(_hear);
    }
    _make();
  }

  @override
  void dispose() {
    widget.by.removeListener(_hear);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _child;
}

/// Asks at first, at each [Visit], after a change that may concern it, and when the connection is back after a failure. A page
/// that lies behind another one waits with it until it is in front.
mixin Asks<T extends StatefulWidget> on State<T> {
  late final Session session = context.session;
  int? _visit;
  bool _due = false;

  // Listened to and not depended on: a page is not built again because it was covered.
  ValueListenable<TickerModeData>? _sight;

  Future<void> load();
  bool get failed;

  /// The change itself was answered with what [load] would ask for.
  void answered() => _due = false;

  void _changed() {
    if (session.user == null) return;
    _due = true;
    _look();
  }

  void _look() {
    if (!_due || !_sight!.value.enabled) return;
    _due = false;
    load();
  }

  void _watch() {
    _sight?.removeListener(_look);
    _sight = TickerMode.getValuesNotifier(context)..addListener(_look);
  }

  void _back() {
    if (failed && !session.link.offline) load();
  }

  @override
  void initState() {
    super.initState();
    session.link.addListener(_back);
    session.api.held.changed.addListener(_changed);
    _watch();
  }

  @override
  void activate() {
    super.activate();
    _watch();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visit = Visit.of(context);
    if (visit == _visit) return;
    _visit = visit;
    _due = false;
    load();
  }

  @override
  void dispose() {
    _sight?.removeListener(_look);
    session.link.removeListener(_back);
    session.api.held.changed.removeListener(_changed);
    super.dispose();
  }
}
