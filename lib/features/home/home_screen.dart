import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'safety_rating_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final Completer<GoogleMapController> _controller = Completer();
  final Set<Polyline> _polylines = {};
  final Set<Marker> _markers = {}; 
  
  static const LatLng _defaultLocation = LatLng(16.9102, 81.6705);
  LatLng? _currentLocation;

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
  }

  Future<void> _getCurrentLocation() async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    Position position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );

    setState(() {
      _currentLocation = LatLng(position.latitude, position.longitude);
    });

    final GoogleMapController controller = await _controller.future;
    controller.animateCamera(CameraUpdate.newLatLng(_currentLocation!));
  }

  void _drawMockRoute() {
    if (_currentLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Waiting for GPS... Try again!")),
      );
      return;
    }

    double lat = _currentLocation!.latitude;
    double lng = _currentLocation!.longitude;

    List<LatLng> safeSegment = [
      LatLng(lat, lng),
      LatLng(lat + 0.001, lng + 0.001), 
      LatLng(lat + 0.002, lng + 0.001),
    ];

    List<LatLng> dangerSegment = [
      LatLng(lat + 0.002, lng + 0.001),
      LatLng(lat + 0.003, lng + 0.003),
      LatLng(lat + 0.004, lng + 0.002),
    ];

    List<LatLng> moderateSegment = [
      LatLng(lat + 0.004, lng + 0.002),
      LatLng(lat + 0.005, lng + 0.004),
    ];

    setState(() {
      _polylines.clear();
      _markers.clear();
      
      _polylines.add(Polyline(
        polylineId: const PolylineId("safe"),
        points: safeSegment,
        color: Colors.green, width: 8,
      ));

      _polylines.add(Polyline(
        polylineId: const PolylineId("danger"),
        points: dangerSegment,
        color: Colors.red, width: 8,
      ));

      _polylines.add(Polyline(
        polylineId: const PolylineId("moderate"),
        points: moderateSegment,
        color: Colors.orange, width: 8,
      ));
      
      _markers.add(
        Marker(
          markerId: const MarkerId("danger_spot"),
          position: LatLng(lat + 0.003, lng + 0.003),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          infoWindow: const InfoWindow(title: "Reported Unsafe", snippet: "Recent reports here"),
        ),
      );
    });
    
    _fitBounds([...safeSegment, ...dangerSegment, ...moderateSegment]);
  }

  Future<void> _fitBounds(List<LatLng> points) async {
    if (points.isEmpty) return;
    final GoogleMapController controller = await _controller.future;
    controller.animateCamera(CameraUpdate.newLatLngZoom(points[3], 15.5));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          GoogleMap(
            mapType: MapType.normal,
            initialCameraPosition: const CameraPosition(
              target: _defaultLocation,
              zoom: 15.0,
            ),
            myLocationEnabled: true,
            myLocationButtonEnabled: true,
            polylines: _polylines,
            markers: _markers,
            onMapCreated: (GoogleMapController controller) {
              _controller.complete(controller);
            },
          ),
          
          Positioned(
            bottom: 100, right: 15,
            child: Column(
              children: [
                FloatingActionButton(
                  heroTag: "route",
                  onPressed: _drawMockRoute,
                  backgroundColor: Colors.blue,
                  child: const Icon(Icons.directions, color: Colors.white),
                ),
                const SizedBox(height: 10),
                FloatingActionButton.extended(
                  heroTag: "safety",
                  onPressed: () {
                    if (_currentLocation != null) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => SafetyRatingScreen(
                            location: _currentLocation!,
                          ),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text("Waiting for GPS location...")),
                      );
                    }
                  },
                  label: const Text("Rate Safety"),
                  icon: const Icon(Icons.shield),
                  backgroundColor: Colors.green,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}