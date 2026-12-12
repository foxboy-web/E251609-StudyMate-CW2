import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'controller.dart';
import 'editor.dart';
import 'pages.dart';
import 'sync_page.dart';
import 'theme.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeState();
}

class _HomeState extends State<HomeShell> with WidgetsBindingObserver {
  int index = 0;
  Timer? retry;
  static const names = [
    'Overview',
    'Tasks',
    'Flashcards',
    'Weekly planner',
    'Subjects',
    'Study sessions',
  ];
  static const icons = [
    Icons.dashboard_outlined,
    Icons.task_alt,
    Icons.style_outlined,
    Icons.date_range_outlined,
    Icons.menu_book_outlined,
    Icons.timer_outlined,
  ];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    retry = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        final c = context.read<StudyController>();
        c.refresh();
        unawaited(c.sync());
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(context.read<StudyController>().sync());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final c = context.read<StudyController>();
      c.refresh();
      unawaited(c.sync());
    }
  }

  @override
  void dispose() {
    retry?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> more() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Subjects'),
              onTap: () => Navigator.pop(ctx, 4),
            ),
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('Study sessions'),
              onTap: () => Navigator.pop(ctx, 5),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (selected != null && mounted) setState(() => index = selected);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<StudyController>();
    final kind = ['task', 'task', 'card', 'plan', 'subject', 'session'][index];
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_stories_outlined, color: accent),
            SizedBox(width: 10),
            Flexible(
              child: Text(
                'studymate',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.5,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('open-sync'),
            tooltip: 'Sync and connection',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SyncPage()),
            ),
            icon: c.syncing
                ? const SizedBox(
                    width: 21,
                    height: 21,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Badge(
                    isLabelVisible: c.pending > 0,
                    label: Text('${c.pending}'),
                    child: Icon(
                      c.offline
                          ? Icons.cloud_off_outlined
                          : c.syncError != null
                          ? Icons.cloud_off_outlined
                          : Icons.cloud_sync_outlined,
                    ),
                  ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              const Padding(
                padding: EdgeInsets.all(24),
                child: PageTitle('StudyMate', 'Make learning a steady habit.'),
              ),
              for (var i = 0; i < 6; i++)
                ListTile(
                  selected: index == i,
                  leading: Icon(icons[i]),
                  title: Text(names[i]),
                  onTap: () {
                    Navigator.pop(context);
                    setState(() => index = i);
                  },
                ),
              ListTile(
                leading: const Icon(Icons.sync),
                title: const Text('Sync and connection'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SyncPage()),
                  );
                },
              ),
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Local first. Your progress stays available offline.',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: c.loading
                ? const Center(child: CircularProgressIndicator())
                : c.error != null && c.entries.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(c.error!),
                        TextButton(
                          onPressed: c.load,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      if (c.offline ||
                          c.syncError != null ||
                          c.conflicts.isNotEmpty)
                        Material(
                          color: const Color(0xFFECEFF7),
                          child: InkWell(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const SyncPage(),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 9,
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.cloud_off_outlined,
                                    size: 17,
                                    color: accent,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      c.conflicts.isNotEmpty
                                          ? '${c.conflicts.length} sync conflicts need a choice'
                                          : c.offline
                                          ? 'Offline mode • ${c.pending} changes pending'
                                          : 'Saved locally • server unavailable',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: accent,
                                      ),
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right, size: 18),
                                ],
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: IndexedStack(
                          index: index,
                          children: [
                            DashboardPage(
                              navigate: (v) => setState(() => index = v),
                            ),
                            const TasksPage(),
                            const CardsPage(),
                            const PlannerPage(),
                            const SubjectsPage(),
                            const SessionsPage(),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
      floatingActionButton: c.loading || index == 3
          ? null
          : FloatingActionButton.extended(
              key: const Key('add-entry'),
              onPressed: c.busy ? null : () => openEditor(context, kind),
              backgroundColor: accent,
              foregroundColor: Colors.white,
              elevation: 0,
              icon: const Icon(Icons.add),
              label: Text('Add ${kindLabel(kind)}'),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index < 4 ? index : 4,
        onDestinationSelected: (v) {
          if (v == 4) {
            more();
          } else {
            setState(() => index = v);
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Home',
          ),
          NavigationDestination(icon: Icon(Icons.task_alt), label: 'Tasks'),
          NavigationDestination(
            icon: Icon(Icons.style_outlined),
            label: 'Cards',
          ),
          NavigationDestination(
            icon: Icon(Icons.date_range_outlined),
            label: 'Planner',
          ),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
        ],
      ),
    );
  }
}
