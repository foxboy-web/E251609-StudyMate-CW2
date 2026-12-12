import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'data/repository.dart';
import 'presentation/controller.dart';
import 'presentation/home.dart';
import 'presentation/theme.dart';

class StudyMateApp extends StatelessWidget {
  const StudyMateApp({super.key, required this.repository, this.clock});
  final StudyRepository repository;
  final DateTime Function()? clock;
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => StudyController(repository, clock: clock)..load(),
    child: MaterialApp(
      title: 'StudyMate',
      debugShowCheckedModeBanner: false,
      theme: studyTheme(),
      home: const HomeShell(),
    ),
  );
}
