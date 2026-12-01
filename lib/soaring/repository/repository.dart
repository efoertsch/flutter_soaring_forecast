import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:android_media_store/android_media_store.dart';

//import 'package:media_store_plus/media_store_plus.dart';
import 'package:collection/collection.dart';
import 'package:csv/csv.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_map/src/geo/latlng_bounds.dart';
import 'package:flutter_soaring_forecast/auth/secrets.dart';
import 'package:flutter_soaring_forecast/soaring/app/constants.dart'
    show
        DisplayUnits,
        PreferenceOption,
        RASP_BASE_URL,
        RaspDisplayOptions,
        WxBriefBriefingRequest,
        WxBriefTypeOfBrief;
import 'package:flutter_soaring_forecast/soaring/drift/app_database.dart';
import 'package:flutter_soaring_forecast/soaring/drift/task/tasks.dart';
import 'package:flutter_soaring_forecast/soaring/drift/taskturnpoint/task_turnpoints.dart';
import 'package:flutter_soaring_forecast/soaring/drift/turnpoint/turnpoints.dart';
import 'package:flutter_soaring_forecast/soaring/forecast/forecast_data/soaring_forecast_image.dart';
import 'package:flutter_soaring_forecast/soaring/repository/ImageCacheManager.dart';
import 'package:flutter_soaring_forecast/soaring/repository/one800wxbrief/metar_taf_response.dart';
import 'package:flutter_soaring_forecast/soaring/repository/one800wxbrief/one800wxbrief.dart';
import 'package:flutter_soaring_forecast/soaring/repository/one800wxbrief/one800wxbrief_api.dart';
import 'package:flutter_soaring_forecast/soaring/repository/options/rasp_options_api.dart';
import 'package:flutter_soaring_forecast/soaring/repository/options/settings.dart';
import 'package:flutter_soaring_forecast/soaring/repository/options/sua_region_files.dart';
import 'package:flutter_soaring_forecast/soaring/repository/options/turnpoint_regions.dart';
import 'package:flutter_soaring_forecast/soaring/repository/rasp/estimated_flight_avg_summary.dart';
import 'package:flutter_soaring_forecast/soaring/repository/rasp/gliders.dart';
import 'package:flutter_soaring_forecast/soaring/repository/usgs/national_map.dart';
import 'package:flutter_soaring_forecast/soaring/turnpoints/cup/cup_styles.dart';
import 'package:flutter_soaring_forecast/soaring/turnpoints/turnpoint_utils.dart';
import 'package:flutter_soaring_forecast/soaring/turnpoints/turnpointmanager_download.dart';
import 'package:flutter_soaring_forecast/soaring/turnpoints/turnpoints_importer.dart';
import 'package:flutter_soaring_forecast/soaring/windy/data/windy_altitude.dart';
import 'package:flutter_soaring_forecast/soaring/windy/data/windy_layer.dart';
import 'package:flutter_soaring_forecast/soaring/windy/data/windy_model.dart';
import 'package:flutter_soaring_forecast/soaring/wxbrief/data/briefing_option.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:logger/logger.dart' as DLogger; // Level conflict with Dio
import 'package:path/path.dart' as p;
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:retrofit/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../local_forecast/data/local_forecast_favorite.dart';
import 'dio_interceptor.dart';
import 'rasp/forecast_models.dart';
import 'rasp/forecast_types.dart';
import 'rasp/rasp_api.dart';
import 'rasp/regions.dart';
import 'usgs/usgs_api.dart';

class Repository {
  static Repository? _repository;
  static Dio _dio = Dio();
  static late BuildContext? _context;
  static late RaspClient _raspClient;
  static late RaspOptionsClient _raspOptionsClient;
  static UsgsClient? _usgsClient;
  static One800WxBriefClient? _one800WxBriefClient;
  static late AppDatabase _appDatabase;
  static var logger = DLogger.Logger();
  static SharedPreferences? sharedPreferences;

  static const String _SELECTED_REGION = "SELECTED_REGION";
  static const String _DEFAULT_SELECTED_REGION = "NewEngland";
  static const String _FORECAST_LIST = "FORECAST_LIST";
  static const String _SELECTED_FORECAST = "SELECTED_FORECAST";
  static const String _FORECAST_OVERLAY_OPACITY = 'FORECAST_OVERLAY_OPACITY';
  static const String _CURRENT_TASK_ID = "CURRENT_TASK_ID";
  static const String _AIRPORT_CODES_FOR_METAR = "AIRPORT_CODES_FOR_METAR_TAF";
  static const String _ICAO_CODE_DELIMITER = " ";
  static const String _WXBRIEF_AIRPORT_ID = "WXBRIEF_AIRPORT_ID";
  static const String _BEGINNER_FORECAST_MODE = "BEGINNER_FORECAST_MODE";
  static const String _LOCAL_FORECAST_FAVORITE = "LOCAL_FORECAST_FAVORITE";
  static const String _LAST_FORECAST_TIME = "LAST_FORECAST_TIME";
  static const String _MY_GLIDERS = "MY_GLIDER_POLARS";
  static const String _SELECTED_GLIDER = "SELECTED_GLIDER";
  static const String _DISPLAY_UNITS = "DISPLAY_UNITS";
  static const String _DISPLAY_XCSOAR_VALUES = "DISPLAY_XCSOAR_VALUES";

  static const String _WXBRIEF_AIRCRAFT_REGISTRATION =
      "WXBRIEF_AIRCRAFT_REGISTRATION";
  static const String _WXBRIEF_ACCOUNT_NAME = "WXBRIEF_ACCOUNT_NAME";
  static const String _WXBRIEF_CORRIDOR_WIDTH = "WXBRIEF_CORRIDOR_WIDTH";
  static const String _WXBRIEF_WINDS_ALOFT_WIDTH = "WXBRIEF_WINDS_ALOFT_WIDTH";
  static const String _WX_BRIEF_SHOW_AUTH_SCREEN = "WX_BRIEF_SHOW_DISCLAIMER";
  static const String _EXPERIMENTAL_ESTIMATED_FLIGHT_FLAG =
      "EXPERIMENTAL_ESTIMATED_TASK_FLAG";

  static final _fullForecastList = <Forecast>[];
  static final _displayableForecastList = <Forecast>[];
  static final List<Group> _settingGroups = <Group>[];

  static Gliders? _fullGliderList = null;
  static Gliders? _customGliders = null;

  // this value MUST be the same value as that in the settings.json file.
  static const String _SHOW_ESTIMATED_FLIGHT_BUTTON =
      "SHOW_ESTIMATED_FLIGHT_BUTTON";

  static const String _SHOW_ESTIMATED_FLIGHT_EXPERIMENTAL_TEXT =
      "SHOW_ESTIMATED_FLIGHT_EXPERIMENTAL_TEXT";
  static const String _SHOW_POLAR_HELP = "SHOW_POLAR_HELP";

  Repository._();

