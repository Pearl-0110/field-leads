import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Temporary problem (no network, timeout, 5xx). Safe to try again.
class RetryLater implements Exception {}

class SessionExpired implements Exception {}

class Api {
  Api(this._storage);
  final FlutterSecureStorage _storage;

  // 10.0.2.2 = your computer, seen from the Android emulator.
  static const _base = String.fromEnvironment('API_URL', defaultValue: 'http://127.0.0.1:3000');

  Future<void>? _refreshing;

  Future<(int, Map<String, dynamic>)> _send(String method, String path,
      {Object? body, String? token}) async {
    try {
      final request = http.Request(method, Uri.parse('$_base$path'))
        ..headers['content-type'] = 'application/json';
      if (token != null) request.headers['authorization'] = 'Bearer $token';
      if (body != null) request.body = jsonEncode(body);
      final response = await request
          .send()
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode >= 500) throw RetryLater();
      return (response.statusCode, jsonDecode(response.body) as Map<String, dynamic>);
    } on RetryLater {
      rethrow;
    } catch (_) {
      throw RetryLater();
    }
  }

  /// The server fails ~20% of requests on purpose, so retry a few times.
  Future<T> retry<T>(Future<T> Function() action, [int attempts = 5]) async {
    for (var i = 1;; i++) {
      try {
        return await action();
      } on RetryLater {
        if (i >= attempts) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 500 * i));
      }
    }
  }

  Future<bool> hasSession() async => await _storage.read(key: 'refresh') != null;

  Future<String?> owner() => _storage.read(key: 'owner');

  /// Returns false for a wrong email or password.
  Future<bool> login(String email, String password) async {
    final (status, body) = await retry(() =>
        _send('POST', '/auth/login', body: {'email': email, 'password': password}));
    if (status != 200) return false;
    await _save(body);
    await _storage.write(key: 'owner', value: email);
    return true;
  }

  Future<void> _save(Map<String, dynamic> tokens) async {
    await _storage.write(key: 'access', value: tokens['accessToken'] as String);
    await _storage.write(key: 'refresh', value: tokens['refreshToken'] as String);
  }

  Future<void> _refresh() async {
    final refresh = await _storage.read(key: 'refresh');
    final (status, body) =
        await retry(() => _send('POST', '/auth/refresh', body: {'refreshToken': refresh}));
    if (status != 200) throw SessionExpired();
    await _save(body);
  }

  /// Authorised request. On 401 it refreshes the token once and repeats.
  Future<(int, Map<String, dynamic>)> call(String method, String path, {Object? body}) async {
    Future<(int, Map<String, dynamic>)> attempt() async =>
        _send(method, path, body: body, token: await _storage.read(key: 'access'));

    var result = await attempt();
    if (result.$1 == 401) {
      // Refresh tokens are single use, so only one refresh may run at a time.
      await (_refreshing ??= _refresh().whenComplete(() => _refreshing = null));
      result = await attempt();
      if (result.$1 == 401) throw SessionExpired();
    }
    return result;
  }

  Future<void> logout() async {
    final refresh = await _storage.read(key: 'refresh');
    for (final key in ['access', 'refresh', 'owner']) {
      await _storage.delete(key: key);
    }
    try {
      await _send('POST', '/auth/logout', body: {'refreshToken': refresh});
    } on RetryLater {
      // Offline logout still clears this phone.
    }
  }
}
