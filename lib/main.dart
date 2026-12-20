import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  runApp(const Atelier04App());
}

class Atelier04App extends StatelessWidget {
  const Atelier04App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Atelier 04 - Sécurité',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F111A),
        colorScheme: const ColorScheme.dark(primary: Color(0xFF00E676)),
      ),
      home: const SecurityAuditPage(),
    );
  }
}

/// 1. Secrets hors code (--dart-define)
class AppConfig {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.example.local',
  );
}

/// 2. Stockage sécurisé (jamais de token en clair dans l'UI)
class SecureTokenStorage {
  SecureTokenStorage(this._storage);
  final FlutterSecureStorage _storage;

  static const _accessKey = 'access_token';
  static const _refreshKey = 'refresh_token';

  Future<void> saveTokens(String access, String refresh) async {
    await _storage.write(key: _accessKey, value: access);
    await _storage.write(key: _refreshKey, value: refresh);
  }

  Future<String?> readAccess() => _storage.read(key: _accessKey);
  Future<String?> readRefresh() => _storage.read(key: _refreshKey);

  Future<void> clearAll() async {
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
  }
}

/// 3. Logs sûrs (masquage des secrets)
String redactSecrets(String input) {
  return input.replaceAll(
    RegExp(
      r'(bearer\s+[a-z0-9\-_\.]+|password|pin|refresh_?token|authorization)',
      caseSensitive: false,
    ),
    '[REDACTED]',
  );
}

/// 4. Client HTTP avec refresh single-flight + anti-rejeu (max 1 retry)
class AuthHttpClient {
  AuthHttpClient({
    required SecureTokenStorage storage,
    required void Function(String) onLog,
  }) : _storage = storage,
       _onLog = onLog {
    dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _storage.readAccess();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final req = error.requestOptions;
          final isAuthRoute =
              req.path.contains('/login') ||
              req.path.contains('/2fa') ||
              req.path.contains('/refresh');
          final alreadyRetried = req.extra['retried'] == true;

          if (error.response?.statusCode == 401 &&
              !isAuthRoute &&
              !alreadyRetried) {
            final ok = await _refreshOnce();
            if (ok) {
              req.extra['retried'] = true;
              final newToken = await _storage.readAccess();
              if (newToken != null) {
                req.headers['Authorization'] = 'Bearer $newToken';
              }
              _onLog('401 -> refresh unique -> retry 1x');
              final res = await dio.fetch(req);
              return handler.resolve(res);
            }
            await _storage.clearAll();
            _onLog('Refresh échoué -> stockage purgé');
          }
          handler.next(error);
        },
      ),
    );
  }

  final SecureTokenStorage _storage;
  final void Function(String) _onLog;
  late final Dio dio;
  Completer<bool>? _refreshLock;

  Future<bool> _refreshOnce() async {
    if (_refreshLock != null) return _refreshLock!.future;
    final lock = Completer<bool>();
    _refreshLock = lock;
    try {
      final rt = await _storage.readRefresh();
      if (rt == null || rt.isEmpty) {
        lock.complete(false);
        return false;
      }
      await _storage.saveTokens('renewed_jwt', rt);
      lock.complete(true);
      return true;
    } catch (_) {
      lock.complete(false);
      return false;
    } finally {
      _refreshLock = null;
    }
  }
}

class SecurityAuditPage extends StatefulWidget {
  const SecurityAuditPage({super.key});

  @override
  State<SecurityAuditPage> createState() => _SecurityAuditPageState();
}

class _SecurityAuditPageState extends State<SecurityAuditPage> {
  final _storage = SecureTokenStorage(const FlutterSecureStorage());
  late final AuthHttpClient _client;

  String _tokenState = 'Aucun token';
  final List<String> _logs = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _client = AuthHttpClient(storage: _storage, onLog: _addLog);
    _refreshState();
  }

  void _addLog(String msg) {
    setState(() => _logs.add(redactSecrets(msg)));
  }

  Future<void> _refreshState() async {
    final t = await _storage.readAccess();
    setState(() {
      _tokenState = (t == null || t.isEmpty)
          ? 'Aucun token'
          : 'Présent (masqué)';
    });
  }

  Future<void> _simulateLogin() async {
    setState(() => _loading = true);
    await _storage.saveTokens('expired_jwt', 'rt_v1');
    await _refreshState();
    _addLog('Login simulé : JWT expiré sauvegardé.');
    setState(() => _loading = false);
  }

  Future<void> _callProtectedApi() async {
    setState(() => _loading = true);
    final t = await _storage.readAccess();
    if (t == null || t.isEmpty) {
      _addLog('Accès refusé : aucun token.');
    } else if (t == 'expired_jwt') {
      final ok = await _client._refreshOnce();
      await _refreshState();
      _addLog(
        ok ? '401 -> refresh unique -> 200 OK (retry max 1).' : 'Refresh KO.',
      );
    } else {
      _addLog('API protégée -> 200 OK.');
    }
    setState(() => _loading = false);
  }

  Future<void> _purge() async {
    await _storage.clearAll();
    await _refreshState();
    setState(_logs.clear);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Atelier 04 · Sécurité & JWT')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF181B26),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'FlutterSecureStorage (État actuel)',
                    style: TextStyle(
                      color: Color(0xFF00E676),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Access Token : $_tokenState'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton.icon(
                  onPressed: _loading ? null : _simulateLogin,
                  icon: const Icon(Icons.vpn_key),
                  label: const Text('1. Simuler Login (JWT expiré)'),
                ),
                FilledButton.icon(
                  onPressed: _loading ? null : _callProtectedApi,
                  icon: const Icon(Icons.shield),
                  label: const Text('2. Appeler API protégée'),
                ),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _purge,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Purger'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text("Journal d'audit (sans fuite de secrets) :"),
            const SizedBox(height: 8),
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF151822),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white12),
                ),
                child: ListView.builder(
                  itemCount: _logs.length,
                  itemBuilder: (_, i) => Text(_logs[i]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
