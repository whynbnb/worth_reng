import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/database.dart';
import 'data/item_repository.dart';
import 'pages/home_page.dart';
import 'state/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDatabase();
  runApp(WorthRengApp(repository: ItemRepository(db)));
}

class WorthRengApp extends StatefulWidget {
  final ItemRepository repository;

  const WorthRengApp({super.key, required this.repository});

  @override
  State<WorthRengApp> createState() => _WorthRengAppState();
}

class _WorthRengAppState extends State<WorthRengApp> {
  late final AppState _appState;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _appState = AppState(widget.repository);
    _appState.init().whenComplete(() {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF00897B);
    return MaterialApp(
      title: 'Worth Reng · 什么值得扔',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: seed)),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('zh'), Locale('en')],
      home: _ready
          ? HomePage(repository: widget.repository, appState: _appState)
          : const _Splash(),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.delete_sweep_outlined, size: 56),
            SizedBox(height: 16),
            Text('什么值得扔', style: TextStyle(fontSize: 20)),
            SizedBox(height: 24),
            CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