  // BuildContext should only be null if repository created in WorkManager task!!!
  factory Repository(BuildContext? context, AppDatabase appDatabase) {
    if (_repository == null) {
      _repository = Repository._();
      _context = context;
      _appDatabase = appDatabase;
      _dio.options.receiveTimeout = Duration(seconds: 30);
      _dio.options.followRedirects = true;
      if (kDebugMode) {
        _dio.interceptors.add(
          // https://flutterawesome.com/a-simple-dio-log-interceptor-which-has-coloring-features-and-json-formatting/
          DioInterceptor(
            // Disabling headers and timeout would minimize the logging output.
            // Optional, defaults to true
            logRequestTimeout: false,
            logRequestHeaders: true,
            logResponseHeaders: true,
            // Optional, defaults to the 'log' function in the 'dart:developer' package.
            logger: debugPrint,
          ),
        );
      }
      // See https://www.flutterdecode.com/dio-interceptors-in-flutter-example/ for dio logging interceptor
      _raspClient = RaspClient(_dio);
      _raspOptionsClient = RaspOptionsClient(_dio);
    }
    return _repository!;
  }

  // The order of API calls to get a forecast
  // 1. current.json - gets all regions and dates for each region for which some model forecasts have been created
  //
  // 2. status.json - for selected region and date, call status.json to provide list of models (gfs, nam, rap,..), times,
  //    and gps lat/longs for generated forecasts
  //
  // 3. Based on selected region (e.g. 'NewEngland'), model(e.g. 'NAM'),
  //    date and forecast type(eg.' wstar') , retrieve corresponding forecast bitmaps.
  //

  ///  1. Get the list of available forecast regions (e.g. NewEngland, Mifflin) and forecast dates, etc for each region
  Future<Regions> getRegions() async {
    return _raspClient.getRegions();
  }

  Future<bool> isBeginnerForecastMode() async {
    return await getGenericBool(
      key: _BEGINNER_FORECAST_MODE,
      defaultValue: true,
    );
  }

  // true is to display 'simple' forecast select, false to display 'expert' forecast select
  Future<void> setBeginnerForecastMode(bool isBeginnerForecastMode) async {
    await saveGenericBool(
      key: _BEGINNER_FORECAST_MODE,
      value: isBeginnerForecastMode,
    );
  }

  Future<String> getSelectedRegionName() async {
    return await getGenericString(
      key: _SELECTED_REGION,
      defaultValue: _DEFAULT_SELECTED_REGION,
    );
  }

  Future<void> saveSelectedRegionName(String regionName) async {
    await saveGenericString(key: _SELECTED_REGION, value: regionName);
  }

  /// 2. For selected region, iterate through dates for which forecasts have
  /// been provided to find all models (gfs,nam,...) and forecast dates
  Future<Region> loadForecastModelsByDateForRegion(Region region) async {
    region.clearRegionModelDates();
    List<String> printdates = region.printDates!;
    List<String> dates = region.dates!;
    for (int i = 0; i < region.dates!.length; ++i) {
      try {
        ForecastModels forecastModels = await getForecastModelsForRegionAndDate(
          region.name!,
          dates[i],
        );
        region.addForecastModelsForDate(
          forecastModels,
          dates[i],
          printdates[i],
        );
      } catch (error, stackTrace) {
        logger.e(stackTrace);
      }
    }
    return new Future<Region>.value(region);
  }

  // Date in yyyy-mm-dd format
  Future<ForecastModels> getForecastModelsForRegionAndDate(
    String regionName,
    String date,
  ) async {
    return await _raspClient.getForecastModels(regionName, date);
  }

  /// Get the list of forecasts that are generated.
  /// Note we use a customized list held locally.
  Future<List<Forecast>> getDisplayableForecastList() async {
    /// Retrieves a list of forecast types
    try {
      if (_displayableForecastList.isNotEmpty) {
        return _displayableForecastList;
      }
      _displayableForecastList.addAll(await _getCustomForecastList());
      // check again, user might not have saved a custom list
      if (_displayableForecastList.isNotEmpty) {
        return _displayableForecastList;
      } else {
        // Oh well, get the complete list and just return those forecasts
        // that would have related server jpegs/pngs.
        await getFullForecastList();
        _displayableForecastList.addAll(
          _fullForecastList
              .where((forecast) => forecast.selectable == true)
              .toList(),
        );
        // Shallow copy of list
        return _displayableForecastList.toList();
      }
    } catch (error, stackTrace) {
      logger.e(stackTrace);
      return <Forecast>[];
    }
  }

  Future<List<Forecast>> getFullForecastList() async {
    /// Retrieves a list of all forecast types - includes ones that aren't selectable
    /// for a RASP forecast
    try {
      if (_fullForecastList.isEmpty) {
        _fullForecastList.addAll(await _getForecastListFromAssets());
      }
      return _fullForecastList;
    } catch (error, stackTrace) {
      logger.e(stackTrace);
      return <Forecast>[];
    }
  }

  Future<List<Forecast>> _getForecastListFromAssets() async {
    final json = await DefaultAssetBundle.of(
      _context!,
    ).loadString('assets/json/forecast_options.json');
    ForecastTypes forecastTypes = forecastTypesFromJson(json);
    return forecastTypes.forecasts;
  }

  Future<List<Forecast>> _getCustomForecastList() async {
    final forecasts = <Forecast>[];
    final jsonString = await getGenericString(
      key: _FORECAST_LIST,
      defaultValue: "",
    );
    if (jsonString.isNotEmpty) {
      final forecastTypes = forecastTypesFromJson(jsonString);
      forecasts.addAll(forecastTypes.forecasts);
    }
    return forecasts;
  }

  Future<bool> deleteCustomForecastList() async {
    _displayableForecastList.clear();
    return await _deleteGenericString(key: _FORECAST_LIST);
  }

  Future<bool> saveForecasts(List<Forecast> forecasts) async {
    _displayableForecastList.clear();
    _displayableForecastList.addAll(forecasts);
    final jsonForecasts = forecastTypesToJson(
      ForecastTypes(forecasts: _displayableForecastList),
    );
    return await saveGenericString(key: _FORECAST_LIST, value: jsonForecasts);
  }

  Future<void> saveSelectedForecast(Forecast forecast) async {
    String jsonString = jsonEncode(forecast);
    await saveGenericString(key: _SELECTED_FORECAST, value: jsonString);
  }

  Future<Forecast?> getSelectedForecast() async {
    String jsonString = await getGenericString(
      key: _SELECTED_FORECAST,
      defaultValue: "",
    );
    if (jsonString.isEmpty) return null;
    return Forecast.fromJson(jsonDecode(jsonString));
  }

  /**
   * Get point forecast for specific lat/long
   *
   * @param region       - e.g. NewEngland
   * @param date    - eg 2022-04-17
   * @param model        - e.g. GFS
   * @param time   - eg 1200
   * @param lat
   * @param lon
   * @param forecasts - a space separated list of forecast types
   * @return
   */
  Future<HttpResponse> getLatLngForecast(
    String region,
    String date,
    String model,
    String time,
    String lat,
    String lon,
    String forecasts,
  ) {
    final String contentType = "application/x-www-form-urlencoded";
    return _raspClient.getLatLongPointForecast(
      contentType,
      region,
      date,
      model,
      time,
      lat,
      lon,
      forecasts,
    );
  }

  /*
  * @param region - "NewEngland"
  * @param date - "2018-03-31"
  * @param model - "gfs"
  * @param time - "0900@1000@1100"   times separated by @
  * @param lat - "43.1394043"
  * @param lon - "-72.0759888"
  * @param param  -  "wstar@hwcrit" @ separated forecast codes
  * @return
  */
  // Got error when putting Content-type in @Headers annotation

