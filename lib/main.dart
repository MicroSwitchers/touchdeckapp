import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/splash_screen.dart';
import 'services/app_state.dart';
import 'theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(TapDeckApp(prefs: prefs));
}

class TapDeckApp extends StatefulWidget {
  const TapDeckApp({super.key, required this.prefs});
  final SharedPreferences prefs;

  @override
  State<TapDeckApp> createState() => _TapDeckAppState();
}

class _TapDeckAppState extends State<TapDeckApp> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late final AppState _state = AppState(widget.prefs);
  late final StreamSubscription<String> _notices;

  @override
  void initState() {
    super.initState();
    _notices = _state.notices.listen((text) {
      _messenger.currentState
        ?..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(text)));
    });
    _state.init();
  }

  @override
  void dispose() {
    _notices.cancel();
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _state,
      child: MaterialApp(
        title: 'TapDeck',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: _messenger,
        theme: buildTheme(),
        // Respect the user's text size, up to where the layouts still hold.
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.6,
          child: child!,
        ),
        home: const SplashScreen(),
      ),
    );
  }
}
