// lib/features/home/home_screen.dart
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/api_keys.dart';
import '../../core/theme/app_colors.dart';
import '../checkpoints/checkpoint_model.dart';
import '../checkpoints/checkpoint_service.dart';
import '../checkpoints/places_service.dart';
import '../disaster/disaster_model.dart';
import '../disaster/disaster_service.dart';
import '../environment/environment_data_service.dart';
import '../environment/environment_model.dart';
import '../journey/journey_model.dart';
import '../journey/journey_service.dart';
import 'directions_service.dart';
import 'safety_rating_screen.dart';
import 'safety_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with TickerProviderStateMixin {
  static const LatLng _defaultLocation = LatLng(17.3850, 78.4867);

  final Completer<GoogleMapController> _controller = Completer();
  final SafetyService _safetyService = SafetyService();
  final DirectionsService _directionsService = DirectionsService();
  final CheckpointService _checkpointService = CheckpointService();
  final JourneyService _journeyService = JourneyService();
  final EnvironmentDataService _envService = EnvironmentDataService();
  // FIX: Use the singleton so stream events aren't missed
  final DisasterService _disasterService = DisasterService.instance;
  final PlacesService _placesService = PlacesService();

  final Set<Polyline> _polylines = {};
  final Set<Marker> _checkpointMarkers = {};
  final Set<Circle> _disasterCircles = {};
  Marker? _currentMarker;
  Marker? _destinationMarker;

  StreamSubscription<List<Checkpoint>>? _checkpointSubscription;
  StreamSubscription<JourneySession?>? _journeySubscription;
  StreamSubscription<DisasterAlert?>? _disasterSubscription;
  Timer? _journeyMonitorTimer;

  LatLng? _currentLocation;
  LatLng? _destination;
  JourneySession? _activeJourney;
  DisasterAlert? _activeDisaster;
  EnvironmentData? _envData;
  String _checkpointFilter = 'all';
  String? _routeInfo;
  bool _showLegend = false;
  bool _isLoadingRoute = false;
  bool _isSavingCheckpoint = false;
  bool _checkpointLoadErrorShown = false;
  // Heat map: null = off, else the active OWM layer name
  String? _heatMapLayer;
  bool get _showHeatMap => _heatMapLayer != null;
  static const _owmLayers = ['wind_new', 'temp_new', 'precipitation_new'];
  static const _owmLayerLabels = ['Wind', 'Temp', 'Rain'];
  late AnimationController _fabAnim;

  Set<Marker> get _allMarkers => {
        ..._checkpointMarkers,
        if (_currentMarker != null) _currentMarker!,
        if (_destinationMarker != null) _destinationMarker!,
      };

  @override
  void initState() {
    super.initState();
    _fabAnim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 200));
    _getCurrentLocation();
    _subscribeToCheckpoints();
    _watchJourney();
    _subscribeToDisasterAlerts();
  }

  @override
  void dispose() {
    _fabAnim.dispose();
    _checkpointSubscription?.cancel();
    _journeySubscription?.cancel();
    _disasterSubscription?.cancel();
    _journeyMonitorTimer?.cancel();
    super.dispose();
  }

  // ── Location ──────────────────────────────────────────────────────────────

  Future<void> _getCurrentLocation() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever ||
        permission == LocationPermission.denied) {
      _snack('Location permission denied. Please enable it in Settings.');
      return;
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings:
            const LocationSettings(accuracy: LocationAccuracy.high),
      );
      final current = LatLng(position.latitude, position.longitude);
      if (!mounted) return;

      setState(() {
        _currentLocation = current;
        _currentMarker = Marker(
          markerId: const MarkerId('current_location'),
          position: current,
          icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueBlue),
          infoWindow: const InfoWindow(title: 'Your Location'),
        );
      });

      final mapController = await _controller.future;
      await mapController
          .animateCamera(CameraUpdate.newLatLngZoom(current, 14));

      // Kick off background data fetches
      final envData = await _envService.fetchForLocation(current);
      if (mounted && envData != null) {
        setState(() => _envData = envData);
      }
      await _disasterService.checkAndNotify(location: current);
    } catch (e) {
      _snack('Unable to fetch GPS location. Check permissions.');
    }
  }

  // ── Disaster ──────────────────────────────────────────────────────────────

  void _subscribeToDisasterAlerts() {
    _disasterSubscription =
        _disasterService.alertStream.listen((alert) {
      if (!mounted) return;
      setState(() {
        _activeDisaster = alert;
        _disasterCircles.clear();
        if (alert != null && alert.epicenter != null) {
          _disasterCircles.add(Circle(
            circleId: const CircleId('disaster_zone'),
            center: alert.epicenter!,
            radius: 500,
            fillColor: AppColors.error.withValues(alpha: 0.2),
            strokeColor: AppColors.error,
            strokeWidth: 2,
          ));
          _snack('⚠️ ${alert.eventName} detected nearby. Stay alert!');
          if (_destination != null && _polylines.isNotEmpty) {
            _fetchDirections();
          }
        }
      });
    });
  }

  // ── Directions ────────────────────────────────────────────────────────────

  Future<void> _fetchDirections() async {
    if (_currentLocation == null || _destination == null) {
      _snack('Set a destination after GPS is ready.');
      return;
    }

    setState(() {
      _isLoadingRoute = true;
      _routeInfo = null;
    });

    try {
      final routeResult = await _directionsService.getDirections(
        origin: _currentLocation!,
        destination: _destination!,
      );

      if (routeResult['success'] != true) {
        _snack(routeResult['error'] as String? ?? 'No route found.');
        setState(() => _isLoadingRoute = false);
        return;
      }

      final warning = routeResult['warning'] as String?;
      if (warning != null && warning.isNotEmpty) _snack(warning);

      final points = routeResult['points'] as List<LatLng>;
      final safetyData =
          await _safetyService.getRouteSafetyData(routePoints: points);

      String routeInfo =
          '${routeResult['distance']}  •  ${routeResult['duration']}';
      if (_envData != null && _envData!.aqiIndex >= 4) {
        routeInfo += '  ⚠️ ${_envData!.aqiLabel} AQI';
      }
      if (_activeDisaster != null) {
        routeInfo += '  🚨 Disaster Nearby';
      }

      // Build color-coded polyline segments that follow the EXACT road geometry.
      //
      // safetyData has ~20 sample points. The old code drew one 2-point segment
      // between each pair → straight lines between samples → cuts through fields.
      //
      // Fix: each segment gets ALL the original route coordinates that lie
      // between its two sample indices, so the line follows the road at any zoom.
      final sampleInterval =
          safetyData.length > 1 ? (points.length / safetyData.length).ceil() : 1;

      setState(() {
        _polylines.clear();
        _routeInfo = routeInfo;

        for (int i = 0; i < safetyData.length - 1; i++) {
          final cur = safetyData[i];
          final nxt = safetyData[i + 1];

          // Slice the original road-accurate coordinates for this segment.
          final startIdx = (i * sampleInterval).clamp(0, points.length - 1);
          final endIdx = ((i + 1) * sampleInterval).clamp(0, points.length - 1);
          final segmentPoints = startIdx < endIdx
              ? points.sublist(startIdx, endIdx + 1)
              : [cur['point'] as LatLng, nxt['point'] as LatLng];

          _polylines.add(Polyline(
            polylineId: PolylineId('seg_$i'),
            points: segmentPoints, // ← full curve, not just 2 endpoints
            color: cur['color'] as Color,
            width: 6,
            geodesic: false, // use screen-space interpolation, not great-circle
            onTap: () => _showSafetyDialog(
                cur['score'] as double, cur['color'] as Color),
          ));
        }
        _isLoadingRoute = false;
      });

      final bounds =
          routeResult['bounds'] as Map<String, dynamic>?;
      if (bounds != null) {
        final mapController = await _controller.future;
        await mapController.animateCamera(
          CameraUpdate.newLatLngBounds(
            LatLngBounds(
              southwest: bounds['southwest'] as LatLng,
              northeast: bounds['northeast'] as LatLng,
            ),
            80,
          ),
        );
      }
    } catch (e) {
      _snack('Direction fetch failed. Check network.');
      setState(() => _isLoadingRoute = false);
    }
  }

  void _onMapTap(LatLng position) {
    setState(() {
      _destination = position;
      _destinationMarker = Marker(
        markerId: const MarkerId('destination'),
        position: position,
        icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueRed),
        infoWindow: const InfoWindow(title: 'Destination'),
      );
    });
    _snack('Destination set. Tap "Directions" to route.');
  }

  void _clearRoute() {
    setState(() {
      _polylines.clear();
      _destination = null;
      _routeInfo = null;
      _destinationMarker = null;
    });
    _snack('Route cleared.');
  }

  // ── Checkpoints ───────────────────────────────────────────────────────────

  void _subscribeToCheckpoints() {
    _checkpointSubscription?.cancel();
    _checkpointSubscription = _checkpointService
        .streamVerifiedCheckpoints(
            type: _checkpointFilter == 'all' ? null : _checkpointFilter)
        .listen(
          (checkpoints) {
            if (!mounted) return;
            _checkpointLoadErrorShown = false;
            setState(() {
              _checkpointMarkers
                ..clear()
                ..addAll(checkpoints.map((cp) => Marker(
                      markerId: MarkerId('cp_${cp.id}'),
                      position: cp.location,
                      icon: BitmapDescriptor.defaultMarkerWithHue(
                          _checkpointHue(cp.type)),
                      infoWindow: InfoWindow(
                        title: cp.name,
                        snippet:
                            '${cp.type.toUpperCase()} • ${cp.verificationCount} verifications',
                      ),
                      onTap: () => _showCheckpointDetails(cp),
                    )));
            });
          },
          onError: (error) {
            if (!mounted || _checkpointLoadErrorShown) return;
            _checkpointLoadErrorShown = true;
            _snack('Unable to load checkpoints right now.');
          },
        );
  }

  double _checkpointHue(String type) {
    switch (type) {
      case 'police':
        return BitmapDescriptor.hueAzure;
      case 'hospital':
        return BitmapDescriptor.hueViolet;
      case 'pharmacy':
        return BitmapDescriptor.hueGreen;
      default:
        return BitmapDescriptor.hueOrange;
    }
  }

  Future<void> _showCheckpointDetails(Checkpoint cp) async {
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding:
            const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2))),
            ),
            const SizedBox(height: 16),
            Row(children: [
              _CheckpointTypeBadge(type: cp.type),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(cp.name,
                      style: Theme.of(ctx).textTheme.titleLarge)),
            ]),
            const SizedBox(height: 6),
            Text(
              '${cp.verificationCount} community verifications',
              style: Theme.of(ctx)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.success),
            ),
            if (cp.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(cp.description,
                  style: Theme.of(ctx).textTheme.bodyMedium),
            ],
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    try {
                      await _checkpointService.verifyCheckpoint(cp.id);
                      _snack('Verification submitted!');
                    } catch (_) {
                      _snack('Unable to verify checkpoint.');
                    }
                  },
                  icon: const Icon(Icons.verified_rounded, size: 18),
                  label: const Text('Verify'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    setState(() {
                      _destination = cp.location;
                      _destinationMarker = Marker(
                        markerId: const MarkerId('destination'),
                        position: cp.location,
                        icon: BitmapDescriptor.defaultMarkerWithHue(
                            BitmapDescriptor.hueRed),
                        infoWindow: InfoWindow(title: cp.name),
                      );
                    });
                    await _fetchDirections();
                  },
                  icon: const Icon(Icons.navigation_rounded, size: 18),
                  label: const Text('Navigate'),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Future<void> _addCheckpoint() async {
    final baseLocation = _destination ?? _currentLocation;
    if (baseLocation == null) {
      _snack('Wait for GPS or set a destination first.');
      return;
    }

    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String selectedType = 'police';
    XFile? imageFile;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) => Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                      child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                              color: AppColors.border,
                              borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(height: 16),
                  Text('Submit Safety Checkpoint',
                      style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 16),
                  TextField(
                    controller: nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Checkpoint Name *',
                      prefixIcon: Icon(Icons.place_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedType,
                    items: const [
                      DropdownMenuItem(
                          value: 'police',
                          child: Text('🚓  Police Station')),
                      DropdownMenuItem(
                          value: 'hospital',
                          child: Text('🏥  Hospital')),
                      DropdownMenuItem(
                          value: 'pharmacy',
                          child: Text('💊  24/7 Pharmacy')),
                      DropdownMenuItem(
                          value: 'safe_stop',
                          child: Text('🟢  Safe Stop')),
                    ],
                    onChanged: (v) {
                      if (v != null) setSheet(() => selectedType = v);
                    },
                    decoration:
                        const InputDecoration(labelText: 'Type *'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Description (optional)',
                      prefixIcon: Icon(Icons.notes_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await ImagePicker().pickImage(
                        source: kIsWeb
                            ? ImageSource.gallery
                            : ImageSource.camera,
                        imageQuality: 75,
                      );
                      if (picked != null) {
                        setSheet(() => imageFile = picked);
                      }
                    },
                    icon: const Icon(Icons.camera_alt_rounded, size: 18),
                    label: Text(imageFile == null
                        ? (kIsWeb ? 'Select Photo' : 'Capture Photo')
                        : '✓ Photo Selected'),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      icon: _isSavingCheckpoint
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white))
                          : const Icon(Icons.check_circle_rounded),
                      label: const Text('Submit Checkpoint'),
                      onPressed: _isSavingCheckpoint
                          ? null
                          : () async {
                              if (nameCtrl.text.trim().isEmpty) {
                                _snack('Checkpoint name is required.');
                                return;
                              }
                              setState(() => _isSavingCheckpoint = true);
                              try {
                                final result = await _checkpointService
                                    .submitCheckpoint(
                                  name: nameCtrl.text,
                                  type: selectedType,
                                  description: descCtrl.text,
                                  location: baseLocation,
                                  imageFile: imageFile,
                                );
                                if (!ctx.mounted) return;
                                Navigator.of(ctx).pop();
                                _snack(result.isDuplicate
                                    ? 'Similar checkpoint already exists nearby.'
                                    : 'Submitted! Visible after 3 community verifications.');
                              } catch (_) {
                                _snack(
                                    'Submission failed. Check Storage rules.');
                              } finally {
                                if (mounted) {
                                  setState(() => _isSavingCheckpoint = false);
                                }
                              }
                            },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    // Wait for the slide-down animation to finish before destroying controllers
    Future.delayed(const Duration(milliseconds: 500), () {
      nameCtrl.dispose();
      descCtrl.dispose();
    });
  }

  Future<void> _navigateToNearestCheckpoint() async {
    if (_currentLocation == null) {
      _snack('Waiting for GPS lock...');
      return;
    }

    final firestoreResult = await _checkpointService.findNearestCheckpoint(
      from: _currentLocation!,
      type: _checkpointFilter == 'all' ? null : _checkpointFilter,
    );

    LatLng? destLoc;
    String? destName;
    bool usedPlaces = false;

    if (firestoreResult != null) {
      final dist = Geolocator.distanceBetween(
        _currentLocation!.latitude,
        _currentLocation!.longitude,
        firestoreResult.location.latitude,
        firestoreResult.location.longitude,
      );
      if (dist <= 2000) {
        destLoc = firestoreResult.location;
        destName = firestoreResult.name;
      }
    }

    if (destLoc == null &&
        _checkpointFilter != 'all' &&
        _checkpointFilter != 'safe_stop') {
      _snack('Searching Google Places for nearest $_checkpointFilter...');
      final pr = await _placesService.findNearestPlace(
          origin: _currentLocation!, placeType: _checkpointFilter);
      if (pr != null) {
        destLoc = pr.location;
        destName = '${pr.name} (via Google Places)';
        usedPlaces = true;
      }
    }

    if (destLoc == null) {
      _snack(
          'No nearby ${_checkpointFilter == 'all' ? 'checkpoints' : _checkpointFilter} found.');
      return;
    }

    setState(() {
      _destination = destLoc;
      _destinationMarker = Marker(
        markerId: const MarkerId('destination'),
        position: destLoc!,
        icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueRed),
        infoWindow: InfoWindow(title: destName ?? 'Checkpoint'),
      );
    });

    if (usedPlaces) _snack('Navigating to $destName');
    await _fetchDirections();
  }

  // ── Journey ───────────────────────────────────────────────────────────────

  void _watchJourney() {
    _journeySubscription =
        _journeyService.watchActiveJourney().listen((journey) {
      if (!mounted) return;
      setState(() => _activeJourney = journey);
      _journeyMonitorTimer?.cancel();
      if (journey != null) {
        _journeyMonitorTimer =
            Timer.periodic(const Duration(minutes: 1), (_) async {
          await _journeyService.checkAndTriggerOverdueAlert(journey);
        });
      }
    });
  }

  Future<void> _startJourney() async {
    if (_currentLocation == null || _destination == null) {
      _snack('Set a destination before starting a journey.');
      return;
    }

    final etaCtrl = TextEditingController(text: '30');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Start Journey Tracking'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
                'Your emergency contacts will be alerted if you don\'t arrive on time.'),
            const SizedBox(height: 16),
            TextField(
              controller: etaCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Expected travel time (minutes)',
                prefixIcon: Icon(Icons.timer_outlined),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Start Journey')),
        ],
      ),
    );

    final eta = (int.tryParse(etaCtrl.text.trim()) ?? 30).clamp(5, 240);
    
    // Safely dispose after animation finishes
    Future.delayed(const Duration(milliseconds: 500), () {
      etaCtrl.dispose();
    });

    if (confirmed != true) return;

    try {
      await _journeyService.startJourney(
        startLocation: _currentLocation!,
        destination: _destination!,
        etaMinutes: eta,
      );
      _snack('Journey started. ETA: $eta minutes.');
    } catch (_) {
      _snack('Unable to start journey tracking.');
    }
  }

  Future<void> _completeJourney() async {
    final j = _activeJourney;
    if (j == null) return;
    try {
      await _journeyService.completeJourney(j.id);
      _snack('✅ Journey completed. You\'re marked safe!');
    } catch (_) {
      _snack('Unable to complete journey.');
    }
  }

  // ── Share ─────────────────────────────────────────────────────────────────

  Future<void> _shareCurrentLocation() async {
    if (_currentLocation == null) {
      _snack('Waiting for GPS lock...');
      return;
    }
    final link =
        'https://maps.google.com/?q=${_currentLocation!.latitude},${_currentLocation!.longitude}';
    try {
      await SharePlus.instance.share(ShareParams(text: 'Track me on SafeRoute: $link'));
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: link));
      _snack('Link copied to clipboard.');
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  void _showSafetyDialog(double score, Color color) {
    final level = score >= 4.0
        ? 'Safe'
        : score >= 2.5
            ? 'Moderate'
            : score > 0
                ? 'Unsafe'
                : 'No Data';
    final desc = score >= 4.0
        ? 'Well-rated by the community.'
        : score >= 2.5
            ? 'Mixed reports — stay cautious.'
            : score > 0
                ? 'Low safety score. Consider an alternate route.'
                : 'No community ratings yet for this segment.';

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(children: [
          CircleAvatar(
              radius: 8, backgroundColor: color),
          const SizedBox(width: 10),
          Text('Route Safety: $level'),
        ]),
        content: Text('$desc\n\nScore: ${score.toStringAsFixed(1)} / 5'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close')),
        ],
      ),
    );
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
          SnackBar(content: Text(message)));  // floating behavior from theme
  }

  Set<TileOverlay> _buildTileOverlays() {
    final layer = _heatMapLayer;
    if (layer == null) return {};
    return {
      TileOverlay(
        tileOverlayId: const TileOverlayId('owm_heat'),
        tileProvider: _OwmTileProvider(layer: layer),
        transparency: 0.35,
        fadeIn: true,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final timeSlot = _safetyService.calculateTimeSlot();
    final timeSlotDesc = _safetyService.getTimeSlotDescription(timeSlot);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.shield_rounded, size: 22),
            const SizedBox(width: 8),
            const Text('SafeRoute'),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Filter checkpoints',
            icon: const Icon(Icons.filter_list_rounded),
            onSelected: (v) {
              setState(() => _checkpointFilter = v);
              _subscribeToCheckpoints();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'all',
                  child: Text('All checkpoints')),
              PopupMenuItem(
                  value: 'police', child: Text('🚓 Police')),
              PopupMenuItem(
                  value: 'hospital', child: Text('🏥 Hospital')),
              PopupMenuItem(
                  value: 'pharmacy', child: Text('💊 Pharmacy')),
              PopupMenuItem(
                  value: 'safe_stop', child: Text('🟢 Safe Stops')),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.share_location_rounded),
            tooltip: 'Share location',
            onPressed: _shareCurrentLocation,
          ),
          IconButton(
            icon: const Icon(Icons.security_rounded),
            tooltip: 'Emergency Settings',
            onPressed: () => context.push('/emergency-settings'),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (v) async {
              if (v == 'logout') {
                final router = GoRouter.of(context);
                await FirebaseAuth.instance.signOut();
                if (mounted) router.go('/login');
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'logout',
                  child: ListTile(
                    leading: Icon(Icons.logout_rounded),
                    title: Text('Sign out'),
                    contentPadding: EdgeInsets.zero,
                  )),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          // ── Map ───────────────────────────────────────────────────────────
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: _currentLocation ?? _defaultLocation,
              zoom: 14,
            ),
            onMapCreated: (c) => _controller.complete(c),
            myLocationEnabled: true,
            myLocationButtonEnabled: true,
            polylines: _polylines,
            markers: _allMarkers,
            circles: _disasterCircles,
            tileOverlays: _buildTileOverlays(),
            onTap: _onMapTap,
          ),

          // ── Environment banner ────────────────────────────────────────────
          if (_envData != null)
            Positioned(
              top: 10,
              left: 56,
              right: 56,
              child: GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Environment Details'),
                    content: Text(_envData!.fullDescription),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text('Close'))
                    ],
                  ),
                ),
                child: _MapBanner(
                  color: _envData!.bannerColor,
                  icon: Icons.air_rounded,
                  label: _envData!.description,
                ),
              ),
            ),

          // ── Disaster banner ───────────────────────────────────────────────
          if (_activeDisaster != null)
            Positioned(
              top: _envData != null ? 48 : 10,
              left: 56,
              right: 56,
              child: _MapBanner(
                color: AppColors.emergencyRed,
                icon: Icons.warning_amber_rounded,
                label: '🚨 ${_activeDisaster!.eventName}',
                bold: true,
              ),
            ),

          // ── Safety legend ─────────────────────────────────────────────────
          if (_showLegend)
            Positioned(
              top: 14,
              left: 14,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Safety · $timeSlotDesc',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 11),
                      ),
                      const SizedBox(height: 8),
                      _LegendRow(Colors.green, 'Safe'),
                      _LegendRow(Colors.orange, 'Moderate'),
                      _LegendRow(Colors.red, 'Unsafe'),
                      _LegendRow(Colors.grey, 'No data'),
                    ],
                  ),
                ),
              ),
            ),

          // ── Route info chip ───────────────────────────────────────────────
          if (_routeInfo != null)
            Positioned(
              top: 14,
              right: 14,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                  child: Text(_routeInfo!,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 13)),
                ),
              ),
            ),

          // ── Active journey banner ─────────────────────────────────────────
          if (_activeJourney != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 90,
              child: Card(
                color: AppColors.info.withValues(alpha: 0.12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                        color: AppColors.info.withValues(alpha: 0.4))),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      const Icon(Icons.route_rounded,
                          color: AppColors.info),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(
                        'Journey active  •  ETA ${_activeJourney!.expectedArrival.hour.toString().padLeft(2, '0')}:${_activeJourney!.expectedArrival.minute.toString().padLeft(2, '0')}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 13),
                      )),
                      FilledButton(
                        onPressed: _completeJourney,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.success,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                        ),
                        child: const Text("I'm Safe",
                            style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // ── Loading overlay ───────────────────────────────────────────────
          if (_isLoadingRoute || _isSavingCheckpoint)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.25),
                child: const Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),

      // ── Bottom action bar ──────────────────────────────────────────────────
      bottomNavigationBar: _SafeRouteBottomBar(
        onDirections: _destination != null && !_isLoadingRoute
            ? _fetchDirections
            : null,
        onNearestCheckpoint: _navigateToNearestCheckpoint,
        onAddCheckpoint: _addCheckpoint,
        onRateLocation: () {
          if (_currentLocation == null) {
            _snack('Waiting for GPS...');
            return;
          }
          Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => SafetyRatingScreen(
                      location: _currentLocation!)));
        },
        onViewLogs: () => context.push('/journey-logs'),
        onStartJourney: _destination != null && _activeJourney == null
            ? _startJourney
            : null,
        onClearRoute: _polylines.isNotEmpty ? _clearRoute : null,
        onToggleLegend: () => setState(() => _showLegend = !_showLegend),
        onToggleHeatMap: () {
          setState(() {
            if (_heatMapLayer == null) {
              // Turn on with first layer
              _heatMapLayer = _owmLayers[0];
            } else {
              final idx = _owmLayers.indexOf(_heatMapLayer!);
              final next = idx + 1;
              if (next >= _owmLayers.length) {
                // Cycle off after last layer
                _heatMapLayer = null;
              } else {
                _heatMapLayer = _owmLayers[next];
              }
            }
          });
          final label = _heatMapLayer == null
              ? 'Heat map OFF'
              : 'Heat map: ${_owmLayerLabels[_owmLayers.indexOf(_heatMapLayer!)]} layer';
          _snack(label);
        },
        onTestDisaster: () {
          _disasterService.testAlert(
              _currentLocation ?? _defaultLocation);
          _snack('Simulating disaster alert...');
        },
        showHeatMap: _showHeatMap,
        heatMapLabel: _heatMapLayer == null
            ? null
            : _owmLayerLabels[_owmLayers.indexOf(_heatMapLayer!)],
        showLegend: _showLegend,
        hasDestination: _destination != null,
        hasActiveJourney: _activeJourney != null,
      ),
    );
  }
}

