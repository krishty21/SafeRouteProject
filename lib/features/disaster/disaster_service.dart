// lib/features/disaster/disaster_service.dart
//
// Fetches active global disaster alerts from the GDACS RSS feed:
//   https://www.gdacs.org/xml/rss.xml
//
// ✅ ZERO API keys required — GDACS is a public UN/EU system.
//
// Strategy:
//   1. Fetch & parse the GDACS RSS XML feed.
//   2. Keep only items where:
//       • <gdacs:iscurrent> == true
//       • <gdacs:alertlevel> == "Red" or "Orange"
//   3. For each candidate, compute the great-circle distance from the user
//      to the disaster's <geo:lat>/<geo:long> coordinates.
//   4. If any disaster is within [kAlertRadiusKm] km (default 500 km),
//      broadcast it via alertStream and fire a local notification.
//
// This file is the ONLY file changed from the original plan.
// disaster_model.dart, notification_service.dart, and home_screen.dart are
// untouched — the public API (checkAndNotify / alertStream) is identical.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../../core/services/notification_service.dart';
import '../../core/services/background_service_manager.dart' show kContactsPrefKey;
import '../emergency/emergency_alert_service.dart';
import 'disaster_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---------------------------------------------------------------------------
// Configuration
// ---------------------------------------------------------------------------

/// GDACS public RSS feed — no authentication, no API key.
const String _kGdacsRssUrl = 'https://www.gdacs.org/xml/rss.xml';

/// Only alert events with these levels trigger notifications.
const List<String> _kActiveAlertLevels = ['Red', 'Orange'];

/// Maximum distance (km) from the user's location to treat as "nearby".
const double kAlertRadiusKm = 500.0;

/// Set to true to inject a synthetic alert for UI testing.
const bool kDisasterTestMode = false;

// ---------------------------------------------------------------------------
// DisasterService
// ---------------------------------------------------------------------------

class DisasterService {
  DisasterService({http.Client? client}) : _client = client ?? http.Client();

  static final DisasterService instance = DisasterService();

  final http.Client _client;

  DateTime? _lastNotificationTime;

  final _alertController = StreamController<DisasterAlert?>.broadcast();

  /// Stream that home_screen listens to for live updates.
  Stream<DisasterAlert?> get alertStream => _alertController.stream;

  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  /// Checks GDACS for active Red/Orange alerts near [location].
  /// Fires a notification and broadcasts via [alertStream] if one is found.
  Future<DisasterAlert?> checkAndNotify({required LatLng location}) async {
    if (kDisasterTestMode) {
      testAlert(location);
      return null;
    }

    try {
      final alert = await _fetchNearestAlert(location);
      if (alert != null) {
        await _broadcastAndNotify(alert);
        return alert;
      } else {
        _alertController.add(null); // clear any previous alert in the UI
        return null;
      }
    } catch (e) {
      debugPrint('[DisasterService] GDACS fetch error: $e');
      return null;
    }
  }

  /// Triggers a synthetic disaster alert for UI testing
  Future<void> testAlert(LatLng location) async {
    // Reset rate-limit tracker for testing
    _lastNotificationTime = null;
    final fake = DisasterAlert(
      eventName: '⚠️ TEST: Cyclone Warning',
      description: 'This is a test warning simulated from the UI button.',
      start: DateTime.now().subtract(const Duration(minutes: 10)),
      end: DateTime.now().add(const Duration(hours: 3)),
      epicenter: location,
    );
    await _broadcastAndNotify(fake);
  }

  /// Static entry point called by the workmanager background isolate.
  /// Creates its own http client (isolate boundary — no shared state).
  static Future<void> runBackgroundCheck(LatLng location) async {
    final service = DisasterService();
    await service.checkAndNotify(location: location);
  }

  void dispose() {
    _alertController.close();
  }

  // -------------------------------------------------------------------------
  // Private: GDACS RSS parsing
  // -------------------------------------------------------------------------

