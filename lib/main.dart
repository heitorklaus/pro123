import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';
import 'app/app_module.dart';
import 'app/app_widget.dart';
import 'app/theme/app_background.dart';
import 'app/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  // No Windows Desktop (C++ SDK), garante inicialização do Auth antes do Firestore
  // e desativa persistência local legada que pode reter sessão anônima.
  FirebaseAuth.instance;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: false,
    );
  }
  await AppTheme.initThemeMode();
  await AppBackgroundController.init();

  runApp(
    ModularApp(
      module: AppModule(),
      child: const AppWidget(),
    ),
  );
}
