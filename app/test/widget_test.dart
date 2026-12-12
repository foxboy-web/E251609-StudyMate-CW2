import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:studymate/app.dart';
import 'package:studymate/data/local_store.dart';
import 'package:studymate/data/repository.dart';
import 'package:studymate/presentation/controller.dart';
import 'package:studymate/domain/entry.dart';

// The screen tests use an immediate store. Real SQLite is exercised in sync_test
// and the real-HTTP host test, independently of Flutter's fake timer zone.
class UiStore extends LocalStore {
  UiStore() : super(factory: databaseFactoryFfiNoIsolate);
  final records = <String, StudyEntry>{};
  final settings = <String, String>{};
  @override
  Future<List<StudyEntry>> all() async => records.values.toList();
  @override
  Future<String?> setting(String key) async => settings[key];
  @override
  Future<void> setSetting(String key, String value) async {
    settings[key] = value;
  }

  @override
  Future<void> save(
    String kind,
    Map<String, dynamic> data, {
    StudyEntry? original,
    bool deleted = false,
  }) async {
    final id = original?.id ?? newId();
    records[id] = StudyEntry(
      id: id,
      kind: kind,
      data: data,
      dirty: true,
      deleted: deleted,
      mutationId: newId(),
      revision: (original?.revision ?? 0) + 1,
    );
  }
}

void main() {
  WidgetController.hitTestWarningShouldBeFatal = true;
  late UiStore store;
  late StudyRepository repo;
  setUp(() {
    store = UiStore();
    repo = StudyRepository(store);
  });
  Future<void> start(WidgetTester tester, {bool samples = false}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await store.all();
      await tester.pumpWidget(
        StudyMateApp(repository: repo, clock: () => DateTime(2026, 11, 29)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    if (samples) {
      await tester.runAsync(
        () => tester
            .element(find.byKey(const Key('open-sync')))
            .read<StudyController>()
            .addSamples(),
      );
      await tester.pumpAndSettle();
    }
  }

  Future<void> finish(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  }

  Future<void> page(WidgetTester t, String name) async {
    await t.tap(find.byTooltip('Open navigation menu'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.widgetWithText(ListTile, name));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ListTile, name));
    await t.pumpAndSettle();
  }

  Future<void> save(WidgetTester t) async {
    t.testTextInput.hide();
    await t.scrollUntilVisible(
      find.byKey(const Key('save-entry')),
      230,
      scrollable: find.byType(Scrollable).last,
    );
    await t.runAsync(() async {
      await t.tap(find.byKey(const Key('save-entry')));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 5));
  }

  testWidgets('All six screens render at phone width with sample data', (
    t,
  ) async {
    await start(t, samples: true);
    for (final name in [
      'Tasks',
      'Flashcards',
      'Weekly planner',
      'Subjects',
      'Study sessions',
      'Overview',
    ]) {
      await page(t, name);
      expect(t.takeException(), isNull, reason: name);
    }
    await finish(t);
  });
  testWidgets('Create a task offline, edit it and delete it through the UI', (
    t,
  ) async {
    await start(t);
    await page(t, 'Tasks');
    await t.tap(find.byKey(const Key('add-entry')));
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const Key('entry-title')),
      'Submit coursework',
    );
    await save(t);
    expect(((await t.runAsync(repo.all))!).single.title, 'Submit coursework');
    final id = ((await t.runAsync(repo.all))!).single.id;
    await t.tap(find.byKey(Key('menu-$id')));
    await t.pumpAndSettle();
    await t.tap(find.text('Edit'));
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const Key('entry-title')),
      'Submit checked coursework',
    );
    await save(t);
    expect(
      ((await t.runAsync(repo.all))!).single.title,
      'Submit checked coursework',
    );
    await t.tap(find.byKey(Key('menu-$id')));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      await t.tap(find.widgetWithText(FilledButton, 'Delete'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await t.pumpAndSettle();
    expect(((await t.runAsync(repo.all))!).single.deleted, isTrue);
    await finish(t);
  });
  testWidgets('Flashcard review reveals answer then reschedules locally', (
    t,
  ) async {
    await start(t, samples: true);
    await page(t, 'Flashcards');
    final before = ((await t.runAsync(repo.all))!)
        .where((e) => e.kind == 'card')
        .fold(0, (int n, e) => n + e.number('reviews'));
    await t.tap(find.text('Practise').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Reveal answer'));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      await t.tap(find.text('3 days'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await t.pumpAndSettle();
    final after = ((await t.runAsync(repo.all))!)
        .where((e) => e.kind == 'card')
        .fold(0, (int n, e) => n + e.number('reviews'));
    expect(after, before + 1);
    await finish(t);
  });
  testWidgets('Empty title cannot be saved and draft can be discarded', (
    t,
  ) async {
    await start(t);
    await t.tap(find.byKey(const Key('add-entry')));
    await t.pumpAndSettle();
    await save(t);
    expect((await t.runAsync(repo.all))!, isEmpty);
    expect(find.text('Enter Title.'), findsOneWidget);
    await t.enterText(find.byKey(const Key('entry-title')), 'Unsaved draft');
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    await t.tap(find.text('Discard'));
    await t.pumpAndSettle();
    expect((await t.runAsync(repo.all))!, isEmpty);
    await finish(t);
  });
  testWidgets('Subject, card, planner and session forms save valid records', (
    t,
  ) async {
    await start(t);
    for (final item in [
      ['Subjects', 'subject'],
      ['Flashcards', 'card'],
      ['Weekly planner', 'plan'],
      ['Study sessions', 'session'],
    ]) {
      await page(t, item[0]);
      if (item[1] == 'plan') {
        await t.tap(find.text('Plan this day'));
      } else {
        await t.tap(find.byKey(const Key('add-entry')));
      }
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('entry-title')), 'UI ${item[1]}');
      if (item[1] == 'card') {
        await t.enterText(find.byKey(const Key('Answer')), 'A helpful answer');
      }
      await save(t);
      final records = (await t.runAsync(repo.all))!;
      expect(
        records.where((e) => e.kind == item[1]).single.title,
        'UI ${item[1]}',
      );
    }
    await finish(t);
  });
  testWidgets('Small phone with larger text keeps six screens usable', (
    t,
  ) async {
    await start(t, samples: true);
    t.view.physicalSize = const Size(320, 740);
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    for (final name in [
      'Tasks',
      'Flashcards',
      'Weekly planner',
      'Subjects',
      'Study sessions',
      'Overview',
    ]) {
      await page(t, name);
      expect(t.takeException(), isNull, reason: name);
    }
    await finish(t);
  });
}
