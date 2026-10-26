import 'package:app_mobilicat/features/home/viewmodel/map_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MapViewModel', () {
    late MapViewModel viewModel;

    setUp(() {
      viewModel = MapViewModel();
    });

    tearDown(() {
      viewModel.dispose();
    });

    test('initializes with default Barcelona Eixample coordinates', () {
      expect(viewModel.defaultCenter.latitude, closeTo(41.3895, 0.001));
      expect(viewModel.defaultCenter.longitude, closeTo(2.1645, 0.001));
      expect(viewModel.currentZoom, 15.2);
      expect(viewModel.currentRotation, 0);
      expect(viewModel.isRotated, isFalse);
      expect(viewModel.searchQuery, isEmpty);
    });

    test('updates search query text correctly', () {
      viewModel.updateSearchQuery('Plaça de Catalunya');
      expect(viewModel.searchQuery, 'Plaça de Catalunya');
    });

    test('resetRotation resets rotation to 0', () {
      viewModel.resetRotation();
      expect(viewModel.currentRotation, 0);
      expect(viewModel.isRotated, isFalse);
    });
  });
}
