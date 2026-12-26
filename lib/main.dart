import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'api.dart';
import 'auth_bloc.dart';
import 'db.dart';
import 'leads_bloc.dart';
import 'home_shell.dart';
import 'login_screen.dart';
import 'sync_service.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const storage = FlutterSecureStorage();
  final db = LeadsDb();
  final api = Api(storage);
  final sync = SyncService(db, api);

  runApp(MultiBlocProvider(
    providers: [
      BlocProvider(create: (_) => ThemeCubit(storage)),
      BlocProvider(create: (_) => AuthBloc(api, db, sync)..add(AuthStarted())),
    ],
    child: MyApp(db: db, sync: sync),
  ));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.db, required this.sync});
  final LeadsDb db;
  final SyncService sync;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Field Leads',
      debugShowCheckedModeBanner: false,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      themeMode: context.watch<ThemeCubit>().state,
      home: BlocBuilder<AuthBloc, AuthState>(
        buildWhen: (a, b) => a.status != b.status,
        builder: (context, auth) => switch (auth.status) {
          AuthStatus.checking => const Scaffold(body: Center(child: CircularProgressIndicator())),
          AuthStatus.loggedOut => const LoginScreen(),
          AuthStatus.loggedIn => BlocProvider(
              create: (_) => LeadsBloc(db, sync)..add(LeadsStarted()),
              child: const HomeShell(),
            ),
        },
      ),
    );
  }
}