// ── Bottom action bar widget ────────────────────────────────────────────────

class _SafeRouteBottomBar extends StatelessWidget {
  const _SafeRouteBottomBar({
    required this.onDirections,
    required this.onNearestCheckpoint,
    required this.onAddCheckpoint,
    required this.onRateLocation,
    required this.onViewLogs,
    required this.onStartJourney,
    required this.onClearRoute,
    required this.onToggleLegend,
    required this.onToggleHeatMap,
    required this.onTestDisaster,
    required this.showHeatMap,
    required this.showLegend,
    required this.hasDestination,
    required this.hasActiveJourney,
    this.heatMapLabel,
  });

  final VoidCallback? onDirections;
  final VoidCallback onNearestCheckpoint;
  final VoidCallback onAddCheckpoint;
  final VoidCallback onRateLocation;
  final VoidCallback onViewLogs;
  final VoidCallback? onStartJourney;
  final VoidCallback? onClearRoute;
  final VoidCallback onToggleLegend;
  final VoidCallback onToggleHeatMap;
  final VoidCallback onTestDisaster;
  final bool showHeatMap;
  final bool showLegend;
  final bool hasDestination;
  final bool hasActiveJourney;
  final String? heatMapLabel;

  @override
  Widget build(BuildContext context) {
    return PointerInterceptor(
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(
              top: BorderSide(
                  color: AppColors.border, width: 1)),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, -2)),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _BarButton(
                  icon: Icons.directions_rounded,
                  label: 'Directions',
                  onPressed: onDirections,
                  active: hasDestination,
                  color: AppColors.primary,
                ),
                _BarButton(
                  icon: Icons.local_hospital_rounded,
                  label: 'Nearest',
                  onPressed: onNearestCheckpoint,
                  color: const Color(0xFF0891B2),
                ),
                _BarButton(
                  icon: Icons.star_rounded,
                  label: 'Rate',
                  onPressed: onRateLocation,
                  color: const Color(0xFFF59E0B),
                ),
                _BarButton(
                  icon: Icons.history_rounded,
                  label: 'Logs',
                  onPressed: onViewLogs,
                  color: const Color(0xFF6366F1),
                ),
                _BarButton(
                  icon: Icons.add_location_alt_rounded,
                  label: 'Add',
                  onPressed: onAddCheckpoint,
                  color: const Color(0xFF10B981),
                ),
                _MoreMenu(
                  onStartJourney: onStartJourney,
                  onClearRoute: onClearRoute,
                  onToggleLegend: onToggleLegend,
                  onToggleHeatMap: onToggleHeatMap,
                  onTestDisaster: onTestDisaster,
                  showHeatMap: showHeatMap,
                  showLegend: showLegend,
                  hasActiveJourney: hasActiveJourney,
                  heatMapLabel: heatMapLabel,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.color,
    this.active = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        (onPressed == null || !active) ? AppColors.textDisabled : color;
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 26, color: effectiveColor),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: effectiveColor),
            ),
          ],
        ),
      ),
    );
  }
}

