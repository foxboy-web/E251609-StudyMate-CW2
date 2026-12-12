import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../domain/entry.dart';
import 'controller.dart';
import 'editor.dart';
import 'priority_deck.dart';
import 'theme.dart';

Future<void> deleteEntry(BuildContext context, StudyEntry e) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Delete ${kindLabel(e.kind)}?'),
      content: Text(
        '“${e.title}” will be removed on this device and from the server after synchronisation.${e.kind == 'subject' ? ' Linked tasks, cards and sessions will be kept.' : ''}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Keep it'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (yes != true || !context.mounted) return;
  final c = context.read<StudyController>();
  final ok = await c.delete(e);
  if (context.mounted) {
    message(context, ok ? 'Deletion saved.' : c.error ?? 'Please try again.');
  }
}

Widget entryMenu(BuildContext context, StudyEntry entry) =>
    PopupMenuButton<String>(
      key: Key('menu-${entry.id}'),
      tooltip: 'Record actions',
      enabled: !context.watch<StudyController>().busy,
      onSelected: (v) {
        if (v == 'edit') {
          openEditor(context, entry.kind, entry: entry);
        } else {
          deleteEntry(context, entry);
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'edit', child: Text('Edit')),
        PopupMenuItem(value: 'delete', child: Text('Delete')),
      ],
    );
Widget syncMark(StudyEntry e) => Text(
  e.conflict != null
      ? 'Conflict to review'
      : e.dirty
      ? 'Saved locally • pending sync'
      : 'Synced',
  style: TextStyle(
    fontSize: 11,
    color: e.conflict != null ? Colors.deepOrange : muted,
  ),
);
Widget emptyCard(String title, String subtitle) => Surface(
  child: Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Column(
      children: [
        const Icon(Icons.auto_stories_outlined, color: accent, size: 30),
        const SizedBox(height: 14),
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: ink,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted, height: 1.4),
        ),
      ],
    ),
  ),
);
ListView pageList(List<Widget> children, {String? keyName}) => ListView(
  key: PageStorageKey(keyName ?? 'page'),
  padding: const EdgeInsets.fromLTRB(22, 20, 22, 110),
  children: children,
);

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.navigate});
  final ValueChanged<int> navigate;
  @override
  Widget build(BuildContext context) {
    final c = context.watch<StudyController>(),
        today = dayKey(context.watch<StudyController>().clock());
    final open = c.of('task').where((e) => !e.flag('done')).length;
    final cards = c
        .of('card')
        .where((e) => e.text('due').compareTo(today) <= 0)
        .length;
    final minutes = c
        .of('session')
        .where((e) => e.text('date') == today)
        .fold<int>(0, (n, e) => n + e.number('minutes'));
    return pageList([
      PageTitle(
        'A little focus, every day.',
        '${friendlyDay(today)} • Your study overview',
      ),
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: accent,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'YOUR NEXT SMALL WIN',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 11,
                letterSpacing: 1.6,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              open == 0
                  ? 'Make space to learn.'
                  : '$open open ${open == 1 ? 'task' : 'tasks'}. One clear next step.',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Plan the work. Practise a little. Keep moving.',
              style: TextStyle(color: Colors.white70, height: 1.4),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          _Stat('$open', 'Open tasks', Icons.task_alt, () => navigate(1)),
          _Stat('$cards', 'Due cards', Icons.style_outlined, () => navigate(2)),
          _Stat(
            '$minutes',
            'Minutes today',
            Icons.timer_outlined,
            () => navigate(5),
          ),
        ],
      ),
      const SizedBox(height: 22),
      RevisionPriorityDeck(
        entries: c.entries,
        now: c.clock(),
        onOpen: (e) {
          if (e.kind == 'card') {
            practiseCard(context, e);
          } else {
            openEditor(context, 'task', entry: e);
          }
        },
      ),
      const SizedBox(height: 22),
      _WeekMinutes(c),
      if (c.entries.isEmpty) ...[
        const SizedBox(height: 22),
        Surface(
          child: Column(
            children: [
              const Text(
                'See how StudyMate works',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              const Text(
                'Try labelled sample tasks, cards and a study plan. You can edit or delete every sample.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: c.busy
                    ? null
                    : () async {
                        final yes = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Add sample study data?'),
                            content: const Text(
                              'Example subjects, tasks, flashcards and sessions will be added locally and queued for sync. They are not your own study history.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Add samples'),
                              ),
                            ],
                          ),
                        );
                        if (yes != true) return;
                        final ok = await c.addSamples();
                        if (context.mounted) {
                          message(
                            context,
                            ok
                                ? 'Sample data added.'
                                : c.error ?? 'Please retry.',
                          );
                        }
                      },
                icon: const Icon(Icons.auto_awesome_outlined),
                label: const Text('Try sample data'),
              ),
            ],
          ),
        ),
      ],
    ], keyName: 'dashboard');
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, this.icon, this.tap);
  final String value, label;
  final IconData icon;
  final VoidCallback tap;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 145,
    child: InkWell(
      onTap: tap,
      borderRadius: BorderRadius.circular(20),
      child: Surface(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: accent, size: 20),
            const SizedBox(height: 10),
            Text(
              value,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            Text(label, style: const TextStyle(fontSize: 12, color: muted)),
          ],
        ),
      ),
    ),
  );
}

