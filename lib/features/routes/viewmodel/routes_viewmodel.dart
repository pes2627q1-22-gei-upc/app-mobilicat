
import 'package:flutter/foundation.dart';
import 'package:app_mobilicat/features/routes/model/route_shape.dart';
import 'package:app_mobilicat/features/routes/services/routes_api_service.dart';

class RoutesViewModel extends ChangeNotifier {
  final RoutesApiService _apiService;

  RoutesViewModel({RoutesApiService? apiService})
      : _apiService = apiService ?? RoutesApiService();

  List<RouteShape> _routeShapes = [];
  bool _isLoading = false;
  String? _error;

  List<RouteShape> get routeShapes => _routeShapes;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> loadRouteShapes() async {
    _isLoading = false;
    _routeShapes = [];
    _error = null;
    notifyListeners();
  }
}
