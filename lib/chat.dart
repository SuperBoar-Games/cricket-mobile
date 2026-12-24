/// The managers' chat of a cup.
library;

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'models.dart';
import 'room.dart';
import 'scene.dart';
import 'theme.dart';
import 'widgets.dart';

class ChatPage extends StatefulWidget {
  const ChatPage(this.room, {super.key});
  final Room room;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _scroll = ScrollController();
  late final TextEditingController _draft = TextEditingController(text: _chat.draft)..addListener(() => _chat.draft = _draft.text);
  bool _sending = false;

  Chat get _chat => widget.room.chat;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_read);
    _chat.addListener(_read);
    WidgetsBinding.instance.addPostFrameCallback((_) => _read());
  }

  @override
  void dispose() {
    _chat.removeListener(_read);
    _scroll.dispose();
    _draft.dispose();
    super.dispose();
  }

  // The list runs from the newest at the bottom, so its start is offset 0.
  void _read() {
    if (!_scroll.hasClients) return;
    final at = _scroll.position;
    if (at.pixels < 48) _chat.markRead();
    if (at.hasContentDimensions && at.pixels > at.maxScrollExtent - 300) _chat.older().ignore();
  }

  ({String id, String body})? _sent;

  Future<void> _send() async {
    final body = _draft.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    // The same words after no answer are the same message, which the server takes once.
    if (_sent?.body != body) _sent = (id: newId(), body: body);
    if (await attempt(context, () => _chat.send(_sent!.id, body)) && mounted) {
      _draft.clear();
      _sent = null;
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _remove(ChatMessage m) async {
    final sure = await confirm(
      context,
      title: 'Remove this message?',
      body: 'Everyone in the chat sees “Message removed” in its place.',
      yes: 'Remove',
      danger: true,
    );
    if (sure && mounted) await attempt(context, () => _chat.remove(m));
  }

  @override
  Widget build(BuildContext context) => Beach(child: Builder(builder: _page));

  /// What floats at the foot is not over the line to write in, and neither is the keyboard.
  Widget _page(BuildContext context) => Column(
    children: [
      Expanded(
        child: ListenableBuilder(
          listenable: _chat,
          builder: (context, _) {
            final all = _chat.messages;
            if (!_chat.loaded) return const Blank.loading();
            if (all.isEmpty) return const Blank('No messages yet');
            return ListView.builder(
              controller: _scroll,
              reverse: true,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              itemCount: all.length,
              itemBuilder: (_, i) {
                final at = all.length - 1 - i, m = all[at];
                bool other(int at) => at < 0 || at == all.length || all[at].from.id != m.from.id;
                return _Line(widget.room, m, first: other(at - 1), last: other(at + 1), remove: () => _remove(m));
              },
            );
          },
        ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(12, 6, 12, 8 + MediaQuery.paddingOf(context).bottom),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 8,
          children: [
            Expanded(
              child: TextField(
                controller: _draft,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'Message'),
              ),
            ),
            IconButton(tooltip: 'Send', icon: const Icon(Icons.send), onPressed: _sending ? null : _send),
          ],
        ),
      ),
    ],
  );
}

class _Line extends StatelessWidget {
  const _Line(this.room, this.m, {required this.first, required this.last, required this.remove});
  final Room room;
  final ChatMessage m;

  /// Several by one person are one row: its [first] carries the shirt and the name, and its [last] the line below.
  final bool first, last;
  final VoidCallback remove;

  @override
  Widget build(BuildContext context) {
    final mine = m.from.id == room.chat.me, cup = room.cup;
    Team? team;
    for (final t in cup.teams) {
      if (t.manager == m.from.name) team = t;
    }
    final time = TimeOfDay.fromDateTime(m.sentAt).format(context), organiser = cup.organiser?.id == m.from.id;
    final ink = mine ? Shade.cream : Shade.dark, soft = sandText.copyWith(color: mine ? Shade.onSea : Shade.onSand);
    final removable = room.you.organiser && !m.removed;
    const round = Radius.circular(12);
    return MergeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: removable ? remove : null,
        child: Container(
          constraints: BoxConstraints(minHeight: removable ? 44 : 0),
          padding: EdgeInsets.fromLTRB(8, first ? 10 : 3, 8, last ? 10 : 3),
          decoration: mine
              ? BoxDecoration(
                  color: Shade.dark,
                  borderRadius: BorderRadius.vertical(top: first ? round : Radius.zero, bottom: last ? round : Radius.zero),
                )
              : last
              ? const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Shade.line, width: 1.5)),
                )
              : null,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              SizedBox(width: 40, child: first && team != null ? Shirt(team.jersey, team.emblem, size: 45) : null),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (first)
                      Text.rich(
                        TextSpan(
                          text: team?.name ?? m.from.name,
                          children: [
                            TextSpan(
                              text: '  ${organiser ? 'organiser, ' : ''}$time',
                              style: soft.copyWith(fontWeight: FontWeight.w400),
                            ),
                          ],
                        ),
                        style: bold.copyWith(fontSize: 16, color: ink),
                      ),
                    Text(
                      m.removed ? 'Message removed' : m.body,
                      style: m.removed ? soft.copyWith(fontSize: 16) : TextStyle(fontSize: 16, height: 1.35, color: ink),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
