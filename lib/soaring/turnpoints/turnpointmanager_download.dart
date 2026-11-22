import 'package:csv/csv.dart';
import 'package:flutter_soaring_forecast/soaring/app/constants.dart'
    show TURNPOINTMANAGER_TURNPOINTS_URL;
import 'package:flutter_soaring_forecast/soaring/drift/turnpoint/turnpoints.dart';
import 'package:flutter_soaring_forecast/soaring/turnpoints/turnpoints_importer.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart' show PackageInfo;

class TurnpointManagerDownloader {
  final http.Client _client;

  TurnpointManagerDownloader({http.Client? client})
    : _client = client ?? http.Client();

  /// Downloads turnpoints from TurnpointManager for the specified bounding box.
  ///
  /// Parameters:
  /// - [south]: Southern latitude boundary
  /// - [west]: Western longitude boundary
  /// - [north]: Northern latitude boundary
  /// - [east]: Eastern longitude boundary
  ///
  /// Returns a list of parsed [Turnpoint] objects from the returned CSV file.
  Future<List<Turnpoint>> downloadTurnpointsForBounds({
    required double south,
    required double west,
    required double north,
    required double east,
  }) async {
    final uri = Uri.parse(TURNPOINTMANAGER_TURNPOINTS_URL).replace(
      queryParameters: {
        'south': south.toString(),
        'west': west.toString(),
        'north': north.toString(),
        'east': east.toString(),
      },
    );

    // PackageInfo packageInfo = await _queryPackageInfo();
    // String version = packageInfo.version;
    // String buildNumber = packageInfo.buildNumber;
    // print('version: $version, buildNumber: $buildNumber');

    print('Requesting turnpoints from TurnpointManager: $uri');

    final response = await _client.get(
      uri,
     // headers: {'User-Agent': 'GBSC-SoaringForecast/$version/$buildNumber'},
      headers: {'User-Agent': 'GBSC-SoaringForecast/1.18.1+54'},
    );

    if (response.statusCode == 200) {
      final body = response.body.replaceAll('\r\n', '\n');
      final List<List<dynamic>> parsedCsv = csv.decode(body);
      return await TurnpointsImporter.convertTurnpointCsvListToTurnpoints(
        parsedCsv,
      );
    } else {
      throw Exception(
        'Failed to download turnpoints from TurnpointManager. '
        'Status code: ${response.statusCode}',
      );
    }
  }

  Future<PackageInfo> _queryPackageInfo() async {
    final packageInfo = await PackageInfo.fromPlatform();
    return packageInfo;
  }
}
