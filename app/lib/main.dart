import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import 'config/app_config.dart';
import 'data/app_store.dart';
import 'data/local_repository.dart';
import 'data/repository.dart';
import 'data/supabase_repository.dart';
import 'screens/auth/splash_screen.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final RvpaRepository repo;
  if (AppConfig.useSupabase) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
    );
    repo = SupabaseRepository(Supabase.instance.client);
    debugPrint('[RVPA] Mode Supabase: ${AppConfig.supabaseUrl}');
  } else if (AppConfig.demoMode) {
    // Hanya jika dijalankan dengan --dart-define=RVPA_DEMO=true.
    repo = LocalRepository();
    debugPrint('[RVPA] Mode data contoh (RVPA_DEMO=true)');
  } else {
    // Kunci Supabase tidak terbaca: tampilkan cara memperbaikinya,
    // jangan diam-diam memakai data contoh.
    runApp(const _ConfigMissingApp());
    return;
  }

  // ChangeNotifierProvider menyediakan AppStore (state aplikasi) ke semua
  // halaman di bawahnya. Halaman membacanya lewat Consumer<AppStore> atau
  // context.read<AppStore>().
  runApp(
    ChangeNotifierProvider<AppStore>(
      create: (_) => AppStore(repo),
      child: const RvpaApp(),
    ),
  );
}

class RvpaApp extends StatelessWidget {
  const RvpaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RVPA',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const SplashScreen(),
    );
  }
}

/// Ditampilkan jika aplikasi dijalankan tanpa --dart-define-from-file=env.json.
class _ConfigMissingApp extends StatelessWidget {
  const _ConfigMissingApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RVPA',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_off_rounded, size: 40, color: AppColors.pink),
                SizedBox(height: 16),
                Text('Supabase belum terhubung', style: AppText.section),
                SizedBox(height: 8),
                Text(
                  'SUPABASE_URL dan SUPABASE_ANON_KEY tidak terbaca.\n'
                  'Jalankan dari folder app dengan:\n\n'
                  'flutter run -d edge --dart-define-from-file=env.json',
                  textAlign: TextAlign.center,
                  style: AppText.caption,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
