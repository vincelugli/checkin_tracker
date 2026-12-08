import 'package:checkin_track/repositories/checkin_controller.dart';
import 'package:checkin_track/services/remote_sync_gateway.dart';
import 'package:checkin_track/services/widget_bridge.dart';
import 'package:checkin_track/ui/adaptive_shell.dart';
import 'package:cupertino_ui/cupertino_ui.dart' hide RefreshCallback;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const String _supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final preferences = await SharedPreferences.getInstance();
  RemoteSyncGateway remoteGateway = NoopRemoteSyncGateway();
  if (_supabaseUrl.isNotEmpty && _supabasePublishableKey.isNotEmpty) {
    await Supabase.initialize(
      url: _supabaseUrl,
      publishableKey: _supabasePublishableKey,
    );
    remoteGateway = SupabaseSyncGateway(Supabase.instance.client);
  }

  final controller = CheckInController(
    preferences: preferences,
    widgetBridge: HomeWidgetBridge(),
    remoteGateway: remoteGateway,
  );
  await controller.initialize();

  runApp(CheckInApp(controller: controller));
}

class CheckInApp extends StatelessWidget {
  const CheckInApp({super.key, required this.controller});

  final CheckInController controller;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF3F6E58);
    return MaterialApp(
      title: 'Weekly Check-In',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        DefaultMaterialLocalizations.delegate,
        DefaultCupertinoLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
      ),
      home: AdaptiveShell(controller: controller),
    );
  }
}