  Future<DisasterAlert?> _fetchNearestAlert(LatLng userLocation) async {
    final uri = Uri.parse(_kGdacsRssUrl);
    final response = await _client
        .get(
          uri,
          headers: {'Accept': 'application/rss+xml, application/xml, text/xml'},
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      debugPrint('[DisasterService] HTTP ${response.statusCode} from GDACS.');
      return null;
    }

    final document = XmlDocument.parse(response.body);
    final items = document.findAllElements('item');

    DisasterAlert? nearest;
    double nearestKm = double.infinity;

    for (final item in items) {
      // ── 1. Check if current and has a severe alert level ──
      final isCurrent = item
          .findElements('iscurrent', namespace: 'http://www.gdacs.org')
          .firstOrNull
          ?.innerText
          .trim()
          .toLowerCase();
      if (isCurrent != 'true') continue;

      final alertLevel = item
          .findElements('alertlevel', namespace: 'http://www.gdacs.org')
          .firstOrNull
          ?.innerText
          .trim();
      if (alertLevel == null || !_kActiveAlertLevels.contains(alertLevel)) {
        continue;
      }

      // ── 2. Parse coordinates ──
      final latStr = item
          .findAllElements(
            'lat',
            namespace: 'http://www.w3.org/2003/01/geo/wgs84_pos#',
          )
          .firstOrNull
          ?.innerText
          .trim();
      final lonStr = item
          .findAllElements(
            'long',
            namespace: 'http://www.w3.org/2003/01/geo/wgs84_pos#',
          )
          .firstOrNull
          ?.innerText
          .trim();

      final lat = double.tryParse(latStr ?? '');
      final lon = double.tryParse(lonStr ?? '');
      if (lat == null || lon == null) continue;

      // ── 3. Distance filter ──
      final km = _haversineKm(userLocation, LatLng(lat, lon));
      if (km > kAlertRadiusKm) continue;

      // ── 4. Parse event metadata ──
      final eventName =
          item
              .findElements('eventname', namespace: 'http://www.gdacs.org')
              .firstOrNull
              ?.innerText
              .trim() ??
          'Unknown Event';

      final eventType = _parseEventType(
        item
            .findElements('eventtype', namespace: 'http://www.gdacs.org')
            .firstOrNull
            ?.innerText
            .trim(),
      );

      final description =
          item.findElements('description').firstOrNull?.innerText.trim() ?? '';

      final fromDate = _parseGdacsDate(
        item
            .findElements('fromdate', namespace: 'http://www.gdacs.org')
            .firstOrNull
            ?.innerText
            .trim(),
      );

      final toDate = _parseGdacsDate(
        item
            .findElements('todate', namespace: 'http://www.gdacs.org')
            .firstOrNull
            ?.innerText
            .trim(),
      );

      final alert = DisasterAlert(
        eventName: '$alertLevel Alert: $eventType $eventName',
        description: description,
        start: fromDate ?? DateTime.now(),
        end: toDate ?? DateTime.now().add(const Duration(days: 1)),
        epicenter: LatLng(lat, lon),
      );

      // Keep the closest active disaster
      if (km < nearestKm) {
        nearestKm = km;
        nearest = alert;
      }
    }

    if (nearest != null) {
      debugPrint(
        '[DisasterService] Nearest active alert: ${nearest.eventName} '
        '(${nearestKm.toStringAsFixed(0)} km away).',
      );
    }

    return nearest;
  }

  // -------------------------------------------------------------------------
  // Private: helpers
  // -------------------------------------------------------------------------

  /// Haversine formula — returns distance in kilometres.
  double _haversineKm(LatLng a, LatLng b) {
    const r = 6371.0; // Earth radius in km
    final dLat = _toRad(b.latitude - a.latitude);
    final dLon = _toRad(b.longitude - a.longitude);
    final sinDLat = math.sin(dLat / 2);
    final sinDLon = math.sin(dLon / 2);
    final h =
        sinDLat * sinDLat +
        math.cos(_toRad(a.latitude)) *
            math.cos(_toRad(b.latitude)) *
            sinDLon *
            sinDLon;
    return 2 * r * math.asin(math.sqrt(h));
  }

