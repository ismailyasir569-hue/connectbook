// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:network_image_mock/network_image_mock.dart';

import 'package:connectbook/main.dart';
import 'package:connectbook/data_pages.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();

  testWidgets('ConnectBook app builds', (WidgetTester tester) async {
    await Firebase.initializeApp();
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await mockNetworkImagesFor(() async {
      await tester.pumpWidget(const ConnectBookApp());

      expect(find.byType(ConnectBookApp), findsOneWidget);
      expect(find.byType(ConnectBookLogo), findsOneWidget);
    });
  });

  testWidgets('Firebase signup requires Community Rules acceptance',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    await tester.pumpWidget(
      const MaterialApp(home: AuthPage()),
    );

    await tester.tap(find.text('Create account'));
    await tester.pump();

    expect(find.byType(CheckboxListTile), findsNWidgets(2));
    expect(
      find.text('Accept the Community Rules and Terms of Use to sign up.'),
      findsOneWidget,
    );
  });

  testWidgets('Terms and privacy page builds', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: TermsAndPrivacyPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Terms of Use'), findsOneWidget);
    expect(find.text('Privacy Notice'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Full privacy policy'),
      200,
    );
    await tester.pumpAndSettle();
    expect(find.text('Full privacy policy'), findsOneWidget);
    expect(find.text('Full terms of use'), findsOneWidget);
    expect(find.text('Account deletion request'), findsOneWidget);
  });

  test('owner dashboard access requires the trusted admin claim', () {
    expect(hasConnectBookOwnerAccess({'admin': true}), isTrue);
    expect(hasConnectBookOwnerAccess({'moderator': true}), isFalse);
    expect(hasConnectBookOwnerAccess({'admin': false}), isFalse);
    expect(hasConnectBookOwnerAccess(null), isFalse);
  });
}