  Future<HttpResponse<String>> getDaysForecastForLatLong(
    String region,
    String date,
    String model,
    String times,
    String lat,
    String lon,
    String params,
  ) {
    final String contentType = "application/x-www-form-urlencoded";
    final responseBody = _raspClient.getDaysForecastForLatLong(
      contentType,
      region,
      date,
      model,
      times,
      lat,
      lon,
      params,
    );
    debugPrint("responseBody: ${responseBody.toString()}");
    return responseBody;
  }

  Future<EstimatedFlightSummary?> getEstimatedFlightSummary(
    String region,
    String date,
    String model,
    String grid,
    String time,
    String glider,
    double polarFactor,
    String polarCoefficients,
    double thermalSinkRate,
    double thermalMultipler,
    String turnpoints,
  ) async {
    EstimatedFlightSummary? optimalFlightSummary;
    final String contentType = "application/x-www-form-urlencoded";
    await _raspClient
        .getEstimatedFlightAverages(
          contentType,
          region,
          date,
          model,
          grid,
          time,
          glider,
          polarFactor,
          polarCoefficients,
          thermalSinkRate,
          thermalMultipler,
          turnpoints,
        )
        .then((httpResponse) {
          if (httpResponse.response.statusCode! >= 200 &&
              httpResponse.response.statusCode! < 300 &&
              httpResponse.data.length > 0 &&
              httpResponse.data.substring(0, 1) == "{") {
            debugPrint(" httpResponse: " + httpResponse.data);
            optimalFlightSummary = EstimatedFlightSummary.fromJson(
              jsonDecode(httpResponse.data),
            );
          } else {
            if (httpResponse.data.length > 0) {
              var summary = RouteSummary(error: httpResponse.data);
              optimalFlightSummary = EstimatedFlightSummary(
                routeSummary: summary,
              );
            }
          }
        })
        .catchError((onError) {
          var summary = RouteSummary(error: onError.toString());
          optimalFlightSummary = EstimatedFlightSummary(routeSummary: summary);
        });
    return optimalFlightSummary;
  }

  Future<double> getForecastOverlayOpacity() async {
    return await getGenericDouble(
      key: _FORECAST_OVERLAY_OPACITY,
      defaultValue: 50,
    );
  }

  Future<void> setForecastOverlayOpacity(double forecastOverlayOpacity) async {
    await saveGenericDouble(
      key: _FORECAST_OVERLAY_OPACITY,
      value: forecastOverlayOpacity,
    );
  }

  // Future<void> saveViewBounds(ViewBounds mapBoundsAndZoom) async {
  //   Map json = mapBoundsAndZoom.toJson();
  //   var stringBounds = jsonEncode(json);
  //   await saveGenericString(key: _VIEW_MAP_BOUNDS, value: stringBounds);
  // }
  //
  // Future<ViewBounds?> getViewBoundsAndZoom() async {
  //   String stringBounds =
  //       await getGenericString(key: _VIEW_MAP_BOUNDS, defaultValue: "");
  //   if (stringBounds.isEmpty) {
  //     return null;
  //   }
  //   var mapBoundsAndZoom = ViewBounds.fromJson(jsonDecode(stringBounds));
  //   return mapBoundsAndZoom;
  //}

  Future<void> saveLastForecastTime(int timeInMillSecs) async {
    saveGenericInt(key: _LAST_FORECAST_TIME, value: timeInMillSecs);
  }

  Future<int> getLastForecastTime() async {
    return await getGenericInt(key: _LAST_FORECAST_TIME, defaultValue: 0);
  }

  // ----------- Get RASP forecast images -----------------------
  Future<SoaringForecastImage> getRaspForecastImageByUrl(
    SoaringForecastImage soaringForecastImage,
  ) async {
    String fullUrl = RASP_BASE_URL + soaringForecastImage.imageUrl;
    Image image;
    if (kIsWasm) {
      image = Image.network(fullUrl);
    } else {
      File file = await ImageCacheManager().getSingleFile(fullUrl);
      image = Image.file(file);
    }
    soaringForecastImage.setImage(image);
    return Future<SoaringForecastImage>.value(soaringForecastImage);
  }

  Future<Image> getRaspForecastImageByParms(
    String regionName,
    String forecastDate,
    String model,
    String forecastType,
    String forecastTime,
    String imageType,
  ) async {
    return getRaspForecastImage(
      RASP_BASE_URL +
          "/$regionName/$forecastDate/$model/$forecastType.$forecastTime}local.d2.$imageType.png",
    );
  }

  getRaspForecastImage(String url) async {
    Image image;
    if (kIsWasm) {
      image = Image.network(url);
    } else {
      File file = await ImageCacheManager().getSingleFile(url);
      image = Image.file(file);
    }
    return Future<Image>.value(image);
  }

  // TODO Got to be a better way for doing this
  // Need to make default value match to that in settings.json
  Future<String> getDefaultForecastTime() async {
    await getSettingOptionsFromAssets();
    return getGenericString(key: 'INITIAL_FORECAST_HOUR', defaultValue: '1300');
  }

  Future<int> getCountOfAirports() async {
    int count = await _appDatabase.airportsDao.getCount();
    return count;
  }

  //@transaction
  Future<int?> deleteAllAirports() async {
    return _appDatabase.airportsDao.deleteAll();
  }

  Future<int> insertAllAirports(List<Airport> airports) async {
    List<AirportsCompanion> airportCompanions = [];
    for (Airport airport in airports) {
      airportCompanions.add(
        AirportsCompanion(
          ident: Value(airport.ident),
          type: Value(airport.type),
          name: Value(airport.name),
          latitudeDeg: Value(airport.latitudeDeg),
          longitudeDeg: Value(airport.longitudeDeg),
          elevationFt: Value(airport.elevationFt),
          state: Value(airport.state),
          municipality: Value(airport.municipality),
        ),
      );
    }

    return await _appDatabase.airportsDao.insertAll(airportCompanions);
  }

  Future<List<Airport>?> findAirports(String searchTerm) async {
    return await _appDatabase.airportsDao.findAirports('%' + searchTerm + '%');
  }

  Future<String> getSelectedAirportCodesAsString() async {
    return await getGenericString(
      key: _AIRPORT_CODES_FOR_METAR,
      defaultValue: "",
    );
  }

  void saveSelectedAirportCodes(String icaoCodes) async {
    await saveGenericString(key: _AIRPORT_CODES_FOR_METAR, value: icaoCodes);
  }

  Future<List<Airport>?> getSelectedAirports(List<String> icaoCodes) async {
    return await _appDatabase.airportsDao.selectIcaoIdAirports(icaoCodes);
  }

  Future<Airport?> getAirportById(String ident) async {
    Airport? airport = await _appDatabase.airportsDao.getAirportByIdent(ident);

    return airport;
  }

  /**
   * @return List of icao airport codes eg KORH, KBOS, ...
   */
  Future<List<String>> getSelectedAirportCodesList() async {
    String airportCodes = await getSelectedAirportCodesAsString();
    return airportCodes.trim().split(" ");
  }

