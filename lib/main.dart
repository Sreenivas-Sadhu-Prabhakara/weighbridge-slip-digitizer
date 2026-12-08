import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'data/book_repository.dart';
import 'data/book_store.dart';
import 'data/device.dart';
import 'domain/book.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // If the phone will not give the app a folder, the gate still runs and the
  // home screen says nothing is being kept, rather than refusing to start.
  BookRepository repository;
  try {
    final docs = await getApplicationDocumentsDirectory();
    repository = FileBookRepository(Directory('${docs.path}/weighslip'));
  } on Exception {
    repository = MemoryBookRepository();
  }
  Book initial;
  try {
    initial = await repository.load();
  } on Exception {
    initial = Book.empty;
  }

  runApp(
    WeighSlipApp(
      store: BookStore(repository, initial),
      device: PlatformDevice(),
    ),
  );
}

class WeighSlipApp extends StatefulWidget {
  const WeighSlipApp({required this.store, required this.device, super.key});

  final BookStore store;
  final DeviceCapture device;

  @override
  State<WeighSlipApp> createState() => _WeighSlipAppState();
}

class _WeighSlipAppState extends State<WeighSlipApp> {
  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      notifier: widget.store,
      device: widget.device,
      child: MaterialApp(
        title: 'Weighbridge Slip',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const HomeScreen(),
      ),
    );
  }
}
