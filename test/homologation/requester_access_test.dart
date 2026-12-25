import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavis/auth/domain/models/user_model.dart';
import 'package:mavis/homologation/data/homologation_repository.dart';
import 'package:mavis/homologation/presentation/widgets/requester_card.dart';
import 'package:mavis/settings/data/services/system_settings_service.dart';

UserModel _user(String role, {String tier = 'premium'}) => UserModel(
      uid: 'u1',
      name: 'João',
      email: 'joao@example.com',
      role: role,
      companyId: 'c1',
      aiPlanTier: tier,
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

  test('admin e solicitante não ocupam vaga de vendedor', () {
    expect(
      SystemSettingsService.countSellers(
          [for (final r in ['admin', 'superAdmin', 'solicitante', 'user', 'manager']) _user(r)]),
      2,
    );
  });

  test('lista mantém quem teve o CRM liberado, menos quem virou admin', () {
    bool listed(String role, {bool? flag}) =>
        HomologationRepository.isRequester({'role': role, if (flag != null) 'homologationRequester': flag});
    expect(listed('solicitante'), isTrue);
    expect(listed('user', flag: true), isTrue);
    expect(listed('user'), isFalse);
    expect(listed('admin', flag: true), isFalse);
  });

  // Sem Firestore no teste, o limite cai no padrão de 5 vendedores.
  Future<bool?> slot(WidgetTester tester, UserModel admin, List<UserModel> users) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }))));
    final result = await tester.runAsync(() => SystemSettingsService.ensureSellerSlot(context,
        admin: admin, companyUsers: users).timeout(const Duration(seconds: 5)));
    await tester.pump();
    return result;
  }

  testWidgets('limite do plano: bloqueia com aviso só quando as vagas acabam', (tester) async {
    final four = List.generate(4, (_) => _user('user'));
    expect(await slot(tester, _user('admin'), [...four, _user('solicitante'), _user('admin')]), isTrue);
    expect(find.byType(Dialog), findsNothing);
    expect(await slot(tester, _user('admin', tier: 'unlimited'), [...four, ...four]), isTrue);
    expect(await slot(tester, _user('superAdmin'), [...four, ...four]), isTrue);
    expect(await slot(tester, _user('admin'), [...four, _user('user')]), isFalse);
    expect(find.byType(Dialog), findsOneWidget);
  });

  Future<List<bool>> pumpCard(WidgetTester tester, String role) async {
    final calls = <bool>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RequesterCard(
          requester: _user(role),
          onSetCrmAccess: (crm) async => calls.add(crm),
          onToggleBlocked: () async {},
        ),
      ),
    ));
    return calls;
  }

  Future<void> choose(WidgetTester tester, String item, String button) async {
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(item));
    await tester.pumpAndSettle();
    await tester.tap(find.text(button));
    await tester.pumpAndSettle();
  }

  testWidgets('liberar o CRM só acontece depois de confirmar', (tester) async {
    final calls = await pumpCard(tester, 'solicitante');
    expect(find.text('CRM liberado'), findsNothing);
    await choose(tester, 'Liberar o CRM completo', 'Cancelar');
    expect(calls, isEmpty);
    await choose(tester, 'Liberar o CRM completo', 'Liberar');
    expect(calls, [true]);
  });

  testWidgets('quem tem o CRM aparece marcado e pode voltar a solicitante', (tester) async {
    final calls = await pumpCard(tester, 'user');
    expect(find.text('CRM liberado'), findsOneWidget);
    await choose(tester, 'Voltar a ser só solicitante', 'Voltar a solicitante');
    expect(calls, [false]);
  });
}
