import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'models/invoice_models.dart';
import 'screens/eway_home_screen.dart';

Future<void> launchApp({required BillType billType}) async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  runApp(SmcEwayApp(billType: billType));
}

Future<void> main() => launchApp(billType: BillType.eway);

class SmcEwayApp extends StatelessWidget {
  final BillType billType;

  const SmcEwayApp({super.key, this.billType = BillType.eway});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: billType == BillType.eway ? 'SMC E-Way Bill' : 'SMC Billing',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: billType == BillType.eway
              ? const Color(0xFF4F46E5)
              : const Color(0xFF0F766E),
          brightness: Brightness.light,
        ),
      ),
      home: EwayHomeScreen(appBillType: billType),
    );
  }
}