  void addAirportCodeToSelectedIcaoCodes(String icaoCode) async {
    String oldIcaoCodes = await getSelectedAirportCodesAsString();
    if (!oldIcaoCodes.contains(icaoCode)) {
      final newSelectedIcaoCodes =
          oldIcaoCodes + _ICAO_CODE_DELIMITER + icaoCode;
      saveSelectedAirportCodes(newSelectedIcaoCodes);
    }
  }

  void storeNewAirportOrder(List<Airport> airports) async {
    final sb = new StringBuffer();
    airports.forEach((airport) {
      sb.write(airport.ident);
      sb.write(_ICAO_CODE_DELIMITER);
    });

    saveSelectedAirportCodes(sb.toString());
  }

  // ----- Turnpoints ----------------------------------
  Future<int?> deleteAllTurnpoints() async {
    return _appDatabase.turnpointsDao.deleteAllTurnpoints();
  }

  Future<int> getCountOfTurnpoints() async {
    return await _appDatabase.turnpointsDao.getCount();
  }

  Future<int?> insertTurnpoint(Turnpoint turnpoint) async {
    return _appDatabase.turnpointsDao.insert(turnpoint.toCompanion(false));
  }

  Future<int> insertAllTurnpoints(List<Turnpoint> turnpoints) {
    return _appDatabase.turnpointsDao.insertAll(turnpoints);
  }

  Future<List<Turnpoint>> getAllTurnpoints() async {
    return _appDatabase.turnpointsDao.listAllTurnpoints();
  }

  Future<List<Turnpoint>> getTurnpointsWithinBounds(
    LatLngBounds latLngBounds,
  ) async {
    // key comes from settings.json
    final landableOnly = await getGenericBool(
      key: "DISPLAY_LANDABLE_TURNPOINTS",
      defaultValue: true,
    );
    if (landableOnly) {
      return _appDatabase.turnpointsDao.getLandableTurnpointsWithinBounds(
        latLngBounds.southWest.latitude,
        latLngBounds.southWest.longitude,
        latLngBounds.northEast.latitude,
        latLngBounds.northEast.longitude,
      );
    }
    return _appDatabase.turnpointsDao.getTurnpointsWithinBounds(
      latLngBounds.southWest.latitude,
      latLngBounds.southWest.longitude,
      latLngBounds.northEast.latitude,
      latLngBounds.northEast.longitude,
    );
  }

  Future<List<Turnpoint>> findTurnpoints(String query) async {
    return _appDatabase.turnpointsDao.findTurnpoints('%' + query + '%');
  }

  Future<Turnpoint?> getTurnpointByCode(String code) async {
    return _appDatabase.turnpointsDao.getTurnpointByCode(code);
  }

  Future<Color> getColorForTurnpoint(String turnpointCode) async {
    Turnpoint? turnpoint = await getTurnpointByCode(turnpointCode);
    return (turnpoint != null)
        ? TurnpointUtils.getColorForTurnpointIcon(turnpoint.style)
        : Colors.red;
  }

  Future<String?> writeTurnpointsToFile(
    String turnpointsFileName,
    String turnpointData,
  ) async {
    if (kIsWasm || !Platform.isAndroid) {
      String? fileuri = await FileSaver.instance.saveAs(
        name: turnpointsFileName,
        bytes: utf8.encode(turnpointData),
        // or file / filePath / link
        //fileExtension: "cup",
        includeExtension: false,
        mimeType: MimeType.other,
        // subfolder: "SoaringForecast", // optional: Download/My App/report.pdf
      );
      return (fileuri != null) ? fileuri.split("/").last : null;
    } else {
      // Should only be Android
      String? fileuri = await FileSaver.instance.saveToDownloads(
        name: turnpointsFileName,
        bytes: utf8.encode(turnpointData),
        // or file / filePath / link
        //fileExtension: "cup",
        includeExtension: false,
        mimeType: MimeType.other,
        // subfolder: "SoaringForecast", // optional: Download/My App/report.pdf
      );
      if (fileuri != null) {
        return await getFileNameFromContentUri(fileuri, false);
      } else
        return null;
    }
  }

  //
  Future<String?> getFileNameFromContentUri(
    String uriString,
    bool returnFullPath,
  ) async {
    if (kIsWasm) return null;
    final mediaStore = AndroidMediaStore.instance;
    try {
      String? file = await mediaStore.uriToPath(uriString);
      // Extract the original file name using the path library
      return (file != null)
          ? (returnFullPath ? file : p.basename(p.basename(file)))
          : null;
    } catch (error, stackTrace) {
      logger.e(stackTrace);
      return null;
    }
  }

  //------  Selected turnpoint files available from turnpoint exchange ------
  Future<List<TurnpointFile>> getListOfTurnpointExchangeRegionFiles() async {
    List<TurnpointRegion> turnpointRegionList = [];
    var stringJson = await _raspOptionsClient.getTurnpointRegions();
    TurnpointRegions turnpointRegions = TurnpointRegions.fromJson(
      jsonDecode(stringJson),
    );
    turnpointRegionList.addAll(turnpointRegions.turnpointRegions!);
    String selectedRegion = await getGenericString(
      key: _SELECTED_REGION,
      defaultValue: _DEFAULT_SELECTED_REGION,
    );
    return turnpointRegionList
        .firstWhere((region) => region.region == selectedRegion)
        .turnpointFiles;
  }



  // eg from https://soaringweb.org/TP/Sterling/Sterling,%20Massachusetts%202021%20SeeYou.cup
  Future<List<Turnpoint>> importTurnpointsFromTurnpointExchange(
    String endUrl,
  ) async {
    List<Turnpoint> turnpoints = [];
    turnpoints.addAll(
      await TurnpointsImporter.getTurnpointsFromTurnpointExchange(endUrl),
    );
    var numberInserted = await insertAllTurnpoints(turnpoints);
    debugPrint("Number turnpoints downloaded: $numberInserted");
    return turnpoints;
  }

  Future<List<Turnpoint>> importTurnpointsFromFile(PlatformFile turnpointFile) async {
    List<Turnpoint> turnpoints = [];
    turnpoints.addAll(
      await TurnpointsImporter.getTurnpointsFromFile(turnpointFile),
    );
    var numberInserted = await insertAllTurnpoints(turnpoints);
    debugPrint("Number turnpoints downloaded: $numberInserted ");
    return turnpoints;
  }

  Future<List<Turnpoint>> importTurnpointsFromTurnpointManagerForBounds(
      {required double south, required double west, required double north, required double east}) async {
    List<Turnpoint> turnpoints = [];
    turnpoints.addAll(
      await TurnpointManagerDownloader().downloadTurnpointsForBounds(south: south,
          west: west, north: north, east: east)
    );
    var numberInserted = await insertAllTurnpoints(turnpoints);
    debugPrint("Number inserted from TurnpointManager: $numberInserted ");
    return turnpoints;
  }

  Future<Turnpoint?> getTurnpoint(String title, String code) async {
    return _appDatabase.turnpointsDao.getTurnpoint(title, code);
  }

  Future<Turnpoint?> getTurnpointById(int turnpointId) async {
    return _appDatabase.turnpointsDao.getTurnpointById(turnpointId);
  }

  Future<int> saveTurnpoint(Turnpoint turnpoint) async {
    return _appDatabase.turnpointsDao.insert(turnpoint.toCompanion(false));
  }

