import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/router.dart';
import 'app/theme.dart';
import 'core/providers.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: JonaaApp()));
}

class JonaaApp extends ConsumerStatefulWidget {
  const JonaaApp({super.key});

  @override
  ConsumerState<JonaaApp> createState() => _JonaaAppState();
}

class _JonaaAppState extends ConsumerState<JonaaApp> {
  @override
  void initState() {
    super.initState();
    // Start saving drinks from the bottle, then try the last bottle
    // (iOS/Android only; the web needs a tap on "Pair bottle").
    ref.read(drinkSyncProvider);
    ref.read(deviceServiceProvider).reconnectLast();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'JONAA',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        routerConfig: appRouter,
      );
}