class _WeekMinutes extends StatelessWidget {
  const _WeekMinutes(this.c);
  final StudyController c;
  @override
  Widget build(BuildContext context) {
    final now = c.clock();
    final days = List.generate(
      7,
      (i) => DateTime(now.year, now.month, now.day - 6 + i),
    );
    final amounts = days
        .map(
          (d) => c
              .of('session')
              .where((e) => e.text('date') == dayKey(d))
              .fold<int>(0, (n, e) => n + e.number('minutes')),
        )
        .toList();
    final max = math.max(1, amounts.reduce(math.max));
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your last 7 days',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Logged study minutes',
            style: TextStyle(fontSize: 12, color: muted),
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Semantics(
                    label:
                        '${friendlyDay(dayKey(days[i]))}: ${amounts[i]} minutes',
                    child: Tooltip(
                      message: '${amounts[i]} minutes',
                      child: Column(
                        children: [
                          SizedBox(
                            height: 70,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                width: 18,
                                height: math.max(4.0, 70 * amounts[i] / max),
                                decoration: BoxDecoration(
                                  color: i == 6
                                      ? accent
                                      : const Color(0xFFD9E0EF),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${days[i].day}',
                            style: const TextStyle(fontSize: 11, color: muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class TasksPage extends StatefulWidget {
  const TasksPage({super.key});
  @override
  State<TasksPage> createState() => _TasksState();
}

class _TasksState extends State<TasksPage> {
  String search = '', filter = 'Open';
  @override
  Widget build(BuildContext context) {
    final c = context.watch<StudyController>();
    final rows =
        c
            .of('task')
            .where(
              (e) =>
                  e.title.toLowerCase().contains(search.toLowerCase()) &&
                  (filter == 'All' || e.flag('done') == (filter == 'Done')),
            )
            .toList()
          ..sort((a, b) => a.text('due').compareTo(b.text('due')));
    return pageList([
      const PageTitle(
        'One task at a time.',
        'Assignments, deadlines and the work in between.',
      ),
      TextField(
        key: const Key('task-search'),
        decoration: const InputDecoration(
          hintText: 'Search tasks',
          prefixIcon: Icon(Icons.search),
        ),
        onChanged: (s) => setState(() => search = s),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        children: [
          for (final f in ['Open', 'Done', 'All'])
            ChoiceChip(
              label: Text(f),
              selected: filter == f,
              onSelected: (_) => setState(() => filter = f),
            ),
        ],
      ),
      const SizedBox(height: 18),
      if (rows.isEmpty)
        emptyCard(
          'No tasks here yet',
          'Add a task, adjust the filter or try a different search.',
        ),
      for (final e in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Checkbox(
                      value: e.flag('done'),
                      onChanged: c.busy || e.conflict != null
                          ? null
                          : (v) async {
                              final ok = await c.save('task', {
                                ...e.data,
                                'done': v!,
                              }, original: e);
                              if (!ok && context.mounted) {
                                message(context, c.error ?? 'Please retry.');
                              }
                            },
                    ),
                    Expanded(
                      child: Text(
                        e.title,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          decoration: e.flag('done')
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                    entryMenu(context, e),
                  ],
                ),
                Text(
                  '${c.subjectName(e)} • ${friendlyDay(e.text('due'))}',
                  style: const TextStyle(color: muted),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 5,
                  children: [
                    Text(
                      '${e.text('priority')} priority',
                      style: TextStyle(
                        color: e.text('priority') == 'high'
                            ? const Color(0xFFAF604E)
                            : accent,
                        fontSize: 12,
                      ),
                    ),
                    syncMark(e),
                  ],
                ),
                if (e.text('notes').isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    e.text('notes'),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ),
    ], keyName: 'tasks');
  }
}

class SubjectsPage extends StatelessWidget {
  const SubjectsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final c = context.watch<StudyController>(),
        now = context.watch<StudyController>().clock();
    final start = dayKey(
          DateTime(now.year, now.month, now.day - now.weekday + 1),
        ),
        end = dayKey(DateTime(now.year, now.month, now.day - now.weekday + 7));
    final rows = c.of('subject')..sort((a, b) => a.title.compareTo(b.title));
    return pageList([
      const PageTitle(
        'Your learning spaces.',
        'Keep subjects, goals and progress together.',
      ),
      if (rows.isEmpty)
        emptyCard(
          'Start with a subject',
          'Add a subject and a realistic weekly study goal.',
        ),
      for (final e in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Surface(
            child: Builder(
              builder: (context) {
                final mins = c
                    .of('session')
                    .where(
                      (s) =>
                          s.text('subjectId') == e.id &&
                          s.text('date').compareTo(start) >= 0 &&
                          s.text('date').compareTo(end) <= 0,
                    )
                    .fold<int>(0, (n, s) => n + s.number('minutes'));
                final tasks = c
                    .of('task')
                    .where(
                      (t) => t.text('subjectId') == e.id && !t.flag('done'),
                    )
                    .length;
                final color = subjectColor(e.text('color'));
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.menu_book_outlined, color: color),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            e.title,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        entryMenu(context, e),
                      ],
                    ),
                    const SizedBox(height: 14),
                    LinearProgressIndicator(
                      value: (mins / math.max(1, e.number('goal'))).clamp(
                        0.0,
                        1.0,
                      ),
                      color: color,
                      backgroundColor: color.withValues(alpha: .1),
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '$mins / ${e.number('goal')} minutes this week',
                      style: const TextStyle(color: muted),
                    ),
                    const SizedBox(height: 8),
                    Text('$tasks open tasks'),
                    const SizedBox(height: 8),
                    syncMark(e),
                  ],
                );
              },
            ),
          ),
        ),
    ], keyName: 'subjects');
  }
}

Future<void> practiseCard(BuildContext context, StudyEntry e) async {
  final c = context.read<StudyController>();
  bool reveal = false;
  final interval = await showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(e.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(c.subjectName(e), style: const TextStyle(color: muted)),
              const SizedBox(height: 18),
              if (reveal)
                Text(e.text('answer'))
              else
                const Text(
                  'Think of your answer, then reveal the back of the card.',
                ),
              const SizedBox(height: 16),
              if (reveal)
                const Text(
                  'When would you like to review it again?',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
            ],
          ),
        ),
        actions: reveal
            ? [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 1),
                  child: const Text('Tomorrow'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 3),
                  child: const Text('3 days'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, 7),
                  child: const Text('1 week'),
                ),
              ]
            : [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
                FilledButton(
                  onPressed: () => set(() => reveal = true),
                  child: const Text('Reveal answer'),
                ),
              ],
      ),
    ),
  );
  if (interval == null) return;
  final ok = await c.save('card', {
    ...e.data,
    'reviews': e.number('reviews') + 1,
    'due': dayKey(c.clock().add(Duration(days: interval))),
  }, original: e);
  if (context.mounted) {
    message(
      context,
      ok
          ? 'Review saved. Next review in $interval days.'
          : c.error ?? 'Could not save this review.',
    );
  }
}