  Future<int> updateTurnpoint(Turnpoint turnpoint) async {
    return _appDatabase.turnpointsDao.updateTurnpoint(turnpoint);
  }

  Future<int?> deleteTurnpoint(int id) async {
    return _appDatabase.turnpointsDao.deleteTurnpoint(id);
  }

  /// Get the types of valid cup styles
  /// Note we use a customized list held locally.
  Future<List<CupStyle>> getCupStyles() async {
    final List<CupStyle> cupListStyles = [];
    try {
      final json = DefaultAssetBundle.of(
        _context!,
      ).loadString('assets/json/turnpoint_styles.json');
      CupStyles cupStyles = cupStylesFromJson(await json);
      cupListStyles.addAll(cupStyles.styles);
    } catch (error, stackTrace) {
      logger.e(stackTrace);
    }
    return Future<List<CupStyle>>.value(cupListStyles);
  }

  // ----- Task ----------------------------------------

  Future<int?> getCountOfTasks() async {
    return await _appDatabase.tasksDao.getCount();
  }

  Future<List<Task>> getAlltasks() async {
    return _appDatabase.tasksDao.listAllTasks();
  }

  Future<Task> getTask(int taskId) async {
    Task? task = await _appDatabase.tasksDao.getTask(taskId);
    return task ?? Task(id: -1);
  }

  Future<int?> saveTask(Task task) async {
    return _appDatabase.tasksDao.insert(task.toCompanion(true));
  }

  Future<int> updateTask(Task task) async {
    return _appDatabase.tasksDao.updateTask(task);
  }

  Future<int?> deleteTask(int taskId) async {
    return _appDatabase.tasksDao.deleteTask(taskId);
  }

  // -1 is no task defined
  Future<int> getCurrentTaskId() async {
    return getGenericInt(key: _CURRENT_TASK_ID, defaultValue: -1);
  }

  // Set to -1 to clear task
  void setCurrentTaskId(int taskId) async {
    saveGenericInt(key: _CURRENT_TASK_ID, value: taskId);
  }

  // ----- Task Turnpoints----------------------------------------

  Future<List<TaskTurnpoint>> getTaskTurnpoints(final int taskId) async {
    return _appDatabase.taskTurnpointsDao.getTaskTurnpoints(taskId);
  }

  Future<int?> insertTaskTurnpoint(final TaskTurnpoint taskTurnpoint) async {
    return _appDatabase.taskTurnpointsDao.insert(
      taskTurnpoint.toCompanion(true),
    );
  }

  Future<int?> updateTaskTurnpoint(final TaskTurnpoint taskTurnpoint) async {
    return _appDatabase.taskTurnpointsDao.updateTaskTurnpoint(taskTurnpoint);
  }

  Future<int?> deleteTaskTurnpoint(final int taskTurnpointId) async {
    return _appDatabase.taskTurnpointsDao.deleteTaskTurnpoint(taskTurnpointId);
  }

  //-------- Map Display Options ----------------------------------------
  Future<List<PreferenceOption>> getRaspDisplayOptions() async {
    List<PreferenceOption> displayOptions = [];
    for (var option in RaspDisplayOptions) {
      final isSelected = await getGenericBool(
        key: option.key,
        defaultValue: option.selected,
      );
      displayOptions.add(
        PreferenceOption(
          key: option.key,
          displayText: option.displayText,
          selected: isSelected,
        ),
      );
    }
    ;
    return displayOptions;
  }

  FutureOr<void> saveRaspDisplayOptions(
    List<PreferenceOption> displayOptions,
  ) async {
    RaspDisplayOptions.forEach((option) async {
      saveRaspDisplayOption(option);
    });
  }

  FutureOr<void> saveRaspDisplayOption(PreferenceOption option) async {
    await saveGenericBool(key: option.key, value: option.selected);
  }

  // ---- USGS calls --------------------------------------------------
  Future<NationalMap> getElevationAtLatLongPoint(
    double latitude,
    double longitude,
  ) {
    if (_usgsClient == null) {
      _usgsClient = UsgsClient(_dio);
    }
    return _usgsClient!.getElevation(
      latitude.toStringAsFixed(6),
      longitude.toStringAsFixed(6),
      "Meters",
    );
  }

  // ------- Special Use Airspace ----------------------

  /**
   * The process to retrieve/display an SUA for the region is
   * 1. See if SUA file already downloaded for region
   * 2. If so, pass on the GeoJson object
   * 3. In any case, get the lastest SUA info from the server
   * 4. If SUA file was available and the file name matches that of the
   * server, it means the file is still most current so stop here
   * 5. If SUA file not available OR the SUA file is no longer current (an updated file is on server)
   * a. download the new file
   * b. if successful download delete the old (if it existed)
   * c. Emit updated GeoJson object
   *
   * @param region
   */

  Future<String?> getGeoJsonSUAForRegion(String region) async {
    if (kIsWasm) {
      return await _getSUAForWeb(region);
    } else {
      return await _getSUAForApp(region);
    }
  }

  //TODO clean up code
  Future<String?> _getSUAForApp(String region) async {
    // 1. Get list of filenames for the region
    final existingSuaFiles = await _getListOfRegionSuaFileNames(region);
    if (existingSuaFiles.isNotEmpty) {
      for (String filename in existingSuaFiles) {
        debugPrint("existingSuaFiles: $filename");
      }
    };
    // 2. Save old file name if matching region and ending in .geojson
    String? oldSuaFilename = existingSuaFiles.firstWhereOrNull(
      (name) => name.startsWith(region) && name.endsWith('.geojson'),
    );
    debugPrint("oldSuaFilename: $oldSuaFilename");
    // 3. Get current sua file name from server
    String? currentSuaFileName = await _getCurrentSUAFileNameForRegion(region);
    debugPrint("currentSuaFileName:${currentSuaFileName != null ? currentSuaFileName : " none found on server!"}");

    if (currentSuaFileName == null) {
      if (oldSuaFilename != null) {
        debugPrint("returning sua from oldSuaFilename: $oldSuaFilename");
        return await _readAppDocFile(oldSuaFilename);
      }
      return null;
    }

    final expectedFileName = '${region}_$currentSuaFileName';

    // 4. If file name is the same, return the file using _readAppDocFile
    if (oldSuaFilename != null &&
        (oldSuaFilename == expectedFileName ||
            oldSuaFilename.endsWith(expectedFileName))) {
      debugPrint("No updated SUA so returning old file: $oldSuaFilename");
      return await _readAppDocFile(oldSuaFilename);
    }

    // 5. If file name is different, download new file
    debugPrint("Have updated SUA file: $currentSuaFileName");
    try {
      String? newSua = await _raspOptionsClient.downloadSuaFile(
        currentSuaFileName,
      );
      if (newSua != null && newSua.isNotEmpty) {
        // Note new sua filename has region added as suffix
        debugPrint("Saving new SUA file: $expectedFileName");
        await _writeStringToAppDocsFile(expectedFileName, newSua);

        // and delete any old sua files for that region (should just be 1, but in case of
        // bugs and have multiples...)
        for (var fileName in existingSuaFiles) {
          debugPrint("Deleting old SUA file: $fileName");
          await _deleteFileFromAppDocsDirectory(fileName);
        }
        return newSua;
      }
    } catch (e) {
      debugPrint("Error downloading SUA file for $region: ${e.toString()}");
    }
    // Fallback to old file if download failed or returned no data
    if (oldSuaFilename != null) {
      debugPrint("Something happened to returning old file: $oldSuaFilename");
      return await _readAppDocFile(oldSuaFilename);
    }

    return null;
  }

