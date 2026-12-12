import 'package:flutter/material.dart';
import 'data/local_store.dart';
import 'data/repository.dart';
import 'app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(StudyMateApp(repository: StudyRepository(LocalStore())));
}