  double _toRad(double deg) => deg * (math.pi / 180.0);

  /// Maps GDACS event type codes to human-readable names.
  String _parseEventType(String? code) {
    switch (code?.toUpperCase()) {
      case 'TC':
        return 'Tropical Cyclone';
      case 'EQ':
        return 'Earthquake';
      case 'FL':
        return 'Flood';
      case 'DR':
        return 'Drought';
      case 'VO':
        return 'Volcano';
      case 'WF':
        return 'Wildfire';
      case 'TS':
        return 'Tsunami';
      default:
        return code ?? 'Disaster';
    }
  }

  /// Parses a GDACS date string like "Fri, 06 Mar 2026 00:00:00 GMT".
  DateTime? _parseGdacsDate(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return HttpDate.parse(raw);
    } catch (_) {
      return null;
    }
  }

  // -------------------------------------------------------------------------
  // Notification + stream broadcast
  // -------------------------------------------------------------------------

  Future<void> _broadcastAndNotify(DisasterAlert alert) async {
    _alertController.add(alert);

    // Rate-limit to once per 60 minutes
    final now = DateTime.now();
    if (_lastNotificationTime != null &&
        now.difference(_lastNotificationTime!).inMinutes < 60) {
      return;
    }
    _lastNotificationTime = now;

    final body = alert.description.isNotEmpty
        ? alert.description.substring(0, alert.description.length.clamp(0, 200))
        : 'An active disaster event is detected near your location.';

    // 1. Show local notification
    await NotificationService.instance.showDisasterAlert(
      title: '⚠️ ${alert.eventName}',
      body: body,
    );

    // 2. Fire immediate automated SMS (NO UI, NO confirmation)
    try {
      final prefs = await SharedPreferences.getInstance();
      final contacts = prefs.getStringList(kContactsPrefKey) ?? [];
      
      if (contacts.isNotEmpty) {
        final alertService = EmergencyAlertService();
        await alertService.triggerDisasterAlert(
          contacts: contacts,
          disasterType: 'Natural Disaster',
          eventName: alert.eventName,
        );
        debugPrint('[DisasterService] Auto-SMS sent to ${contacts.length} contacts.');
      }
    } catch (e) {
      debugPrint('[DisasterService] Failed to send auto-SMS: $e');
    }
  }
}

// ---------------------------------------------------------------------------
// Minimal HTTP-date parser (avoids importing intl just for this)
// ---------------------------------------------------------------------------

class HttpDate {
  /// Parses RFC-822 date strings produced by GDACS, e.g.:
  ///   "Fri, 06 Mar 2026 02:06:11 GMT"
  static DateTime parse(String raw) {
    final months = {
      'Jan': 1,
      'Feb': 2,
      'Mar': 3,
      'Apr': 4,
      'May': 5,
      'Jun': 6,
      'Jul': 7,
      'Aug': 8,
      'Sep': 9,
      'Oct': 10,
      'Nov': 11,
      'Dec': 12,
    };

    // Strip leading weekday: "Fri, 06 Mar 2026 02:06:11 GMT"
    final clean = raw.replaceFirst(RegExp(r'^[A-Za-z]+,\s*'), '').trim();
    // clean = "06 Mar 2026 02:06:11 GMT"
    final parts = clean.split(RegExp(r'[\s:]'));
    // parts: [day, mon, year, hh, mm, ss, tz]
    if (parts.length < 6) throw FormatException('Cannot parse: $raw');
    final day = int.parse(parts[0]);
    final month = months[parts[1]] ?? 1;
    final year = int.parse(parts[2]);
    final hour = int.parse(parts[3]);
    final min = int.parse(parts[4]);
    final sec = int.parse(parts[5]);
    return DateTime.utc(year, month, day, hour, min, sec);
  }
}
