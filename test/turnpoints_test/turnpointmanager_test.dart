import 'package:flutter_soaring_forecast/soaring/drift/turnpoint/turnpoints.dart';
import 'package:flutter_soaring_forecast/soaring/turnpoints/turnpointmanager_download.dart';
import 'package:flutter_test/flutter_test.dart' show test, greaterThan, expect;


// Run this test via the command line:
// dart test test/turnpoints_test/turnpointmanager_test.dart
void main() {
  test('TurnpointManagerDownloader.downloadTurnpointsForBounds returns turnpoints > 0', () async {
    final downloader = TurnpointManagerDownloader();

    //  NE LatLng(41.2665329, -73.6473083), LatLng(45.0120811, -70.5046997));
    // Bounding box covering New England region
    const double south = 41.2665329;
    const double west = -73.6473083;
    const double north = 45.0120811;
    const double east = -70.5046997;

    final List<Turnpoint> turnpoints = await downloader.downloadTurnpointsForBounds(
      south: south,
      west: west,
      north: north,
      east: east,
    );

    expect(turnpoints.length, greaterThan(0));
  });
}
