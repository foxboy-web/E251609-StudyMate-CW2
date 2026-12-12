import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../domain/entry.dart';
import '../domain/validation.dart';
import 'controller.dart';
import 'theme.dart';

String kindLabel(String kind) => switch (kind) {
  'subject' => 'subject',
  'task' => 'task',
  'card' => 'flashcard',
  'session' => 'study session',
  _ => 'study plan',
};
Future<bool> openEditor(
  BuildContext context,
  String kind, {
  StudyEntry? entry,
  Map<String, dynamic>? seed,
}) async {
  final result = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (_) => EntryEditor(kind: kind, entry: entry, seed: seed),
    ),
  );
  if (context.mounted && result == true) {
    message(
      context,
      entry == null ? 'Saved on this device.' : 'Changes saved on this device.',
    );
  }
  return result == true;
}

class EntryEditor extends StatefulWidget {
  const EntryEditor({super.key, required this.kind, this.entry, this.seed});
  final String kind;
  final StudyEntry? entry;
  final Map<String, dynamic>? seed;
  @override
  State<EntryEditor> createState() => _EditorState();
}

class _EditorState extends State<EntryEditor> {
  final form = GlobalKey<FormState>();
  final title = TextEditingController(),
      answer = TextEditingController(),
      notes = TextEditingController(),
      amount = TextEditingController();
  late DateTime date;
  String subject = '', color = 'blue', priority = 'medium', time = '17:00';
  bool done = false, dirty = false, leaving = false;
  @override
  void initState() {
    super.initState();
    final d = widget.entry?.data ?? widget.seed ?? {};
    title.text = '${d[widget.kind == 'card' ? 'question' : 'title'] ?? ''}';
    answer.text = '${d['answer'] ?? ''}';
    notes.text = '${d['notes'] ?? ''}';
    amount.text =
        '${d[widget.kind == 'subject' ? 'goal' : 'minutes'] ?? (widget.kind == 'subject' ? 180 : 25)}';
    subject = '${d['subjectId'] ?? ''}';
    color = '${d['color'] ?? 'blue'}';
    priority = '${d['priority'] ?? 'medium'}';
    time = '${d['time'] ?? '17:00'}';
    done = d['done'] == true;
    date =
        DateTime.tryParse('${d['due'] ?? d['date'] ?? ''}') ??
        context.read<StudyController>().clock();
    for (final c in [title, answer, notes, amount]) {
      c.addListener(() {
        if (!dirty && mounted) setState(() => dirty = true);
      });
    }
  }

