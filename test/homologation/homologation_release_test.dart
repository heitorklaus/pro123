import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavis/app/layout/app_sidebar.dart';
import 'package:mavis/auth/domain/models/user_model.dart';
import 'package:mavis/homologation/data/homologation_release.dart';
import 'package:mavis/homologation/presentation/homologation_view.dart';

UserModel _user(String role) => UserModel(
      uid: 'u1',
      name: 'Teste',
      email: 'teste@example.com',
      role: role,
      companyId: 'c1',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    GoogleFonts.config.allowRuntimeFetching = false;
  });
  tearDown(() => HomologationRelease.released.value = null);

  test('superAdmin sempre acessa; os outros só com o módulo liberado', () {
    for (final r in [null, false, true]) {
      expect(HomologationRelease.canAccess(_user('superAdmin'), released: r), isTrue);
      for (final role in ['admin', 'manager', 'user', 'solicitante']) {
        expect(HomologationRelease.canAccess(_user(role), released: r), r == true, reason: '$role/$r');
      }
      expect(HomologationRelease.canAccess(null, released: r), isFalse);
    }
  });

  Future<void> pumpSidebar(WidgetTester tester, String role) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AppSidebar(
          currentUser: _user(role),
          activeItem: AppSidebarItem.dashboard,
          onItemSelected: (_) {},
          isCollapsed: true,
          onToggleCollapse: () {},
        ),
      ),
    ));
    await tester.pump();
  }

  testWidgets('menu do admin acompanha o switch na hora', (tester) async {
    HomologationRelease.released.value = false;
    await pumpSidebar(tester, 'admin');
    expect(find.byIcon(Icons.verified_rounded), findsNothing);
    HomologationRelease.released.value = true;
    await tester.pump();
    expect(find.byIcon(Icons.verified_rounded), findsOneWidget);
  });

  testWidgets('menu do superAdmin mostra o módulo com o switch desligado', (tester) async {
    HomologationRelease.released.value = false;
    await pumpSidebar(tester, 'superAdmin');
    expect(find.byIcon(Icons.verified_rounded), findsOneWidget);
  });

  testWidgets('tela bloqueia admin e solicitante com o switch desligado', (tester) async {
    HomologationRelease.released.value = false;
    for (final role in ['admin', 'solicitante']) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: HomologationView(currentUser: _user(role)))));
      expect(find.text('Homologação indisponível'), findsOneWidget);
    }
  });
}