  //Always get file from server
  Future<String?> _getSUAForWeb(String region) async {
    String? sua = null;
    String? suaFileName = await _getCurrentSUAFileNameForRegion(region);
    if (suaFileName != null) {
      sua = await _raspOptionsClient.downloadSuaFile(suaFileName);
    }
    return sua;
  }

  Future<String?> _getCurrentSUAFileNameForRegion(String region) async {
    String? suaFileName;
    SUARegionFiles? suaRegionFiles;
    var suaRegionsString = await _raspOptionsClient.getSUARegions();
    if (suaRegionsString != null) {
      suaRegionFiles = SUARegionFiles.fromJson(jsonDecode(suaRegionsString));
      suaFileName = suaRegionFiles.suaRegions
          .singleWhere((suaRegion) => suaRegion.region == region)
          .suaFileName;
    }
    return suaFileName;
  }

  bool equalsIgnoreCase(String string1, String string2) {
    return string1.toLowerCase() == string2.toLowerCase();
  }

  Future<String> _getAppDocsPath() async {
    final directory = await getApplicationDocumentsDirectory();
    return directory.path;
  }

  Future<File> _getAppDocsFile(String fileName) async {
    final path = await _getAppDocsPath();
    return File(path + '/' + fileName);
  }

  Future<String> _readAppDocFile(String fileName) async {
    try {
      final file = await _getAppDocsFile(fileName);
      // Read the file
      final contents = await file.readAsStringSync();
      return contents;
    } catch (e) {
      debugPrint("Error reading $fileName");
      return "";
    }
  }

  Future<File> _writeStringToAppDocsFile(String filename, String data) async {
    final file = await _getAppDocsFile(filename);
    return file.writeAsString(data);
  }

  Future<String?> _seeIfRegionSuaFileExists(String region) async {
    if (kIsWasm) return null;
    String? fileName = null;
    RegExp fileEndsWith = RegExp(region + "_.+\.geojson");
    String path = await _getAppDocsPath();
    final dir = Directory(path);
    final List<FileSystemEntity?> files = await dir.list().toList();
    try {
      fileName = basename(
        files
            .singleWhere(
              (file) => file is File && fileEndsWith.hasMatch(file.path),
              orElse: () => null,
            )!
            .path,
      );
      // debugPrint("SUA file found: $fileName");
    } catch (e) {
      // may get Bad State: No element execption if no file found. We ignore exception
    }
    return fileName;
  }

  Future<List<String>> _getListOfRegionSuaFileNames(String region) async {
    if (kIsWasm) return [];
    List<String> suaFileNames = [];
    try {
      String path = await _getAppDocsPath();
      final dir = Directory(path);
      final List<FileSystemEntity> files = await dir.list().toList();
      for (var file in files) {
        if (file is File) {
          String name = basename(file.path);
          if (name.startsWith(region + "_") && name.endsWith('.geojson')) {
            suaFileNames.add(name);
          }
        }
      }
    } catch (e) {
      debugPrint("Error getting SUA file names for $region: $e");
    }
    return suaFileNames;
  }



  Future<void> _deleteFileFromAppDocsDirectory(String filename) async {
    if (kIsWasm) return;
    final file = await _getAppDocsFile(filename);
    await file.delete();
  }

  //-------------- Methods for Windy options  -----------------------------------

  Future<String> getWindyKey() async {
    return windyKey;
  }

  Future<List<WindyModel>> getWindyModels() async {
    final list = <WindyModel>[];
    final string = await rootBundle.loadString('assets/txt/windy_model.txt');
    string.split("\n").forEach((element) {
      list.add(WindyModel(element));
    });
    return list;
  }

  Future<List<WindyLayer>> getWindyLayers() async {
    final list = <WindyLayer>[];
    final string = await rootBundle.loadString('assets/txt/windy_layer.txt');
    string.split("\n").forEach((element) {
      list.add(WindyLayer(element));
    });
    return list;
  }

  Future<List<WindyAltitude>> getWindyAltitudes() async {
    final list = <WindyAltitude>[];
    final string = await rootBundle.loadString('assets/txt/windy_altitude.txt');
    string.split("\n").forEach((element) {
      list.add(WindyAltitude(element));
    });
    return list;
  }

  Future<String> getCustomWindyHtml() async {
    return await rootBundle.loadString('assets/html/windy.html');
  }

  //------ 1800wxbrief ---------------------------------
  Future<String> getSavedAirportId() async {
    return await getGenericString(
      key: _WXBRIEF_AIRPORT_ID,
      defaultValue: "3B3",
    );
  }

  Future<bool> saveAirportId(String airportId) async {
    return await saveGenericString(key: _WXBRIEF_AIRPORT_ID, value: airportId);
  }

  Future<MetarTafResponse> getMetar({required String location}) async {
    if (_one800WxBriefClient == null) {
      _one800WxBriefClient = One800WxBriefClient(_dio);
    }
    final authorization = _getWxBriefAuthorization();
    return await _one800WxBriefClient!.getMETAR(authorization, location);
  }

  Future<MetarTafResponse> getTaf({required String location}) async {
    if (_one800WxBriefClient == null) {
      _one800WxBriefClient = One800WxBriefClient(_dio);
    }
    final authorization = _getWxBriefAuthorization();
    return await _one800WxBriefClient!.getTAF(authorization, location);
  }

  String _getWxBriefAuthorization() {
    var bytes = utf8.encode(One800WXBriefID + ":" + One800WXBriefPassword);
    return "Basic " + base64.encode(bytes);
  }

  Future<String> getAircraftRegistration() async {
    return getGenericString(
      key: _WXBRIEF_AIRCRAFT_REGISTRATION,
      defaultValue: "",
    );
  }

  Future<bool> setAircraftRegistration(String aircraftRegistration) async {
    return saveGenericString(
      key: _WXBRIEF_AIRCRAFT_REGISTRATION,
      value: aircraftRegistration,
    );
  }

  Future<String> getWxBriefAccountName() {
    return getGenericString(key: _WXBRIEF_ACCOUNT_NAME, defaultValue: "");
  }

  Future<bool> setWxBriefAccountName(String wxbriefAccountName) {
    return saveGenericString(
      key: _WXBRIEF_ACCOUNT_NAME,
      value: wxbriefAccountName,
    );
  }

  Future<String> getWxBriefCorridorWidth() async {
    return getGenericString(key: _WXBRIEF_CORRIDOR_WIDTH, defaultValue: "25");
  }

  Future<bool> setWxBriefCorridorWidth(String corridorWidth) async {
    return saveGenericString(
      key: _WXBRIEF_CORRIDOR_WIDTH,
      value: corridorWidth,
    );
  }

  Future<String> getWxBriefWindsAloftWidth() async {
    return getGenericString(
      key: _WXBRIEF_WINDS_ALOFT_WIDTH,
      defaultValue: "200",
    );
  }

  Future<bool> setWxBriefWindsAloftWidth(String windsAloftWidth) async {
    return saveGenericString(
      key: _WXBRIEF_WINDS_ALOFT_WIDTH,
      value: windsAloftWidth,
    );
  }

