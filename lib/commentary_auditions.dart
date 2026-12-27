/// Supplied reference recordings, explicitly separate from the live match.
library;

import 'package:material_ui/material_ui.dart';

import 'session.dart';
import 'scene.dart';
import 'widgets.dart';

class CommentaryAuditions extends StatefulWidget {
  const CommentaryAuditions({super.key});
  @override
  State<CommentaryAuditions> createState() => _CommentaryAuditionsState();
}

class _CommentaryAuditionsState extends State<CommentaryAuditions> {
  late final Session _session = context.session;
  late final _items = _session.voices.auditions();
  String? _message;
  @override
  void dispose() {
    _session.voices.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SandHead('Supplied voice auditions'),
      SandCard([
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('These are sample scenes, not your live match. Live dialogue uses text where a matching recording is unavailable.'),
        ),
        FutureBuilder(
          future: _items,
          builder: (context, snapshot) => Column(
            children: [
              if (snapshot.hasError)
                const Padding(padding: EdgeInsets.all(16), child: Text('Auditions are unavailable. Try again after reconnecting.')),
              for (final item in snapshot.data ?? <Map<String, dynamic>>[])
                SandRow(
                  item['title'] as String,
                  onTap: () async {
                    final duration = await _session.voices.audition(item['file'] as String);
                    if (mounted) {
                      setState(() => _message = duration == null ? 'Audio is unavailable on this device.' : 'Playing supplied audition');
                    }
                  },
                ),
            ],
          ),
        ),
        if (_message != null) Padding(padding: const EdgeInsets.all(16), child: Text(_message!)),
        Go('Stop audition', () async {
          _session.voices.stop();
          setState(() => _message = null);
        }, primary: false),
      ]),
    ],
  );
}
