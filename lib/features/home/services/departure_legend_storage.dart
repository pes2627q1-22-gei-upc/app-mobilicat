import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Recorda si l'usuari ja ha vist la llegenda de temps real i horari previst
/// de la fitxa de parada, perquè només surti la primera vegada.
class DepartureLegendStorage {
  DepartureLegendStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _key = 'departures_legend_dismissed';

  Future<bool> isDismissed() async {
    try {
      return await _storage.read(key: _key) == 'true';
    } on Exception {
      // Si no es pot llegir, millor no tornar a mostrar-la cada cop.
      return true;
    }
  }

  Future<void> dismiss() async {
    try {
      await _storage.write(key: _key, value: 'true');
    } on Exception {
      // Sense emmagatzematge, la llegenda es tanca igualment ara.
    }
  }
}
