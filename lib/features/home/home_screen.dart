import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:share_plus/share_plus.dart';

import '../checkpoints/checkpoint_model.dart';
import '../checkpoints/checkpoint_service.dart';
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

class _HomeScreenState extends State<HomeScreen> {
  static const LatLng _defaultLocation = LatLng(17.3850, 78.4867);

  final Completer<GoogleMapController> _controller = Completer();
  final SafetyService _safetyService = SafetyService();
  final DirectionsService _directionsService = DirectionsService();
  final CheckpointService _checkpointService = CheckpointService();
  final JourneyService _journeyService = JourneyService();

  final Set<Polyline> _polylines = {};
  final Set<Marker> _checkpointMarkers = {};
  Marker? _currentMarker;
  Marker? _destinationMarker;
  StreamSubscription<List<Checkpoint>>? _checkpointSubscription;
  StreamSubscription<JourneySession?>? _journeySubscription;
  Timer? _journeyMonitorTimer;

  LatLng? _currentLocation;
  LatLng? _destination;
  JourneySession? _activeJourney;
  String _checkpointFilter = 'all';
  String? _routeInfo;
  bool _showLegend = true;
  bool _isLoadingRoute = false;
  bool _isSavingCheckpoint = false;
  bool _checkpointLoadErrorShown = false;

