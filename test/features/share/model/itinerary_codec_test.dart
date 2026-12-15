import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/share/model/itinerary_codec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../routes/fixtures/sample_itinerary.dart';

/// Itinerari sencer dins de l'enllaç (US #290).
void main() {
  final day = DateTime(2026, 12, 12);

  test('arriba el mateix itinerari', () {
    final sent = sampleItinerary(day, true);
    final read = ItineraryCodec.tryDecode(ItineraryCodec.encode(sent))!;

    expect(read.legs, hasLength(sent.legs.length));
    for (final (i, leg) in read.legs.indexed) {
      final original = sent.legs[i];
      expect(leg.mode, original.mode);
      expect(leg.startTime, original.startTime);
      expect(leg.endTime, original.endTime);
      expect(leg.from.name, original.from.name);
      expect(leg.from.point, original.from.point);
      expect(leg.to.name, original.to.name);
      expect(leg.line?.shortName, original.line?.shortName);
      expect(leg.line?.headsign, original.line?.headsign);
      expect(leg.color.toARGB32(), original.color.toARGB32());
      expect(
        [for (final stop in leg.intermediateStops) (stop.name, stop.point)],
        [
          for (final stop in original.intermediateStops)
            (stop.name, stop.point),
        ],
      );
      expect(leg.points.first, original.points.first);
      expect(leg.points.last, original.points.last);
    }
    // També es pot desar (#187)
    expect(read.toFavouritePayload(), sent.toFavouritePayload());
  });

  test('porta la línia i les parades encara que no hi hagi ids d’OTP', () {
    final sent = Itinerary(
      legs: [
        for (final leg in sampleItinerary(day, true).legs)
          if (leg.mode.isTransit)
            ItineraryLeg(
              mode: leg.mode,
              from: leg.from,
              to: leg.to,
              startTime: leg.startTime,
              endTime: leg.endTime,
              line: leg.line,
              transitIds: leg.transitIds,
            )
          else
            leg,
      ],
    );
    final read = ItineraryCodec.tryDecode(ItineraryCodec.encode(sent))!;

    final metro = read.legs[1];
    expect(metro.otp, isNull);
    expect(metro.transitIds?.routeId, sent.legs[1].transitIds?.routeId);
    expect(metro.transitIds?.toStopId, sent.legs[1].transitIds?.toStopId);
    expect(read.toFavouritePayload(), sent.toFavouritePayload());
  });

  test('el recorregut conserva les cantonades i treu els punts sobrers', () {
    final leg = sampleItinerary(day).legs.first;
    final read = ItineraryCodec.tryDecode(
      ItineraryCodec.encode(
        Itinerary(
          legs: [
            ItineraryLeg(
              mode: LegMode.walk,
              from: leg.from,
              to: leg.to,
              startTime: leg.startTime,
              endTime: leg.endTime,
              points: const [
                LatLng(41.38, -2.16),
                LatLng(41.39, -2.16),
                LatLng(41.4, -2.16),
                LatLng(41.4, -2.15),
              ],
            ),
          ],
        ),
      ),
    )!;
    expect(read.legs.single.points, const [
      LatLng(41.38, -2.16),
      LatLng(41.4, -2.16),
      LatLng(41.4, -2.15),
    ]);
  });

  test('el que no és un itinerari es descarta', () {
    final text = ItineraryCodec.encode(sampleItinerary(day))!;
    for (final bad in [
      null,
      '',
      'hola',
      '%%%',
      text.substring(0, text.length ~/ 2),
      'A' * (ItineraryCodec.maxLength + 1),
    ]) {
      expect(ItineraryCodec.tryDecode(bad), isNull);
    }
  });

  test('un enllaç malmès no dona mai un itinerari diferent', () {
    final text = ItineraryCodec.encode(sampleItinerary(day))!;
    for (var i = 0; i < text.length; i++) {
      final other = text[i] == 'x' ? 'y' : 'x';
      for (final bad in [
        text.substring(0, i),
        text.replaceRange(i, i + 1, other),
      ]) {
        final read = ItineraryCodec.tryDecode(bad);
        // Si només falta el final, encara es pot llegir sencer
        if (read != null) expect(ItineraryCodec.encode(read), text);
      }
    }
  });

  test('si és massa llarg no hi va', () {
    final leg = sampleItinerary(day).legs.first;
    expect(
      ItineraryCodec.encode(Itinerary(legs: List.filled(21, leg))),
      isNull,
    );
  });
}
