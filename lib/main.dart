import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/chart_repository.dart';
import 'data/chart_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // If the device will not give the app its own storage, the chart still opens
  // and still works for this session — it just cannot be kept, and every
  // screen says so. A doctor mid-consultation cannot act on a crash.
  ChartRepository repository;
  try {
    repository = ChartRepository(await SharedPreferences.getInstance());
  } on Exception {
    repository = ChartRepository.unavailable();
  }

  runApp(ClinicBookApp(store: ChartStore(repository)));
}

class ClinicBookApp extends StatefulWidget {
  const ClinicBookApp({required this.store, super.key});

  final ChartStore store;

  @override
  State<ClinicBookApp> createState() => _ClinicBookAppState();
}

class _ClinicBookAppState extends State<ClinicBookApp> {
  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChartScope(
      notifier: widget.store,
      child: MaterialApp(
        title: 'ClinicBook',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const HomeScreen(),
      ),
    );
  }
}
