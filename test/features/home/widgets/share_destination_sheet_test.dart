import '../../../support/business_test_harness.dart';
import 'package:provider/provider.dart';
import 'package:solab/core/providers/settings_provider.dart';
import 'package:solab/core/models/conversation.dart';
import 'package:solab/features/home/widgets/share_destination_sheet.dart';
import 'package:solab/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/services/secrets/provider_secrets_store.dart';

void main() {
  testWidgets('search targets an existing conversation and returns its id', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => SettingsProvider(createBusinessTestPreferences(), secretsStore: ProviderSecretsStore(backend: InMemorySecretsBackend())),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selected = await showShareDestinationSheet(
                    context,
                    conversations: [
                      Conversation(id: 'research', title: 'Research'),
                      Conversation(id: 'code', title: 'Code review'),
                    ],
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'code');
    await tester.pump();
    expect(find.text('Research'), findsNothing);
    await tester.tap(find.text('Code review'));
    await tester.pumpAndSettle();
    expect(selected, 'code');
    expect(tester.takeException(), isNull);
  });
}
