import 'package:flutter/material.dart';
import '../domain/entry.dart';
import 'theme.dart';

/// A custom control combining deadline urgency, task priority and due review cards.
class RevisionPriorityDeck extends StatefulWidget {
  const RevisionPriorityDeck({
    super.key,
    required this.entries,
    required this.now,
    required this.onOpen,
  });
  final List<StudyEntry> entries;
  final DateTime now;
  final ValueChanged<StudyEntry> onOpen;
  @override
  State<RevisionPriorityDeck> createState() => _DeckState();
}

class _DeckState extends State<RevisionPriorityDeck> {
  bool reviewsFirst = false;
  @override
  Widget build(BuildContext context) {
    final items = priorityItems(widget.entries, widget.now);
    if (reviewsFirst) {
      items.sort((a, b) {
        final sa = a.score + (a.entry.kind == 'card' ? 30 : 0),
            sb = b.score + (b.entry.kind == 'card' ? 30 : 0);
        return sb.compareTo(sa);
      });
    }
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'What needs your attention',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('Deadlines first'),
                selected: !reviewsFirst,
                onSelected: (_) => setState(() => reviewsFirst = false),
              ),
              ChoiceChip(
                label: const Text('Reviews first'),
                selected: reviewsFirst,
                onSelected: (_) => setState(() => reviewsFirst = true),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Nothing urgent. Add a task or a revision card to plan your next step.',
                style: TextStyle(color: muted),
              ),
            ),
          for (final item in items.take(4))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                item.entry.kind == 'card'
                    ? Icons.style_outlined
                    : Icons.task_alt,
                color: accent,
              ),
              title: Text(
                item.entry.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${item.explanation} • ${item.entry.kind == 'card' ? 'Revision card' : '${item.entry.text('priority')} priority'}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => widget.onOpen(item.entry),
            ),
          const SizedBox(height: 8),
          const Text(
            'Ranked by overdue days, deadline proximity and task priority. Reviews first adds weight to due flashcards.',
            style: TextStyle(fontSize: 12, color: muted, height: 1.4),
          ),
        ],
      ),
    );
  }
}