class CardsPage extends StatefulWidget {
  const CardsPage({super.key});
  @override
  State<CardsPage> createState() => _CardsState();
}

class _CardsState extends State<CardsPage> {
  String search = '';
  bool dueOnly = true;
  @override
  Widget build(BuildContext context) {
    final c = context.watch<StudyController>();
    final today = dayKey(c.clock());
    final rows =
        c
            .of('card')
            .where(
              (e) =>
                  e.title.toLowerCase().contains(search.toLowerCase()) &&
                  (!dueOnly || e.text('due').compareTo(today) <= 0),
            )
            .toList()
          ..sort((a, b) => a.text('due').compareTo(b.text('due')));
    return pageList([
      const PageTitle(
        'A little revision sticks.',
        'Question, recall, reveal and choose your next review.',
      ),
      TextField(
        decoration: const InputDecoration(
          hintText: 'Search flashcards',
          prefixIcon: Icon(Icons.search),
        ),
        onChanged: (v) => setState(() => search = v),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Show cards due for review'),
        value: dueOnly,
        onChanged: (v) => setState(() => dueOnly = v),
      ),
      if (rows.isEmpty)
        emptyCard(
          'No cards to review',
          'Add your own cards or turn off the due-only filter.',
        ),
      for (final e in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        e.title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    entryMenu(context, e),
                  ],
                ),
                Text(
                  '${c.subjectName(e)} • ${e.number('reviews')} reviews',
                  style: const TextStyle(color: muted),
                ),
                const SizedBox(height: 10),
                Text('Next review: ${friendlyDay(e.text('due'))}'),
                const SizedBox(height: 10),
                syncMark(e),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: c.busy || e.conflict != null
                      ? null
                      : () => practiseCard(context, e),
                  icon: const Icon(Icons.flip_outlined),
                  label: const Text('Practise'),
                ),
              ],
            ),
          ),
        ),
    ], keyName: 'cards');
  }
}

class SessionsPage extends StatefulWidget {
  const SessionsPage({super.key});
  @override
  State<SessionsPage> createState() => _SessionsState();
}

