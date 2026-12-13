import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_jukebox/screens/home_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:qr_jukebox/app/qr_jukebox_app.dart';

import '../fakes/fake_pack_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late FakePackStorage packStorage;

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();

    packStorage = FakePackStorage();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      pathProviderChannel,
      (methodCall) async {
        if (methodCall.method == 'getTemporaryDirectory') {
          return '/tmp';
        }
        return null;
      },
    );
  });

  testWidgets('shows loading indicator while dependencies are initialized',
      (tester) async {
    await tester.pumpWidget(
      QRJukeboxApp(
        prefs: prefs,
        packStorage: packStorage,
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('QR Jukebox'), findsNothing);
  });

  testWidgets('shows HomePage after dependencies are initialized',
      (tester) async {
    await tester.pumpWidget(
      QRJukeboxApp(
        prefs: prefs,
        packStorage: packStorage,
      ),
    );

    packStorage.completer.complete(Directory('/fake/packs'));

    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });

    await tester.pump();

    expect(find.byType(HomePage), findsOneWidget);
  });

}
