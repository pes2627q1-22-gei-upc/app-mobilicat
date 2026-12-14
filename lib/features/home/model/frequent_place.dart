import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

enum FrequentPlaceType {
  home('home', 'Casa', Icons.home_rounded),
  work('work', 'Feina', Icons.work_rounded),
  university('university', 'Universitat', Icons.school_rounded),
  custom('custom', 'Altre lloc', Icons.place_rounded);

  FrequentPlaceType(this.apiValue, this.labelCa, this.icon);

  final String apiValue;
  final String labelCa;
  final IconData icon;

  /// Nom traduït a l'idioma de l'app.
  String get label => tr(labelCa);
}

class FrequentPlace {
  const FrequentPlace({
    required this.id,
    required this.label,
    required this.type,
    required this.location,
    this.address,
  });

  factory FrequentPlace.fromJson(Object? value) {
    if (value is! Map) {
      throw const FormatException('Lloc freqüent invàlid');
    }

    final id = value['id'];
    final label = value['label'];
    final lat = value['latitude'];
    final lon = value['longitude'];

    if (id is! String || label is! String || lat is! num || lon is! num) {
      throw const FormatException('Dades del lloc freqüent invàlides');
    }

    final typeName = value['type'];
    final type = FrequentPlaceType.values.firstWhere(
      (item) => item.apiValue == typeName,
      orElse: () => FrequentPlaceType.custom,
    );

    return FrequentPlace(
      id: id,
      label: label,
      type: type,
      location: LatLng(lat.toDouble(), lon.toDouble()),
      address: value['address'] is String ? value['address'] as String : null,
    );
  }

  final String id;
  final String label;
  final FrequentPlaceType type;
  final LatLng location;
  final String? address;

  FrequentPlace copyWith({
    String? id,
    String? label,
    FrequentPlaceType? type,
    LatLng? location,
    String? address,
  }) {
    return FrequentPlace(
      id: id ?? this.id,
      label: label ?? this.label,
      type: type ?? this.type,
      location: location ?? this.location,
      address: address ?? this.address,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'label': label,
      'type': type.apiValue,
      'latitude': location.latitude,
      'longitude': location.longitude,
      if (address != null && address!.isNotEmpty) 'address': address,
    };
  }
}

/// Formulari d'un lloc freqüent a mitges, mentre l'usuari tria el punt al
/// mapa. Així, en tornar, el formulari es reobre tal com l'havia deixat.
class FrequentPlaceDraft {
  const FrequentPlaceDraft({
    this.existing,
    this.type = FrequentPlaceType.custom,
    this.label = '',
    this.address,
    this.location,
  });

  /// Lloc que s'està editant; null si se n'afegeix un de nou.
  final FrequentPlace? existing;
  final FrequentPlaceType type;
  final String label;
  final String? address;
  final LatLng? location;

  /// Encara no s'hi ha escrit ni triat res.
  bool get isEmpty =>
      existing == null &&
      type == FrequentPlaceType.custom &&
      label.trim().isEmpty &&
      address == null &&
      location == null;

  /// El punt triat al mapa substitueix l'anterior i l'adreça que hi anava.
  FrequentPlaceDraft withPickedLocation(LatLng point) {
    return FrequentPlaceDraft(
      existing: existing,
      type: type,
      label: label,
      location: point,
    );
  }
}