class _SessionsState extends State<SessionsPage> {
  Timer? ticker;
  DateTime? started;
  @override
  void initState() {
    super.initState();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && started != null) setState(() {});
    });
  }

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<StudyController>();
    final rows = c.of('session')
      ..sort((a, b) => b.text('date').compareTo(a.text('date')));
    final secs = started == null ? 0 : c.clock().difference(started!).inSeconds;
    return pageList([
      const PageTitle(
        'Make time to understand.',
        'Record focused study and see where your time goes.',
      ),
      Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Focus timer',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Text(
              '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}',
              style: const TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
            const Text(
              'The running timer is kept while this app stays open. Save the session to keep a permanent record.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: c.busy
                      ? null
                      : () async {
                          if (started == null) {
                            setState(() => started = c.clock());
                          } else {
                            final saved = await openEditor(
                              context,
                              'session',
                              seed: {
                                'title': 'Focus session',
                                'date': dayKey(started!),
                                'minutes': math.min(
                                  1440,
                                  math.max(1, (secs / 60).ceil()),
                                ),
                              },
                            );
                            if (saved && mounted) {
                              setState(() => started = null);
                            }
                          }
                        },
                  icon: Icon(started == null ? Icons.play_arrow : Icons.check),
                  label: Text(started == null ? 'Start focus' : 'Save session'),
                ),
                if (started != null)
                  TextButton(
                    onPressed: () => setState(() => started = null),
                    child: const Text('Reset'),
                  ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 22),
      Text(
        '${rows.fold<int>(0, (n, e) => n + e.number('minutes'))} minutes recorded',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 14),
      if (rows.isEmpty)
        emptyCard(
          'Your first session starts here',
          'Use the timer or add a completed study session.',
        ),
      for (final e in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        e.title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    entryMenu(context, e),
                  ],
                ),
                Text('${c.subjectName(e)} • ${e.number('minutes')} minutes'),
                const SizedBox(height: 7),
                Text(
                  friendlyDay(e.text('date')),
                  style: const TextStyle(color: muted),
                ),
                if (e.text('notes').isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(e.text('notes')),
                ],
                const SizedBox(height: 8),
                syncMark(e),
              ],
            ),
          ),
        ),
    ], keyName: 'sessions');
  }
}

class PlannerPage extends StatefulWidget {
  const PlannerPage({super.key});
  @override
  State<PlannerPage> createState() => _PlannerState();
}

class _PlannerState extends State<PlannerPage> {
  DateTime? selected;
  int weekOffset = 0;
  @override
  Widget build(BuildContext context) {
    final c = context.watch<StudyController>(),
        now = context.watch<StudyController>().clock();
    selected ??= localDay(now);
    final anchor = DateTime(
      now.year,
      now.month,
      now.day - now.weekday + 1 + 7 * weekOffset,
    );
    final days = List.generate(
      7,
      (i) => DateTime(anchor.year, anchor.month, anchor.day + i),
    );
    final rows =
        c.of('plan').where((e) => e.text('date') == dayKey(selected!)).toList()
          ..sort((a, b) => a.text('time').compareTo(b.text('time')));
    return pageList([
      const PageTitle(
        'Give your week some space.',
        'Choose a day and make a realistic study plan.',
      ),
      Row(
        children: [
          IconButton(
            tooltip: 'Previous week',
            onPressed: () => setState(() {
              weekOffset--;
              selected = anchor.subtract(const Duration(days: 7));
            }),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              'Week of ${friendlyDay(dayKey(anchor))}',
              textAlign: TextAlign.center,
            ),
          ),
          IconButton(
            tooltip: 'Next week',
            onPressed: () => setState(() {
              weekOffset++;
              selected = anchor.add(const Duration(days: 7));
            }),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final d in days)
            ChoiceChip(
              label: Text(friendlyDay(dayKey(d))),
              selected: dayKey(selected!) == dayKey(d),
              onSelected: (_) => setState(() => selected = d),
            ),
        ],
      ),
      const SizedBox(height: 18),
      OutlinedButton.icon(
        onPressed: c.busy
            ? null
            : () => openEditor(
                context,
                'plan',
                seed: {'date': dayKey(selected!)},
              ),
        icon: const Icon(Icons.add),
        label: const Text('Plan this day'),
      ),
      const SizedBox(height: 20),
      Text(
        friendlyDay(dayKey(selected!)),
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 14),
      if (rows.isEmpty)
        emptyCard('Room to learn', 'Add a study block for this date.'),
      for (final e in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        e.title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    entryMenu(context, e),
                  ],
                ),
                Text(
                  '${e.text('time')} • ${e.number('minutes')} minutes • ${c.subjectName(e)}',
                ),
                const SizedBox(height: 8),
                syncMark(e),
              ],
            ),
          ),
        ),
    ], keyName: 'planner');
  }
}
