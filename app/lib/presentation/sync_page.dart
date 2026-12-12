import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../domain/entry.dart';
import 'controller.dart';
import 'theme.dart';

class SyncPage extends StatefulWidget {
  const SyncPage({super.key});
  @override
  State<SyncPage> createState() => _SyncState();
}

class _SyncState extends State<SyncPage> {
  final url = TextEditingController(), token = TextEditingController();
  bool hidden = true;
  @override
  void initState() {
    super.initState();
    final c = context.read<StudyController>();
    url.text = c.baseUrl;
    token.text = c.token;
  }

  @override
  void dispose() {
    url.dispose();
    token.dispose();
    super.dispose();
  }

  Future<void> connect() async {
    final c = context.read<StudyController>();
    try {
      await c.configure(url.text, token.text);
      await c.sync();
      if (mounted) {
        message(
          context,
          c.syncError ??
              (c.offline
                  ? 'Connection saved. Turn off offline mode to sync.'
                  : 'Sync completed.'),
        );
      }
    } catch (e) {
      if (mounted) {
        message(
          context,
          e is StateError
              ? e.message
              : 'Could not save the connection settings.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<StudyController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Sync and connection')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                PageTitle(
                  c.syncing
                      ? 'Syncing your progress…'
                      : c.offline
                      ? 'Working offline.'
                      : c.syncError != null
                      ? 'Your changes are safe here.'
                      : 'Keep your learning together.',
                  '${c.pending} pending changes • ${c.conflicts.length} conflicts to review',
                ),
                Surface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Work offline'),
                        subtitle: const Text(
                          'Pause network requests and keep using local records.',
                        ),
                        value: c.offline,
                        onChanged: c.busy ? null : c.setOffline,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        c.lastSync == null
                            ? 'No successful sync yet.'
                            : 'Last synced ${DateFormat('d MMM, HH:mm').format(c.lastSync!)}',
                        style: const TextStyle(color: muted),
                      ),
                      if (c.syncError != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          c.syncError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: c.busy || c.offline || !c.configured
                            ? null
                            : c.sync,
                        icon: const Icon(Icons.sync),
                        label: const Text('Sync now'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Backend connection',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Enter the StudyMate server address and token supplied with your backend setup.',
                  style: TextStyle(color: muted),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: url,
                  enabled: !c.busy,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Server URL',
                    hintText: 'http://10.0.2.2:8000',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: token,
                  enabled: !c.busy,
                  obscureText: hidden,
                  decoration: InputDecoration(
                    labelText: 'API token',
                    suffixIcon: IconButton(
                      tooltip: hidden ? 'Show token' : 'Hide token',
                      onPressed: () => setState(() => hidden = !hidden),
                      icon: Icon(
                        hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: c.busy ? null : connect,
                  child: const Text('Save connection and sync'),
                ),
                if (c.conflicts.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  const Text(
                    'Review conflicting changes',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Both copies are kept until you choose. Keeping the device copy sends that choice on the next sync.',
                    style: TextStyle(color: muted),
                  ),
                  const SizedBox(height: 16),
                ],
                for (final local in c.conflicts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Surface(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            local.title,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 14),
                          _CopyView('On this device', local),
                          const Divider(height: 24),
                          _CopyView(
                            'On the server',
                            StudyEntry.remote(local.conflict!),
                          ),
                          const SizedBox(height: 18),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              OutlinedButton(
                                onPressed: c.busy
                                    ? null
                                    : () async {
                                        final ok = await c.resolve(
                                          local,
                                          false,
                                        );
                                        if (context.mounted) {
                                          message(
                                            context,
                                            ok
                                                ? 'Server copy selected.'
                                                : c.error ?? 'Please retry.',
                                          );
                                        }
                                      },
                                child: const Text('Use server copy'),
                              ),
                              FilledButton(
                                onPressed: c.busy
                                    ? null
                                    : () async {
                                        final remote = StudyEntry.remote(
                                          local.conflict!,
                                        );
                                        final yes = await showDialog<bool>(
                                          context: context,
                                          builder: (ctx) => AlertDialog(
                                            title: const Text(
                                              'Keep the device copy?',
                                            ),
                                            content: Text(
                                              remote.deleted && !local.deleted
                                                  ? 'This restores the record on the server using your device copy.'
                                                  : local.deleted
                                                  ? 'This confirms your local deletion on the server.'
                                                  : 'This replaces the server copy with your local changes after sync.',
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx, false),
                                                child: const Text('Cancel'),
                                              ),
                                              FilledButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx, true),
                                                child: const Text(
                                                  'Keep device copy',
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (yes != true) return;
                                        final ok = await c.resolve(local, true);
                                        if (context.mounted) {
                                          message(
                                            context,
                                            ok
                                                ? 'Device copy kept and queued for sync.'
                                                : c.error ?? 'Please retry.',
                                          );
                                        }
                                      },
                                child: const Text('Keep device copy'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                const Text(
                  'The backend is for one learner’s dataset. Reconnecting the same server keeps its sync history. A different database is blocked so unrelated datasets are not merged.',
                  style: TextStyle(fontSize: 12, color: muted, height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CopyView extends StatelessWidget {
  const _CopyView(this.label, this.entry);
  final String label;
  final StudyEntry entry;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(color: accent, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 6),
      if (entry.deleted)
        const Text('Deleted')
      else ...[
        Text(entry.title),
        if (entry.text('answer').isNotEmpty)
          Text(
            entry.text('answer'),
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
          ),
        if (entry.text('due').isNotEmpty)
          Text('Due ${friendlyDay(entry.text('due'))}'),
        if (entry.text('date').isNotEmpty)
          Text('Date ${friendlyDay(entry.text('date'))}'),
        if (entry.data.containsKey('done'))
          Text(entry.flag('done') ? 'Completed' : 'Not completed'),
        if (entry.text('priority').isNotEmpty)
          Text('Priority: ${entry.text('priority')}'),
        if (entry.number('goal') > 0)
          Text('Weekly goal: ${entry.number('goal')} minutes'),
        if (entry.number('minutes') > 0)
          Text('${entry.number('minutes')} minutes'),
        if (entry.text('time').isNotEmpty) Text('Starts ${entry.text('time')}'),
        if (entry.text('notes').isNotEmpty)
          Text(
            entry.text('notes'),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    ],
  );
}
