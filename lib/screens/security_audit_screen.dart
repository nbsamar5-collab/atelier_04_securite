import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../services/auth_interceptor.dart';
import '../services/secure_token_storage.dart';

class SecurityAuditScreen extends StatefulWidget {
  const SecurityAuditScreen({super.key});

  @override
  State<SecurityAuditScreen> createState() => _SecurityAuditScreenState();
}

class _SecurityAuditScreenState extends State<SecurityAuditScreen> {
  final SecureTokenStorage _storage = SecureTokenStorage();
  late final Dio _dio;
  final List<String> _logs = [];
  String _storedTokenPreview = 'Aucun token';

  @override
  void initState() {
    super.initState();
    _dio = Dio(BaseOptions(baseUrl: 'https://jsonplaceholder.typicode.com'));

    // Ajout de l'intercepteur de sécurité
    _dio.interceptors.add(
      SecurityAuthInterceptor(
        dio: _dio,
        tokenStorage: _storage,
        onAuditLog: (entry) {
          if (mounted) {
            setState(() => _logs.insert(0, entry));
          }
        },
      ),
    );

    // Simulateur serveur : renvoie 401 si le token contient "EXPIRE"
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final auth = options.headers['Authorization']?.toString() ?? '';
          if (auth.contains('EXPIRE')) {
            return handler.reject(
              DioException(
                requestOptions: options,
                response: Response(requestOptions: options, statusCode: 401),
                type: DioExceptionType.badResponse,
              ),
              true, // Passe par onError des intercepteurs précédents
            );
          }
          return handler.next(options);
        },
      ),
    );

    _refreshTokenDisplay();
  }

  Future<void> _refreshTokenDisplay() async {
    final token = await _storage.getAccessToken();
    setState(() {
      _storedTokenPreview = token ?? 'Aucun token';
    });
  }

  Future<void> _simulateLoginWithExpiredToken() async {
    // On logge l'action SANS jamais afficher le mot de passe
    setState(() {
      _logs.insert(
        0,
        '[LOGIN] Authentification admin@atelier.dev (mot de passe masqué)',
      );
    });

    await _storage.saveTokens(
      accessToken: 'jwt_EXPIRE_initial',
      refreshToken: 'refresh_token_secret_999',
    );
    await _refreshTokenDisplay();
  }

  Future<void> _callProtectedEndpoint() async {
    try {
      final response = await _dio.get('/users/1');
      await _refreshTokenDisplay();
      setState(() {
        _logs.insert(
          0,
          '[SUCCESS] HTTP ${response.statusCode} -> Serveur chargé : ${response.data['username']}',
        );
      });
    } catch (e) {
      setState(() {
        _logs.insert(0, '[FAILED] Échec de la requête protégée');
      });
    }
  }

  Future<void> _logout() async {
    await _storage.clearTokens();
    await _refreshTokenDisplay();
    setState(() {
      _logs.insert(0, '[LOGOUT] Tokens supprimés du stockage sécurisé.');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F1115),
      appBar: AppBar(
        backgroundColor: const Color(0xFF161920),
        title: const Text('Atelier 04 · Sécurité & JWT'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: const Color(0xFF1A1E26),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'FlutterSecureStorage (État actuel)',
                      style: TextStyle(
                        color: Colors.greenAccent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Access Token : $_storedTokenPreview',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ElevatedButton.icon(
                  onPressed: _simulateLoginWithExpiredToken,
                  icon: const Icon(Icons.vpn_key),
                  label: const Text('1. Simuler Login (JWT expiré)'),
                ),
                ElevatedButton.icon(
                  onPressed: _callProtectedEndpoint,
                  icon: const Icon(Icons.security),
                  label: const Text('2. Appeler API protégée'),
                ),
                OutlinedButton.icon(
                  onPressed: _logout,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Purger'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Journal d\'audit (sans fuite de secrets) :',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF14171D),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white12),
                ),
                child: ListView.builder(
                  itemCount: _logs.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      _logs[index],
                      style: const TextStyle(
                        color: Colors.lightGreenAccent,
                        fontFamily: 'monospace',
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