  @override
  void dispose() {
    for (final c in [title, answer, notes, amount]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> leave() async {
    if (context.read<StudyController>().writing) return;
    if (dirty) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Discard changes?'),
          content: const Text('Your unsaved draft will be lost.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep editing'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
    }
    setState(() => leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Map<String, dynamic> collect() => switch (widget.kind) {
    'subject' => {
      'title': title.text.trim(),
      'color': color,
      'goal': int.tryParse(amount.text.trim()) ?? -1,
    },
    'task' => {
      'title': title.text.trim(),
      'subjectId': subject,
      'due': dayKey(date),
      'priority': priority,
      'done': done,
      'notes': notes.text.trim(),
    },
    'card' => {
      'question': title.text.trim(),
      'answer': answer.text.trim(),
      'subjectId': subject,
      'due': dayKey(date),
      'reviews': widget.entry?.number('reviews') ?? 0,
    },
    'session' => {
      'title': title.text.trim(),
      'subjectId': subject,
      'date': dayKey(date),
      'minutes': int.tryParse(amount.text.trim()) ?? -1,
      'notes': notes.text.trim(),
    },
    _ => {
      'title': title.text.trim(),
      'subjectId': subject,
      'date': dayKey(date),
      'time': time,
      'minutes': int.tryParse(amount.text.trim()) ?? -1,
    },
  };
  Future<void> save() async {
    FocusScope.of(context).unfocus();
    if (!form.currentState!.validate()) return;
    final d = collect(), c = context.read<StudyController>();
    final validation = validateEntry(widget.kind, d);
    if (validation != null) {
      message(context, validation);
      return;
    }
    final ok = await c.save(widget.kind, d, original: widget.entry);
    if (!mounted) return;
    if (ok) {
      setState(() {
        dirty = false;
        leaving = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context, true);
      });
    } else {
      message(context, c.error ?? 'Please try again.');
    }
  }

  Widget field(
    String label,
    TextEditingController controller, {
    bool numeric = false,
    int lines = 1,
    int max = 200,
    bool required = true,
    String? keyName,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: TextFormField(
      key: Key(keyName ?? label),
      controller: controller,
      enabled: !context.watch<StudyController>().writing,
      keyboardType: numeric
          ? TextInputType.number
          : lines > 1
          ? TextInputType.multiline
          : TextInputType.text,
      maxLines: lines,
      maxLength: max,
      decoration: InputDecoration(labelText: label, counterText: ''),
      validator: (s) {
        if (required && (s == null || s.trim().isEmpty)) return 'Enter $label.';
        if (numeric &&
            (int.tryParse(s ?? '') == null ||
                !RegExp(r'^\d+$').hasMatch((s ?? '').trim()))) {
          return 'Enter a whole number, 0 or more.';
        }
        return null;
      },
    ),
  );
  @override
  Widget build(BuildContext context) {
    final c = context.watch<StudyController>();
    final subjects = c.of('subject');
    if (subject.isNotEmpty && !subjects.any((s) => s.id == subject)) {
      subject = '';
    }
    return PopScope(
      canPop: leaving || (!dirty && !c.writing),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            '${widget.entry == null ? 'New' : 'Edit'} ${kindLabel(widget.kind)}',
          ),
          leading: IconButton(
            onPressed: c.writing ? null : leave,
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 650),
              child: Form(
                key: form,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    PageTitle(
                      widget.entry == null
                          ? 'Make a little progress.'
                          : 'Keep it up to date.',
                      'Saved locally first. Synchronised when the server is available.',
                    ),
                    field(
                      widget.kind == 'card' ? 'Question' : 'Title',
                      title,
                      keyName: 'entry-title',
                    ),
                    if (widget.kind == 'card')
                      field('Answer', answer, lines: 4, max: 2000),
                    if (widget.kind != 'subject')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: DropdownButtonFormField<String>(
                          initialValue: subject,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Subject',
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('Unassigned'),
                            ),
                            for (final s in subjects)
                              DropdownMenuItem(
                                value: s.id,
                                child: Text(
                                  s.title,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: c.writing
                              ? null
                              : (v) => setState(() {
                                  subject = v ?? '';
                                  dirty = true;
                                }),
                        ),
                      ),
                    if (widget.kind == 'subject')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: DropdownButtonFormField<String>(
                          initialValue: color,
                          decoration: const InputDecoration(
                            labelText: 'Colour',
                          ),
                          items: [
                            for (final value in [
                              'blue',
                              'green',
                              'orange',
                              'purple',
                              'rose',
                            ])
                              DropdownMenuItem(
                                value: value,
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.circle,
                                      color: subjectColor(value),
                                      size: 16,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(value),
                                  ],
                                ),
                              ),
                          ],
                          onChanged: (v) => setState(() {
                            color = v!;
                            dirty = true;
                          }),
                        ),
                      ),
                    if (widget.kind != 'subject')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: OutlinedButton.icon(
                          key: const Key('entry-date'),
                          onPressed: c.writing
                              ? null
                              : () async {
                                  final value = await showDatePicker(
                                    context: context,
                                    initialDate: date,
                                    firstDate: DateTime(2000),
                                    lastDate: DateTime(2100, 12, 31),
                                  );
                                  if (value != null && mounted) {
                                    setState(() {
                                      date = value;
                                      dirty = true;
                                    });
                                  }
                                },
                          icon: const Icon(
                            Icons.calendar_today_outlined,
                            size: 18,
                          ),
                          label: Text(
                            '${widget.kind == 'task' || widget.kind == 'card' ? 'Due' : 'Date'}: ${friendlyDay(dayKey(date))}',
                          ),
                        ),
                      ),
                    if (widget.kind == 'task') ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: DropdownButtonFormField<String>(
                          initialValue: priority,
                          decoration: const InputDecoration(
                            labelText: 'Priority',
                          ),
                          items: [
                            for (final v in ['high', 'medium', 'low'])
                              DropdownMenuItem(value: v, child: Text(v)),
                          ],
                          onChanged: (v) => setState(() {
                            priority = v!;
                            dirty = true;
                          }),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Completed'),
                        value: done,
                        onChanged: (v) => setState(() {
                          done = v;
                          dirty = true;
                        }),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (['subject', 'session', 'plan'].contains(widget.kind))
                      field(
                        widget.kind == 'subject'
                            ? 'Weekly goal in minutes'
                            : 'Minutes',
                        amount,
                        numeric: true,
                        max: 5,
                      ),
                    if (widget.kind == 'plan')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final parts = time.split(':');
                            final v = await showTimePicker(
                              context: context,
                              initialTime: TimeOfDay(
                                hour: int.parse(parts[0]),
                                minute: int.parse(parts[1]),
                              ),
                            );
                            if (v != null && mounted) {
                              setState(() {
                                time =
                                    '${v.hour.toString().padLeft(2, '0')}:${v.minute.toString().padLeft(2, '0')}';
                                dirty = true;
                              });
                            }
                          },
                          icon: const Icon(Icons.schedule),
                          label: Text('Start time: $time'),
                        ),
                      ),
                    if (['task', 'session'].contains(widget.kind))
                      field(
                        'Notes',
                        notes,
                        lines: 3,
                        max: 2000,
                        required: false,
                      ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      key: const Key('save-entry'),
                      onPressed: c.busy ? null : save,
                      icon: const Icon(Icons.check),
                      label: Text(
                        c.writing
                            ? 'Saving…'
                            : 'Save ${kindLabel(widget.kind)}',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
