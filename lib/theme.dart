import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'colors.dart';

ThemeData appTheme(Brightness brightness) {
  final c = brightness == Brightness.light ? AppColors.light : AppColors.dark;
  return ThemeData(
    brightness: brightness,
    scaffoldBackgroundColor: c.background,
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF953500), brightness: brightness)
        .copyWith(primary: c.primary, surface: c.surface, onSurface: c.text),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: c.border)),
      focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: c.primary, width: 2)),
    ),
    extensions: [c],
  );
}

/// System / light / dark, remembered across restarts.
class ThemeCubit extends Cubit<ThemeMode> {
  ThemeCubit(this._storage) : super(ThemeMode.system) {
    _load();
  }
  final FlutterSecureStorage _storage;

  Future<void> _load() async {
    final saved = await _storage.read(key: 'theme');
    if (saved != null) emit(ThemeMode.values.byName(saved));
  }

  Future<void> select(ThemeMode mode) async {
    emit(mode);
    await _storage.write(key: 'theme', value: mode.name);
  }
}
