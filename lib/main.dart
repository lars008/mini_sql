import 'package:flutter/material.dart';
import 'ui/cb_main_ui.dart';
import 'package:cbl_flutter/cbl_flutter.dart';
import 'package:window_manager/window_manager.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  //await windowManager.ensureInitialized();

  // WindowOptions windowOptions = const WindowOptions(
  //   center: true,
  // );

  // windowManager.waitUntilReadyToShow(windowOptions, () async {
  //   await windowManager.maximize(); // 👈 this is the correct way
  //   //await windowManager.show();
  //   await windowManager.focus();
  // });

  await CouchbaseLiteFlutter.init(); // initialize cbl

  runApp(const MyApp());

}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CBLite Explorer',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const MainScreen(),
    );
  }
}