  // return true if user no longer wants to see disclaimer
  Future<bool> getWxBriefShowAuthScreen() async {
    return getGenericBool(key: _WX_BRIEF_SHOW_AUTH_SCREEN, defaultValue: true);
  }

  // return true to show disclaimer - false if not
  FutureOr<void> setWxBriefShowAuthScreen(bool displayDisclaimer) {
    saveGenericBool(key: _WX_BRIEF_SHOW_AUTH_SCREEN, value: displayDisclaimer);
  }

  Future<List<BriefingOption>> getWxBriefProductCodes(
    selectedBriefingRequest,
    WxBriefTypeOfBrief selectedTypeOfBrief,
  ) async {
    String filename = "";
    if (selectedBriefingRequest == WxBriefBriefingRequest.AREA_REQUEST) {
      filename = "wxbrief_ab_product_codes.csv";
    } else {
      filename = "wxbrief_product_codes.csv";
    }
    return await getWxBriefingOptions(filename, selectedTypeOfBrief);
  }

  Future<List<BriefingOption>> getWxBriefNGBV2TailoringOptions(
    WxBriefBriefingRequest selectedBriefingRequest,
    WxBriefTypeOfBrief selectedTypeOfBrief,
  ) async {
    String filename = "";
    if (selectedBriefingRequest == WxBriefBriefingRequest.AREA_REQUEST) {
      filename = "wxbrief_ab_ngbv2_options.csv";
    } else {
      filename = "wxbrief_ngbv2_options.csv";
    }
    return await getWxBriefingOptions(filename, selectedTypeOfBrief);
  }

  Future<List<BriefingOption>> getWxBriefNonNGBV2TailoringOptions(
    WxBriefBriefingRequest selectedBriefingRequest,
    WxBriefTypeOfBrief selectedTypeOfBrief,
  ) async {
    String filename = "";
    if (selectedBriefingRequest == WxBriefBriefingRequest.AREA_REQUEST) {
      filename = "wxbrief_ab_non_ngbv2_options.csv";
    } else {
      filename = "wxbrief_non_ngbv2_options.csv";
    }
    return await getWxBriefingOptions(filename, selectedTypeOfBrief);
  }

  Future<List<BriefingOption>> getWxBriefingOptions(
    String optionsFileName,
    WxBriefTypeOfBrief selectedTypeOfBrief,
  ) async {
    final briefingOptions = <BriefingOption>[];
    String optionsString = await rootBundle.loadString(
      'assets/csv/' + optionsFileName,
    );
    final rowsAsListOfValues = csv.decode(optionsString);
    for (int i = 0; i < rowsAsListOfValues.length; ++i) {
      if (i > 0) {
        final briefingOption =
            await BriefingOption.createBriefingOptionFromCSVDetail(
              rowsAsListOfValues[i],
              selectedTypeOfBrief,
            );
        if (briefingOption != null) {
          briefingOptions.add(briefingOption);
        }
      }
    }
    debugPrint(" Number of product/options codes  ${briefingOptions.length}");
    return briefingOptions;
  }

  Future<One800WxBrief> submitWxBriefBriefingRequest(
    String parms,
    WxBriefBriefingRequest selectedBriefingRequest,
  ) async {
    if (_one800WxBriefClient == null) {
      _one800WxBriefClient = One800WxBriefClient(_dio);
    }
    final authorization = _getWxBriefAuthorization();
    if (selectedBriefingRequest == WxBriefBriefingRequest.AREA_REQUEST) {
      return await _one800WxBriefClient!.getAreaBriefing(authorization, parms);
    } else {
      return await _one800WxBriefClient!.getRouteBriefing(authorization, parms);
    }
  }

  // Currently used to write WxBrief PDF
  Future<String?> writeWxBriefToDirectory(
    String fileName,
    Uint8List bytes,
  ) async {
    String? filename = await FileSaver.instance.saveToDownloads(
      name: fileName,
      bytes: bytes,
      // or file / filePath / link
      fileExtension: "pdf",
      mimeType: MimeType.pdf,
      subfolder: "SoaringForecast", // optional: Download/My App/report.pdf
    );
    if (filename != null && !kIsWasm) {
      if (Platform.isAndroid) {
        return await getFileNameFromContentUri(filename, true);
      } else {
        return filename;
      }
    }
  }

  // ----- Shared preferences --------------------------
  // Make sure keys are unique among calling routines!

  Future<void> ensureSharedPreferences() async {
    if (sharedPreferences == null) {
      sharedPreferences = await SharedPreferences.getInstance();
    }
  }

  Future<bool> saveGenericString({
    required String key,
    required String value,
  }) async {
    await ensureSharedPreferences();
    return await sharedPreferences!.setString(key, value);
  }

  Future<String> getGenericString({
    required String key,
    required String defaultValue,
  }) async {
    await ensureSharedPreferences();
    return await sharedPreferences!.getString(key) ?? defaultValue;
  }

  Future<bool> _deleteGenericString({required String key}) async {
    await ensureSharedPreferences();
    return await sharedPreferences!.remove(key);
  }

  Future<bool> saveGenericInt({required String key, required int value}) async {
    await ensureSharedPreferences();
    return await sharedPreferences!.setInt(key, value);
  }

  Future<int> getGenericInt({
    required String key,
    required int defaultValue,
  }) async {
    await ensureSharedPreferences();
    return await sharedPreferences!.getInt(key) ?? defaultValue;
  }

  Future<bool> saveGenericDouble({
    required String key,
    required double value,
  }) async {
    await ensureSharedPreferences();
    return await sharedPreferences!.setDouble(key, value);
  }

  Future<double> getGenericDouble({
    required String key,
    required double defaultValue,
  }) async {
    await ensureSharedPreferences();
    return await sharedPreferences!.getDouble(key) ?? defaultValue;
  }

  Future<bool> saveGenericBool({
    required String key,
    required bool value,
  }) async {
    await ensureSharedPreferences();
    return await sharedPreferences!.setBool(key, value);
  }

  Future<bool> getGenericBool({
    required String key,
    required bool defaultValue,
  }) async {
    await ensureSharedPreferences();
    final value = await sharedPreferences!.getBool(key);
    //debugPrint("getGenericBool  key: $key   value: $value");
    return value ?? defaultValue;
  }

  // ----- File access -----------------------------------------------

  Future<Directory?> getPublicDownloadsDir() async {
    if (kIsWasm) return null;
    // Returns the standard Android Downloads folder
    if (Platform.isAndroid) {
      return await getDownloadsDirectory();
    } else if (Platform.isIOS) {
      // 1. Get the path to the app's iOS Documents directory
      final directory = await getApplicationDocumentsDirectory();
      print('DOCUMENTS PATH: ${directory.path}');
      return directory;
    } else //
      return await getDownloadsDirectory();
  }

