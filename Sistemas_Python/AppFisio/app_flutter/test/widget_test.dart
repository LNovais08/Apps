// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';

import 'package:app_flutter/main.dart';
import 'package:app_flutter/utils/validators.dart';

void main() {
  testWidgets('Login screen loads correctly', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const FisioVidaApp());

    // Verify that our app shows the login screen.
    expect(find.text('FisioVida'), findsOneWidget);
    expect(find.text('Acesse sua conta para continuar'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);
  });

  testWidgets('Login screen fits narrow browser widths', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(290, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const FisioVidaApp());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('Google sign-in clearly reports missing OAuth configuration', (
    tester,
  ) async {
    await tester.pumpWidget(const FisioVidaApp());

    final googleButton = find.text('Continuar com Google');
    await tester.ensureVisible(googleButton);
    await tester.pumpAndSettle();
    await tester.tap(googleButton);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Configure GOOGLE_WEB_CLIENT_ID para habilitar o login Google.',
      ),
      findsOneWidget,
    );
  });

  test(
    'Email validator accepts valid addresses and rejects invalid addresses',
    () {
      expect(isValidEmail('fisioterapeuta@example.com'), isTrue);
      expect(isValidEmail('contato@clinica.com.br'), isTrue);
      expect(isValidEmail('email-invalido'), isFalse);
      expect(isValidEmail('nome@dominio'), isFalse);
    },
  );
}
