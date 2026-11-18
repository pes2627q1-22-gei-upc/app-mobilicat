import 'package:app_mobilicat/features/routes/model/route_shape.dart';
import 'package:app_mobilicat/features/routes/services/routes_api_service.dart';
import 'package:flutter/foundation.dart';

class RoutesViewModel extends ChangeNotifier {
  RoutesViewModel({RoutesApiService? apiService})
    : _apiService = apiService ?? RoutesApiService();

  final RoutesApiService _apiService;

  List<RouteShape> _routeShapes = [];
  bool _isLoading = false;
  String? _error;

  List<RouteShape> get routeShapes => _routeShapes;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> loadRouteShapes() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      // De moment el servei retorna una llista buida (encara sense backend).
      _routeShapes = await _apiService.fetchRouteShapes();
    } on Object catch (error) {
      _error = error.toString();
      _routeShapes = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
