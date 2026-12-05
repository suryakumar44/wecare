import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:wecare/domain/models/wecare_models.dart';

/// Location coordinates and source metadata returned before fetching weather.
class ResolvedCoordinates {
  const ResolvedCoordinates({
    required this.latitude,
    required this.longitude,
    required this.isDeviceGps,
    this.fallbackReason,
  });

  final double latitude;
  final double longitude;
  final bool isDeviceGps;
  final String? fallbackReason;
}

/// Detects the device's current GPS coordinates and fetches live weather
/// from Open-Meteo plus human-readable locality names, with elder-friendly advice.
class WeatherService {
  WeatherService({
    http.Client? httpClient,
    this.enablePlatformLocation = true,
    this.locationResolverOverride,
  }) : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;
  final bool enablePlatformLocation;
  final Future<ResolvedCoordinates> Function()? locationResolverOverride;

  /// Default fallback coordinates (Bengaluru / Ward 12) when GPS is unavailable.
  static const double defaultLatitude = 12.9716;
  static const double defaultLongitude = 77.5946;

  Future<ResolvedCoordinates> detectDeviceLocation({
    bool requestPermissionIfNeeded = true,
  }) async {
    if (locationResolverOverride != null) {
      return locationResolverOverride!();
    }
    if (!enablePlatformLocation) {
      return const ResolvedCoordinates(
        latitude: defaultLatitude,
        longitude: defaultLongitude,
        isDeviceGps: false,
        fallbackReason: 'Device GPS disabled in test mode.',
      );
    }

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const ResolvedCoordinates(
          latitude: defaultLatitude,
          longitude: defaultLongitude,
          isDeviceGps: false,
          fallbackReason:
              'Location service (GPS) is turned off on this device.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied &&
          requestPermissionIfNeeded) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return const ResolvedCoordinates(
          latitude: defaultLatitude,
          longitude: defaultLongitude,
          isDeviceGps: false,
          fallbackReason:
              'Location permission not granted; showing Ward 12 area weather.',
        );
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 8),
          ),
        );
      } catch (_) {
        position = await Geolocator.getLastKnownPosition();
      }

      if (position == null) {
        return const ResolvedCoordinates(
          latitude: defaultLatitude,
          longitude: defaultLongitude,
          isDeviceGps: false,
          fallbackReason: 'Could not get a GPS fix yet; using Ward 12 area.',
        );
      }

      return ResolvedCoordinates(
        latitude: position.latitude,
        longitude: position.longitude,
        isDeviceGps: true,
      );
    } catch (_) {
      return const ResolvedCoordinates(
        latitude: defaultLatitude,
        longitude: defaultLongitude,
        isDeviceGps: false,
        fallbackReason: 'Location plugin unavailable; using Ward 12 area.',
      );
    }
  }

  /// Fetches live weather for the current device location.
  Future<({WeatherReport? report, String? note})> fetchCurrentWeather({
    bool requestPermissionIfNeeded = true,
  }) async {
    final coords = await detectDeviceLocation(
      requestPermissionIfNeeded: requestPermissionIfNeeded,
    );

    final localityFuture = _resolveLocalityName(
      coords.latitude,
      coords.longitude,
      fallbackName: coords.isDeviceGps ? 'Your Current Area' : 'Ward 12 Area',
    );

    final forecastUri = Uri.https(
      'api.open-meteo.com',
      '/v1/forecast',
      <String, String>{
        'latitude': coords.latitude.toStringAsFixed(4),
        'longitude': coords.longitude.toStringAsFixed(4),
        'current':
            'temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m',
        'daily':
            'temperature_2m_max,temperature_2m_min,precipitation_probability_max',
        'timezone': 'auto',
        'forecast_days': '1',
      },
    );

    try {
      final response = await _httpClient
          .get(forecastUri)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        return (
          report: null,
          note: 'Weather service returned HTTP ${response.statusCode}.',
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final current = data['current'] as Map<String, dynamic>? ?? const {};
      final daily = data['daily'] as Map<String, dynamic>? ?? const {};

      final tempC = (current['temperature_2m'] as num?)?.toDouble() ?? 26.0;
      final feelsLikeC =
          (current['apparent_temperature'] as num?)?.toDouble() ?? tempC;
      final humidity =
          (current['relative_humidity_2m'] as num?)?.toInt() ?? 55;
      final windKmh = (current['wind_speed_10m'] as num?)?.toDouble() ?? 8.0;
      final weatherCode = (current['weather_code'] as num?)?.toInt() ?? 0;
      final isDay = ((current['is_day'] as num?)?.toInt() ?? 1) == 1;

      final maxList = daily['temperature_2m_max'] as List<dynamic>?;
      final minList = daily['temperature_2m_min'] as List<dynamic>?;
      final rainList = daily['precipitation_probability_max'] as List<dynamic>?;

      final tempMax =
          (maxList != null && maxList.isNotEmpty)
              ? (maxList.first as num?)?.toDouble()
              : null;
      final tempMin =
          (minList != null && minList.isNotEmpty)
              ? (minList.first as num?)?.toDouble()
              : null;
      final rainChance =
          (rainList != null && rainList.isNotEmpty)
              ? (rainList.first as num?)?.toInt()
              : null;

      final condition = describeWmoCode(weatherCode);
      final locationName = await localityFuture;
      final advice = buildSeniorWeatherAdvice(
        temperatureC: tempC,
        feelsLikeC: feelsLikeC,
        humidityPercent: humidity,
        windSpeedKmh: windKmh,
        weatherCode: weatherCode,
        rainChancePercent: rainChance,
      );

      final report = WeatherReport(
        latitude: coords.latitude,
        longitude: coords.longitude,
        locationLabel: locationName,
        temperatureC: tempC,
        feelsLikeC: feelsLikeC,
        humidityPercent: humidity,
        windSpeedKmh: windKmh,
        weatherCode: weatherCode,
        conditionLabel: condition,
        seniorAdvice: advice,
        isDay: isDay,
        fetchedAt: DateTime.now(),
        tempMinC: tempMin,
        tempMaxC: tempMax,
        rainChancePercent: rainChance,
        isDeviceGpsLocation: coords.isDeviceGps,
      );

      return (report: report, note: coords.fallbackReason);
    } catch (e) {
      return (
        report: null,
        note: 'Could not reach live weather service ($e).',
      );
    }
  }

  Future<String> _resolveLocalityName(
    double lat,
    double lon, {
    required String fallbackName,
  }) async {
    try {
      final geoUri = Uri.https(
        'api.bigdatacloud.net',
        '/data/reverse-geocode-client',
        <String, String>{
          'latitude': lat.toStringAsFixed(4),
          'longitude': lon.toStringAsFixed(4),
          'localityLanguage': 'en',
        },
      );
      final res =
          await _httpClient.get(geoUri).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final locality = (json['locality'] as String? ?? '').trim();
        final city = (json['city'] as String? ?? '').trim();
        final region =
            (json['principalSubdivision'] as String? ?? '').trim();

        final parts = <String>[
          if (locality.isNotEmpty) locality,
          if (city.isNotEmpty && city.toLowerCase() != locality.toLowerCase())
            city,
          if (locality.isEmpty && city.isEmpty && region.isNotEmpty) region,
        ];
        if (parts.isNotEmpty) {
          return parts.join(', ');
        }
      }
    } catch (_) {}
    return fallbackName;
  }

  /// Maps WMO weather codes (0-99) to plain, clear elderly-friendly descriptions.
  static String describeWmoCode(int code) {
    if (code == 0) return 'Clear sky';
    if (code == 1 || code == 2) return 'Partly cloudy';
    if (code == 3) return 'Overcast clouds';
    if (code == 45 || code == 48) return 'Foggy or misty';
    if (code >= 51 && code <= 57) return 'Light drizzle';
    if (code >= 61 && code <= 67) return 'Rainy';
    if (code >= 71 && code <= 77) return 'Snowy / cold';
    if (code >= 80 && code <= 82) return 'Rain showers';
    if (code >= 95) return 'Thunderstorm';
    return 'Mild weather';
  }

  /// Generates practical health, hydration, clothing & walking advice for seniors.
  static String buildSeniorWeatherAdvice({
    required double temperatureC,
    required double feelsLikeC,
    required int humidityPercent,
    required double windSpeedKmh,
    required int weatherCode,
    int? rainChancePercent,
  }) {
    final isStorm = weatherCode >= 95;
    final isRain =
        (weatherCode >= 51 && weatherCode <= 67) ||
        (weatherCode >= 80 && weatherCode <= 82) ||
        (rainChancePercent != null && rainChancePercent >= 50);

    if (isStorm) {
      return 'Thunderstorms expected — stay safely indoors, unplug sensitive electronics if needed, and wait for calmer weather before stepping out.';
    }
    if (isRain) {
      return 'Rain or damp paths likely — carry an umbrella, wear non-slip footwear, and avoid rushing outside.';
    }
    if (feelsLikeC >= 34 || temperatureC >= 33) {
      return 'Very warm outside (${feelsLikeC.round()}°C feels-like) — stay indoors during peak afternoon, drink plenty of water, and wear light cotton clothes.';
    }
    if (temperatureC <= 16) {
      return 'Cool weather (${temperatureC.round()}°C) — wear a warm sweater or shawl when going out and keep knees/ears covered in the breeze.';
    }
    if (weatherCode == 45 || weatherCode == 48) {
      return 'Misty or low visibility outside — take extra care on steps and wait for clearer daylight before a walk.';
    }
    if (windSpeedKmh >= 28) {
      return 'Breezy outdoors — hold railings on stairs and wear a light outer layer if walking outside.';
    }
    if (humidityPercent >= 80) {
      return 'Humid weather today — keep a water bottle nearby and choose shaded, relaxed walks.';
    }
    return 'Comfortable weather for a gentle walk and fresh air — carry water and wear comfortable walking shoes.';
  }

  /// Builds a concise, natural spoken/chat assessment for Jose to read or explain.
  static String formatJoseAssessment(WeatherReport report) {
    final range =
        (report.tempMinC != null && report.tempMaxC != null)
            ? ' Today\'s range is ${report.tempMinC!.round()}°C to ${report.tempMaxC!.round()}°C.'
            : '';
    final rainNote =
        report.rainChancePercent != null
            ? ' Chance of rain: ${report.rainChancePercent}%.'
            : '';
    return 'In ${report.locationLabel}, it is currently ${report.temperatureRounded} (${report.conditionLabel}, feels like ${report.feelsLikeC.round()}°C) with ${report.humidityPercent}% humidity and ${report.windSpeedKmh.round()} km/h wind.$range$rainNote ${report.seniorAdvice}';
  }
}
