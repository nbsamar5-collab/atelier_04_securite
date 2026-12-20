import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'secure_token_storage.dart';

class SecurityAuthInterceptor extends Interceptor {
  final Dio dio;
  final SecureTokenStorage tokenStorage;
  final void Function(String log) onAuditLog;

  SecurityAuthInterceptor({
    required this.dio,
    required this.tokenStorage,
    required this.onAuditLog,
  });

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await tokenStorage.getAccessToken();
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }

    // SÉCURITÉ : Aucun mot de passe ni token en clair dans les logs
    final msg =
        '[REQUEST] ${options.method} ${options.path} | Auth: ${token != null ? "Bearer ***" : "Aucune"}';
    debugPrint(msg);
    onAuditLog(msg);

    return handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    // Détection d'un JWT expiré (401) et renouvellement contrôlé (1 seule tentative)
    if (err.response?.statusCode == 401 &&
        err.requestOptions.extra['retried'] != true) {
      onAuditLog('[401] JWT expiré détecté -> Renouvellement en cours...');

      final refreshToken = await tokenStorage.getRefreshToken();
      if (refreshToken != null) {
        // Simulation d'un appel de rafraîchissement vers /auth/refresh
        await Future.delayed(const Duration(milliseconds: 500));
        final newAccessToken =
            'jwt_valide_${DateTime.now().millisecondsSinceEpoch}';
        await tokenStorage.saveTokens(
          accessToken: newAccessToken,
          refreshToken: refreshToken,
        );

        onAuditLog(
          '[REFRESH] Nouveau JWT enregistré dans FlutterSecureStorage.',
        );

        // Rejouer la requête initiale avec le nouveau token
        final retryOptions = err.requestOptions;
        retryOptions.extra['retried'] = true;
        retryOptions.headers['Authorization'] = 'Bearer $newAccessToken';

        onAuditLog(
          '[RETRY] Rejeu contrôlé de ${retryOptions.method} ${retryOptions.path}',
        );
        final response = await dio.fetch(retryOptions);
        return handler.resolve(response);
      }
    }

    onAuditLog('[ERROR] ${err.message}');
    return handler.next(err);
  }
}