  Set<Marker> get _allMarkers => {
    ..._checkpointMarkers,
    if (_currentMarker != null) _currentMarker!,
    if (_destinationMarker != null) _destinationMarker!,
  };

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
    _subscribeToCheckpoints();
    _watchJourney();
  }

  @override
  void dispose() {
    _checkpointSubscription?.cancel();
    _journeySubscription?.cancel();
    _journeyMonitorTimer?.cancel();
    super.dispose();
  }

  Future<void> _getCurrentLocation() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever ||
        permission == LocationPermission.denied) {
      _showSnackBar('Location permission denied.');
      return;
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      final current = LatLng(position.latitude, position.longitude);

      if (!mounted) return;
      setState(() {
        _currentLocation = current;
        _currentMarker = Marker(
          markerId: const MarkerId('current_location'),
          position: current,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
          infoWindow: const InfoWindow(title: 'Your Location'),
        );
      });

      final mapController = await _controller.future;
      await mapController.animateCamera(CameraUpdate.newLatLng(current));
    } catch (e) {
      _showSnackBar('Unable to fetch GPS location.');
    }
  }

  Future<void> _fetchDirections() async {
    if (_currentLocation == null || _destination == null) {
      _showSnackBar('Set a destination after GPS is ready.');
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
        _showSnackBar(routeResult['error'] as String? ?? 'No route found.');
        setState(() => _isLoadingRoute = false);
        return;
      }
      final warning = routeResult['warning'] as String?;
      if (warning != null && warning.isNotEmpty) {
        _showSnackBar(warning);
      }

      final points = routeResult['points'] as List<LatLng>;
      final safetyData = await _safetyService.getRouteSafetyData(
        routePoints: points,
      );

      setState(() {
        _polylines.clear();
        _routeInfo =
            '${routeResult['distance'] as String} | ${routeResult['duration'] as String}';

        for (int i = 0; i < safetyData.length - 1; i++) {
          final current = safetyData[i];
          final next = safetyData[i + 1];
          _polylines.add(
            Polyline(
              polylineId: PolylineId('segment_$i'),
              points: [current['point'] as LatLng, next['point'] as LatLng],
              color: current['color'] as Color,
              width: 6,
              onTap: () => _showSafetyInfo(
                current['score'] as double,
                current['color'] as Color,
              ),
            ),
          );
        }

        _isLoadingRoute = false;
      });

      final bounds = routeResult['bounds'] as Map<String, dynamic>?;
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
      _showSnackBar('Direction fetch failed.');
      setState(() => _isLoadingRoute = false);
    }
  }

  void _onMapTap(LatLng position) {
    setState(() {
      _destination = position;
      _destinationMarker = Marker(
        markerId: const MarkerId('destination'),
        position: position,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        infoWindow: const InfoWindow(title: 'Destination'),
      );
    });
    _showSnackBar('Destination selected. Tap Get Directions.');
  }

  void _clearRoute() {
    setState(() {
      _polylines.clear();
      _destination = null;
      _routeInfo = null;
      _destinationMarker = null;
    });
    _showSnackBar('Route cleared.');
  }

  void _showSafetyInfo(double score, Color color) {
    String level;
    String description;

    if (score >= 4.0) {
      level = 'Safe';
      description = 'Well-rated area by community users.';
    } else if (score >= 2.5) {
      level = 'Moderate';
      description = 'Mixed reports. Stay cautious.';
    } else if (score > 0) {
      level = 'Unsafe';
      description = 'Low safety score. Prefer alternate route.';
    } else {
      level = 'No Data';
      description = 'No ratings available for this segment.';
    }

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Text('Safety: $level'),
          ],
        ),
        content: Text('$description\n\nScore: ${score.toStringAsFixed(1)}/5'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _subscribeToCheckpoints() {
    _checkpointSubscription?.cancel();
    _checkpointSubscription = _checkpointService
        .streamVerifiedCheckpoints(
          type: _checkpointFilter == 'all' ? null : _checkpointFilter,
        )
        .listen(
          (checkpoints) {
            if (!mounted) return;
            _checkpointLoadErrorShown = false;
            setState(() {
              _checkpointMarkers
                ..clear()
                ..addAll(
                  checkpoints.map(
                    (checkpoint) => Marker(
                      markerId: MarkerId('checkpoint_${checkpoint.id}'),
                      position: checkpoint.location,
                      icon: BitmapDescriptor.defaultMarkerWithHue(
                        _checkpointHue(checkpoint.type),
                      ),
                      infoWindow: InfoWindow(
                        title: checkpoint.name,
                        snippet:
                            '${checkpoint.type.toUpperCase()} | Verifications: ${checkpoint.verificationCount}',
                      ),
                      onTap: () => _showCheckpointDetails(checkpoint),
                    ),
                  ),
                );
            });
          },
          onError: (error) {
            if (!mounted || _checkpointLoadErrorShown) return;
            _checkpointLoadErrorShown = true;
            _showSnackBar('Unable to load checkpoints right now.');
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

  Future<void> _showCheckpointDetails(Checkpoint checkpoint) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              checkpoint.name,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text('Type: ${checkpoint.type.toUpperCase()}'),
            Text('Verifications: ${checkpoint.verificationCount}'),
            if (checkpoint.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(checkpoint.description),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.of(context).pop();
                      try {
                        await _checkpointService.verifyCheckpoint(
                          checkpoint.id,
                        );
                        _showSnackBar('Checkpoint verification submitted.');
                      } catch (_) {
                        _showSnackBar('Unable to verify checkpoint.');
                      }
                    },
                    icon: const Icon(Icons.verified),
                    label: const Text('Verify'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () async {
                      Navigator.of(context).pop();
                      setState(() {
                        _destination = checkpoint.location;
                        _destinationMarker = Marker(
                          markerId: const MarkerId('destination'),
                          position: checkpoint.location,
                          icon: BitmapDescriptor.defaultMarkerWithHue(
                            BitmapDescriptor.hueRed,
                          ),
                          infoWindow: InfoWindow(title: checkpoint.name),
                        );
                      });
                      await _fetchDirections();
                    },
                    icon: const Icon(Icons.navigation),
                    label: const Text('Navigate'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addCheckpoint() async {
    final baseLocation = _destination ?? _currentLocation;
    if (baseLocation == null) {
      _showSnackBar('Wait for GPS or set destination first.');
      return;
    }

    final nameController = TextEditingController();
    final descriptionController = TextEditingController();
    String selectedType = 'police';
    XFile? imageFile;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) => Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: MediaQuery.of(context).viewInsets.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Submit Checkpoint',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Checkpoint Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedType,
                  items: const [
                    DropdownMenuItem(value: 'police', child: Text('Police')),
                    DropdownMenuItem(
                      value: 'hospital',
                      child: Text('Hospital'),
                    ),
                    DropdownMenuItem(
                      value: 'pharmacy',
                      child: Text('24/7 Pharmacy'),
                    ),
                    DropdownMenuItem(
                      value: 'safe_stop',
                      child: Text('Safe Stop'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setSheetState(() => selectedType = value);
                  },
                  decoration: const InputDecoration(
                    labelText: 'Type',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descriptionController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await ImagePicker().pickImage(
                      source: kIsWeb ? ImageSource.gallery : ImageSource.camera,
                      imageQuality: 75,
                    );
                    if (picked != null) {
                      setSheetState(() => imageFile = picked);
                    }
                  },
                  icon: const Icon(Icons.camera_alt),
                  label: Text(
                    imageFile == null
                        ? (kIsWeb ? 'Select Photo' : 'Capture Photo')
                        : 'Photo Selected',
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _isSavingCheckpoint
                        ? null
                        : () async {
                            if (nameController.text.trim().isEmpty) {
                              _showSnackBar('Checkpoint name is required.');
                              return;
                            }

                            setState(() => _isSavingCheckpoint = true);
                            try {
                              final result = await _checkpointService
                                  .submitCheckpoint(
                                    name: nameController.text,
                                    type: selectedType,
                                    description: descriptionController.text,
                                    location: baseLocation,
                                    imageFile: imageFile,
                                  );

                              if (!context.mounted) return;
                              Navigator.of(context).pop();
                              if (result.isDuplicate) {
                                _showSnackBar(
                                  'Similar checkpoint already exists nearby.',
                                );
                              } else {
                                _showSnackBar(
                                  'Checkpoint submitted. It becomes visible after 3 verifications.',
                                );
                              }
                            } catch (_) {
                              _showSnackBar(
                                'Checkpoint submission failed. Check Storage rules and try again.',
                              );
                            } finally {
                              if (mounted) {
                                setState(() => _isSavingCheckpoint = false);
                              }
                            }
                          },
                    child: const Text('Submit Checkpoint'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    nameController.dispose();
    descriptionController.dispose();
  }

  Future<void> _navigateToNearestCheckpoint() async {
    if (_currentLocation == null) {
      _showSnackBar('Waiting for current location.');
      return;
    }

    final nearest = await _checkpointService.findNearestCheckpoint(
      from: _currentLocation!,
      type: _checkpointFilter == 'all' ? null : _checkpointFilter,
    );

    if (nearest == null) {
      _showSnackBar('No verified checkpoints found.');
      return;
    }

    setState(() {
      _destination = nearest.location;
      _destinationMarker = Marker(
        markerId: const MarkerId('destination'),
        position: nearest.location,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        infoWindow: InfoWindow(title: nearest.name),
      );
    });
    await _fetchDirections();
  }

  void _watchJourney() {
    _journeySubscription = _journeyService.watchActiveJourney().listen((
      journey,
    ) {
      if (!mounted) return;
      setState(() => _activeJourney = journey);
      _journeyMonitorTimer?.cancel();
      if (journey != null) {
        _journeyMonitorTimer = Timer.periodic(const Duration(minutes: 1), (
          _,
        ) async {
          await _journeyService.checkAndTriggerOverdueAlert(journey);
        });
      }
    });
  }

  Future<void> _startJourney() async {
    if (_currentLocation == null || _destination == null) {
      _showSnackBar('Set destination first.');
      return;
    }

    final etaController = TextEditingController(text: '30');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Start Journey Tracking'),
        content: TextField(
          controller: etaController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'ETA in minutes',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Start'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final eta = int.tryParse(etaController.text.trim()) ?? 30;
    etaController.dispose();

    try {
      await _journeyService.startJourney(
        startLocation: _currentLocation!,
        destination: _destination!,
        etaMinutes: eta.clamp(5, 240),
      );
      _showSnackBar('Journey started with $eta-minute ETA.');
    } catch (_) {
      _showSnackBar('Unable to start journey.');
    }
  }

  Future<void> _completeJourney() async {
    final journey = _activeJourney;
    if (journey == null) return;
    try {
      await _journeyService.completeJourney(journey.id);
      _showSnackBar('Journey marked safe and completed.');
    } catch (_) {
      _showSnackBar('Unable to complete journey.');
    }
  }

  Future<void> _shareCurrentLocation() async {
    if (_currentLocation == null) {
      _showSnackBar('Waiting for GPS lock.');
      return;
    }
    final link =
        'https://maps.google.com/?q=${_currentLocation!.latitude},${_currentLocation!.longitude}';
    try {
      await SharePlus.instance.share(
        ShareParams(text: 'Track me on SafeRoute: $link'),
      );
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: link));
      _showSnackBar('Share not supported here. Link copied to clipboard.');
    }
  }

  Future<void> _logout() async {
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    context.go('/login');
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.fixed),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentTimeSlot = _safetyService.calculateTimeSlot();
    final timeSlotDesc = _safetyService.getTimeSlotDescription(currentTimeSlot);

    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      appBar: AppBar(
        title: const Text('SafeRoute'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Checkpoint Filter',
            icon: const Icon(Icons.filter_alt),
            onSelected: (value) {
              setState(() => _checkpointFilter = value);
              _subscribeToCheckpoints();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'all', child: Text('All checkpoints')),
              PopupMenuItem(value: 'police', child: Text('Police')),
              PopupMenuItem(value: 'hospital', child: Text('Hospital')),
              PopupMenuItem(value: 'pharmacy', child: Text('Pharmacy')),
              PopupMenuItem(value: 'safe_stop', child: Text('Safe Stops')),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.share_location),
            tooltip: 'Share location',
            onPressed: _shareCurrentLocation,
          ),
          IconButton(
            icon: const Icon(Icons.shield_outlined),
            tooltip: 'Emergency settings',
            onPressed: () => context.push('/emergency-settings'),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: _logout,
          ),
        ],
      ),
      body: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: _currentLocation ?? _defaultLocation,
              zoom: 14,
            ),
            onMapCreated: (controller) => _controller.complete(controller),
            myLocationEnabled: true,
            myLocationButtonEnabled: true,
            polylines: _polylines,
            markers: _allMarkers,
            onTap: _onMapTap,
          ),
          if (_showLegend)
            Positioned(
              top: 16,
              left: 16,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Safety - $timeSlotDesc',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildLegendItem(Colors.green, 'Safe'),
                      _buildLegendItem(Colors.orange, 'Moderate'),
                      _buildLegendItem(Colors.red, 'Unsafe'),
                      _buildLegendItem(Colors.grey, 'No data'),
                    ],
                  ),
                ),
              ),
            ),
          if (_routeInfo != null)
            Positioned(
              top: 16,
              right: 16,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Text(
                    _routeInfo!,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          if (_activeJourney != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 24,
              child: Card(
                color: Colors.blue.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(Icons.route, color: Colors.blue),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Journey active | ETA: ${_activeJourney!.expectedArrival.hour.toString().padLeft(2, '0')}:${_activeJourney!.expectedArrival.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      TextButton(
                        onPressed: _completeJourney,
                        child: const Text('I\'m Safe'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_isLoadingRoute || _isSavingCheckpoint)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black26,
                child: const Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
      floatingActionButton: PointerInterceptor(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FloatingActionButton(
              heroTag: 'legend',
              onPressed: () => setState(() => _showLegend = !_showLegend),
              child: Icon(
                _showLegend ? Icons.visibility_off : Icons.visibility,
              ),
            ),
            const SizedBox(height: 10),
            if (_destination != null && !_isLoadingRoute)
              FloatingActionButton.extended(
                heroTag: 'directions',
                onPressed: _fetchDirections,
                icon: const Icon(Icons.directions),
                label: const Text('Get Directions'),
              ),
            if (_destination != null) const SizedBox(height: 10),
            if (_destination != null && _activeJourney == null)
              FloatingActionButton.extended(
                heroTag: 'journey_start',
                onPressed: _startJourney,
                backgroundColor: Colors.indigo,
                icon: const Icon(Icons.timelapse),
                label: const Text('Start Journey'),
              ),
            if (_destination != null && _activeJourney == null)
              const SizedBox(height: 10),
            FloatingActionButton.extended(
              heroTag: 'nearest_checkpoint',
              onPressed: _navigateToNearestCheckpoint,
              backgroundColor: Colors.teal,
              icon: const Icon(Icons.local_hospital),
              label: const Text('Nearest Checkpoint'),
            ),
            const SizedBox(height: 10),
            FloatingActionButton.extended(
              heroTag: 'add_checkpoint',
              onPressed: _addCheckpoint,
              backgroundColor: Colors.orange,
              icon: const Icon(Icons.add_location_alt),
              label: const Text('Add Checkpoint'),
            ),
            const SizedBox(height: 10),
            if (_polylines.isNotEmpty)
              FloatingActionButton.extended(
                heroTag: 'clear_route',
                onPressed: _clearRoute,
                backgroundColor: Colors.grey,
                icon: const Icon(Icons.clear),
                label: const Text('Clear Route'),
              ),
            if (_polylines.isNotEmpty) const SizedBox(height: 10),
            FloatingActionButton.extended(
              heroTag: 'rate_location',
              onPressed: () {
                if (_currentLocation == null) {
                  _showSnackBar('Waiting for GPS location...');
                  return;
                }
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        SafetyRatingScreen(location: _currentLocation!),
                  ),
                );
              },
              backgroundColor: Colors.green,
              icon: const Icon(Icons.star),
              label: const Text('Rate Location'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendItem(Color color, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 16, height: 3, color: color),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 11)),
        ],
      ),
    );
  }
}