  Future<List<Group>> getSettingOptionsFromAssets() async {
    if (_settingGroups.isEmpty) {
      final jsonString = await DefaultAssetBundle.of(
        _context!,
      ).loadString('assets/json/settings.json');
      final settings = settingsFromJson(jsonString);
      // loop through the settings to assign the saved value (or default)
      Future.forEach(settings, (group) async {
        Future.forEach(group.options!, (option) async {
          if (option.dataType == "bool") {
            bool savedValue = await getGenericBool(
              key: option.key,
              defaultValue: option.optionDefault,
            );
            option.savedValue = savedValue;
          }
          if (option.dataType == "String") {
            String savedValue = await getGenericString(
              key: option.key,
              defaultValue: option.optionDefault,
            );
            option.savedValue = savedValue;
          }
        });
      });
      _settingGroups.addAll(settings);
    }
    return _settingGroups;
  }

  void storeLocalForecastFavorite(
    LocalForecastFavorite localForecastFavorite,
  ) async {
    await saveGenericString(
      key: _LOCAL_FORECAST_FAVORITE,
      value: jsonEncode(localForecastFavorite.toJson()),
    );
  }

  Future<LocalForecastFavorite?> getLocateForecastFavorite() async {
    String favoriteString = await getGenericString(
      key: _LOCAL_FORECAST_FAVORITE,
      defaultValue: "",
    );
    if (favoriteString.isEmpty) {
      return null;
    } else {
      return LocalForecastFavorite.fromJson(jsonDecode(favoriteString));
    }
  }

  Future<List<Glider>?> getFullListOfGliders() async {
    // await _loadFullListOfGliders();
    await _downloadListOfGliderPolars();
    return _fullGliderList?.gliders;
  }

  Future<void> _downloadListOfGliderPolars() async {
    if (_fullGliderList == null ||
        _fullGliderList!.gliders == null ||
        _fullGliderList!.gliders!.length == 0) {
      var stringJson = await _raspOptionsClient.getGliderPolars();
      if (stringJson != null) {
        _fullGliderList = Gliders.fromJson(jsonDecode(stringJson));
      } else {
        _fullGliderList = Gliders(gliders: []);
      }
    }
  }

  Future<void> _loadCustomGliders() async {
    if (_customGliders == null) {
      final json = await getGenericString(key: _MY_GLIDERS, defaultValue: "");
      if (json.isNotEmpty) {
        //Gliders gliders = Gliders.glidersFromJson(json);
        _customGliders = Gliders.glidersFromJsonString(json);
      } else {
        _customGliders = Gliders();
      }
    }
  }

  Future<Gliders> getCustomGliders() async {
    await _loadCustomGliders();
    return _customGliders!;
  }

  Future<void> saveLastSelectedGliderName(String gliderName) async {
    await saveGenericString(key: _SELECTED_GLIDER, value: gliderName);
  }

  Future<String> getLastSelectedGliderName() async {
    return await getGenericString(key: _SELECTED_GLIDER, defaultValue: "");
  }

  Future<void> saveCustomPolar(Glider customPolar) async {
    await getCustomGliders();
    if (_customGliders!.gliders != null) {
      // remove old entry if there was one
      _customGliders!.gliders?.removeWhere(
        (savedGlider) => savedGlider.glider == customPolar.glider,
      );
      // and add updated glider to list
      _customGliders!.gliders!.add(customPolar);
    } else {
      // no custom polars at all create list
      _customGliders!.gliders = <Glider>[customPolar];
    }
    await saveGenericString(
      key: _MY_GLIDERS,
      value: Gliders.glidersToJsonString(_customGliders!),
    );
  }

  Future<Glider?> getCustomGliderPolar(String gliderName) async {
    await _loadCustomGliders();
    if (_customGliders!.gliders != null) {
      return _customGliders!.gliders?.firstWhereOrNull(
        (polar) => polar.glider == gliderName,
      );
    }
    return null;
  }

  Future<({Glider? defaultGlider, Glider? customGlider})>
  getDefaultAndCustomGliderDetails(String gliderName) async {
    // if master list not loaded yet load it
    await _downloadListOfGliderPolars();
    await _loadCustomGliders();
    Glider? defaultGlider = _fullGliderList!.gliders?.firstWhereOrNull(
      (polar) => polar.glider == gliderName,
    );
    Glider? customGlider = _customGliders!.gliders?.firstWhereOrNull(
      (polar) => polar.glider == gliderName,
    );
    return (
      defaultGlider: defaultGlider,
      customGlider: customGlider ?? defaultGlider?.copyWith(),
    );
  }

  /// Polars saved by user, likely customized
  Future<Gliders?> getSavedPolarList() async {
    // See if in repository first, if not get from full list
    String jsonString = await getGenericString(
      key: _MY_GLIDERS,
      defaultValue: "",
    );
    if (jsonString.isNotEmpty) {
      final polars = Gliders.glidersFromJsonString(jsonString);
      return polars;
    }
    return Gliders();
  }

  Future<DisplayUnits> getPolarDisplayUnits() async {
    String displayUnit = await getGenericString(
      key: _DISPLAY_UNITS,
      defaultValue: DisplayUnits.Imperial_kts.toString(),
    );
    return _convertDisplayUnitsStringToEnum(displayUnit);
  }

  DisplayUnits _convertDisplayUnitsStringToEnum(String displayUnits) {
    return DisplayUnits.values.firstWhereOrNull(
          (e) => e.toString() == displayUnits,
        ) ??
        DisplayUnits.Imperial_kts;
  }

  Future<DisplayUnits> savePolarDisplayUnits(DisplayUnits displayUnits) async {
    await saveGenericString(
      key: _DISPLAY_UNITS,
      value: displayUnits.toString(),
    );
    return _convertDisplayUnitsStringToEnum(displayUnits.toString());
  }

  Future<bool> getDisplayExperimentalEstimatedTaskAlertFlag() async {
    return await getGenericBool(
      key: _EXPERIMENTAL_ESTIMATED_FLIGHT_FLAG,
      defaultValue: true,
    );
  }

  Future<void> saveDisplayExperimentalEstimatedTaskFlag(bool flag) async {
    await saveGenericBool(
      key: _EXPERIMENTAL_ESTIMATED_FLIGHT_FLAG,
      value: flag,
    );
  }

  Future<bool> getDisplayXCSoarValues() async {
    return await getGenericBool(
      key: _DISPLAY_XCSOAR_VALUES,
      defaultValue: false,
    );
  }

  Future<bool> saveDisplayXCSoarValues(bool display) async {
    return await saveGenericBool(key: _DISPLAY_XCSOAR_VALUES, value: display);
  }

  Future<bool> getDoNotShowPolarHelp() async {
    return await getGenericBool(key: _SHOW_POLAR_HELP, defaultValue: false);
  }

  Future<bool> saveDoNotShowPolarHelp(bool display) async {
    return await saveGenericBool(key: _SHOW_POLAR_HELP, value: display);
  }

  Future<bool> getDisplayEstimatedFlightButton() async {
    return await getGenericBool(
      key: _SHOW_ESTIMATED_FLIGHT_BUTTON,
      defaultValue: true,
    );
  }

  Future<bool> getShowEstimatedFlightExperimentalText() async {
    return await getGenericBool(
      key: _SHOW_ESTIMATED_FLIGHT_EXPERIMENTAL_TEXT,
      defaultValue: true,
    );
  }

  Future<bool> saveShowEstimatedFlightExperimentalText(bool show) async {
    return await saveGenericBool(
      key: _SHOW_ESTIMATED_FLIGHT_EXPERIMENTAL_TEXT,
      value: show,
    );
  }
}
