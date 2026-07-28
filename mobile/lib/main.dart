import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'models/app_state.dart';
import 'screens/connect_screen.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const OmniHostApp());
}

class OmniHostApp extends StatelessWidget {
  const OmniHostApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppState(),
      child: MaterialApp(
        title: 'OmniHost',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark,
        home: const ConnectScreen(),
      ),
    );
  }
}
