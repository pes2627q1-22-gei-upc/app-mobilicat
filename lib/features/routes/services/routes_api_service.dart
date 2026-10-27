
import 'package:app_mobilicat/features/routes/model/route_shape.dart';

class RoutesApiService {
  Future<List<RouteShape>> fetchRouteShapes() async {
    // La consulta de geometries encara no està implementada.
    // Retornem una llista buida sense consultar el backend.
    return <RouteShape>[];
  }
}