class _MoreMenu extends StatelessWidget {
  const _MoreMenu({
    required this.onStartJourney,
    required this.onClearRoute,
    required this.onToggleLegend,
    required this.onToggleHeatMap,
    required this.onTestDisaster,
    required this.showHeatMap,
    required this.showLegend,
    required this.hasActiveJourney,
    this.heatMapLabel,
  });

  final VoidCallback? onStartJourney;
  final VoidCallback? onClearRoute;
  final VoidCallback onToggleLegend;
  final VoidCallback onToggleHeatMap;
  final VoidCallback onTestDisaster;
  final bool showHeatMap;
  final bool showLegend;
  final bool hasActiveJourney;
  final String? heatMapLabel;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'More actions',
      onSelected: (v) {
        switch (v) {
          case 'journey':
            onStartJourney?.call();
          case 'clear':
            onClearRoute?.call();
          case 'legend':
            onToggleLegend();
          case 'heatmap':
            onToggleHeatMap();
          case 'disaster':
            onTestDisaster();
        }
      },
      itemBuilder: (_) => [
        if (!hasActiveJourney)
          PopupMenuItem(
            value: 'journey',
            enabled: onStartJourney != null,
            child: const ListTile(
              leading: Icon(Icons.timelapse_rounded),
              title: Text('Start Journey'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        if (onClearRoute != null)
          const PopupMenuItem(
            value: 'clear',
            child: ListTile(
              leading: Icon(Icons.clear_rounded),
              title: Text('Clear Route'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        PopupMenuItem(
          value: 'legend',
          child: ListTile(
            leading: Icon(showLegend
                ? Icons.visibility_off_rounded
                : Icons.visibility_rounded),
            title: Text(showLegend ? 'Hide Legend' : 'Show Legend'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 'heatmap',
          child: ListTile(
            leading: Icon(
              Icons.thermostat_rounded,
              color: showHeatMap ? Colors.redAccent : null,
            ),
            title: Text(
              showHeatMap
                  ? 'Heat Map: $heatMapLabel (tap to cycle)'
                  : 'Show Heat Map',
            ),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'disaster',
          child: ListTile(
            leading: Icon(Icons.warning_amber_rounded,
                color: AppColors.emergencyRed),
            title: Text('Test Disaster Alert'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ],
      child: Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.more_horiz_rounded,
                size: 26, color: AppColors.textSecondary),
            SizedBox(height: 3),
            Text('More',
                style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}

// ── Small helper widgets ─────────────────────────────────────────────────────

class _MapBanner extends StatelessWidget {
  const _MapBanner({
    required this.color,
    required this.icon,
    required this.label,
    this.bold = false,
  });

  final Color color;
  final IconData icon;
  final String label;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 6,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 14),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight:
                      bold ? FontWeight.w700 : FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckpointTypeBadge extends StatelessWidget {
  const _CheckpointTypeBadge({required this.type});
  final String type;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (type) {
      'police' => (Icons.local_police_rounded, AppColors.info),
      'hospital' => (Icons.local_hospital_rounded, AppColors.error),
      'pharmacy' => (Icons.local_pharmacy_rounded, AppColors.success),
      _ => (Icons.place_rounded, AppColors.warning),
    };
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, color: color, size: 22),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow(this.color, this.label);
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 20, height: 3, color: color),
            const SizedBox(width: 8),
            Text(label,
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w500)),
          ],
        ),
      );
}

// ── OpenWeatherMap tile provider ─────────────────────────────────────────────
//
// OWM map layers available on the free plan:
//   wind_new         – wind speed & direction
//   temp_new         – surface temperature
//   precipitation_new – precipitation intensity
//   clouds_new       – cloud cover
//   pressure_new     – atmospheric pressure
//
// Tile URL: https://tile.openweathermap.org/map/{layer}/{z}/{x}/{y}.png?appid={key}

class _OwmTileProvider implements TileProvider {
  const _OwmTileProvider({required this.layer});

  final String layer;

  static final _httpClient = http.Client();

  @override
  Future<Tile> getTile(int x, int y, int? zoom) async {
    if (kOpenWeatherApiKey.isEmpty || kOpenWeatherApiKey.contains('YOUR_')) {
      return TileProvider.noTile;
    }
    final z = zoom ?? 0;
    final url =
        'https://tile.openweathermap.org/map/$layer/$z/$x/$y.png'
        '?appid=$kOpenWeatherApiKey';
    try {
      final response = await _httpClient
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        return Tile(256, 256, response.bodyBytes);
      }
      debugPrint('[OWM Tiles] HTTP ${response.statusCode} for $layer z=$z');
    } catch (e) {
      debugPrint('[OWM Tiles] Error fetching tile: $e');
    }
    return TileProvider.noTile;
  }
}