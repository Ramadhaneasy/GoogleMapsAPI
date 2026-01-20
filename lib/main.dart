import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Google Maps Flutter',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.blue,
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.blue,
        brightness: Brightness.dark,
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  final List<Widget> _screens = const [
    MapScreen(),
    PlacesScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _screens[_currentIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) => setState(() => _currentIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.map), label: 'Peta'),
          NavigationDestination(icon: Icon(Icons.place), label: 'Tempat'),
          NavigationDestination(icon: Icon(Icons.person), label: 'Profil'),
        ],
      ),
    );
  }
}

enum LocationUiState { loading, ready, denied, deniedForever, error }

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  GoogleMapController? _mapController;

  // default jakarta
  LatLng _currentLocation = const LatLng(-6.2088, 106.8456);
  LocationUiState _uiState = LocationUiState.loading;

  final Set<Marker> _markers = {};
  final Set<Polyline> _polylines = {};

  double _zoomLevel = 14.0;

  final TextEditingController _searchController = TextEditingController();

  // Filter chip (simple aja)
  final List<String> _filters = const ["Semua", "Landmark", "Sport", "Park"];
  int _activeFilter = 0;

  // Contoh data tempat menarik
  final List<Map<String, dynamic>> _popularPlaces = [
    {
      'id': 'monas',
      'name': 'Monumen Nasional',
      'location': const LatLng(-6.1754, 106.8272),
      'description': 'Monumen peringatan kemerdekaan Indonesia',
      'type': 'landmark',
    },
    {
      'id': 'bundaran_hi',
      'name': 'Bundaran HI',
      'location': const LatLng(-6.1968, 106.8229),
      'description': 'Hotel Indonesia Roundabout',
      'type': 'landmark',
    },
    {
      'id': 'gbk',
      'name': 'Gelora Bung Karno',
      'location': const LatLng(-6.2190, 106.8006),
      'description': 'Stadion utama Indonesia',
      'type': 'sport',
    },
    {
      'id': 'taman_mini',
      'name': 'Taman Mini Indonesia',
      'location': const LatLng(-6.3024, 106.8942),
      'description': 'Taman budaya Indonesia',
      'type': 'park',
    },
  ];

  @override
  void initState() {
    super.initState();
    _initLocationAndData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ✅ FIX UTAMA: permission pakai Geolocator (lebih stabil, terutama Web)
  Future<void> _initLocationAndData() async {
    setState(() => _uiState = LocationUiState.loading);

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() => _uiState = LocationUiState.error);
        _rebuildMarkersAndPolylines();
        return;
      }

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }

      if (perm == LocationPermission.denied) {
        setState(() => _uiState = LocationUiState.denied);
        _rebuildMarkersAndPolylines();
        return;
      }

      if (perm == LocationPermission.deniedForever) {
        setState(() => _uiState = LocationUiState.deniedForever);
        _rebuildMarkersAndPolylines();
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );

      final newLoc = LatLng(pos.latitude, pos.longitude);

      // guard kalau kebaca 0,0
      if (newLoc.latitude.abs() < 0.0001 && newLoc.longitude.abs() < 0.0001) {
        setState(() => _uiState = LocationUiState.error);
        _rebuildMarkersAndPolylines();
        return;
      }

      _currentLocation = newLoc;
      setState(() => _uiState = LocationUiState.ready);

      _rebuildMarkersAndPolylines();

      // auto center sekali
      await _goTo(_currentLocation, zoom: 15);
    } catch (_) {
      setState(() => _uiState = LocationUiState.error);
      _rebuildMarkersAndPolylines();
    }
  }

  List<Map<String, dynamic>> get _filteredPlaces {
    if (_activeFilter == 0) return _popularPlaces;
    final key = _filters[_activeFilter].toLowerCase();
    return _popularPlaces.where((p) => (p['type'] as String) == key).toList();
  }

  void _rebuildMarkersAndPolylines() {
    _markers.clear();
    _polylines.clear();

    // marker lokasi sekarang (tetap tampil walau permission error -> pakai default)
    _markers.add(
      Marker(
        markerId: const MarkerId('current_location'),
        position: _currentLocation,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        infoWindow: const InfoWindow(
          title: 'Lokasi Anda',
          snippet: 'Posisi saat ini / default',
        ),
      ),
    );

    for (final place in _filteredPlaces) {
      final type = place['type'] as String;
      final icon = _markerHueByType(type);

      _markers.add(
        Marker(
          markerId: MarkerId(place['id']),
          position: place['location'],
          icon: BitmapDescriptor.defaultMarkerWithHue(icon),
          infoWindow: InfoWindow(
            title: place['name'],
            snippet: place['description'],
          ),
          onTap: () => _showPlaceDetails(place),
        ),
      );
    }

    // sample polyline (tetap)
    _polylines.add(
      const Polyline(
        polylineId: PolylineId('sample_route'),
        points: [
          LatLng(-6.1754, 106.8272),
          LatLng(-6.1968, 106.8229),
          LatLng(-6.2190, 106.8006),
        ],
        color: Colors.blue,
        width: 4,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ),
    );

    if (mounted) setState(() {});
  }

  double _markerHueByType(String type) {
    switch (type) {
      case 'landmark':
        return BitmapDescriptor.hueRed;
      case 'sport':
        return BitmapDescriptor.hueGreen;
      case 'park':
        return BitmapDescriptor.hueOrange;
      default:
        return BitmapDescriptor.hueViolet;
    }
  }

  IconData _getPlaceIcon(String type) {
    switch (type) {
      case 'landmark':
        return Icons.landscape;
      case 'sport':
        return Icons.sports_soccer;
      case 'park':
        return Icons.park;
      default:
        return Icons.place;
    }
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
  }

  Future<void> _goTo(LatLng location, {double zoom = 15}) async {
    final c = _mapController;
    if (c == null) return;
    await c.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: location, zoom: zoom),
      ),
    );
  }

  Future<void> _goToCurrentLocation() async {
    await _goTo(_currentLocation, zoom: _zoomLevel);
  }

  Future<void> _zoomIn() async {
    _zoomLevel = (_zoomLevel + 1).clamp(2.0, 20.0);
    await _mapController?.animateCamera(CameraUpdate.zoomTo(_zoomLevel));
  }

  Future<void> _zoomOut() async {
    _zoomLevel = (_zoomLevel - 1).clamp(2.0, 20.0);
    await _mapController?.animateCamera(CameraUpdate.zoomTo(_zoomLevel));
  }

  void _showPlaceDetails(Map<String, dynamic> place) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 8,
            bottom: 16 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _getPlaceIcon(place['type']),
                    size: 28,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      place['name'],
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                place['description'],
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        _goTo(place['location'], zoom: 16);
                        Navigator.pop(context);
                      },
                      icon: const Icon(Icons.place),
                      label: const Text('Zoom'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('${place['name']} ditambahkan ke favorit'),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.favorite_border),
                    label: const Text('Favorit'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _searchAndGo(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return;

    final found = _popularPlaces.where((p) {
      final name = (p['name'] as String).toLowerCase();
      final desc = (p['description'] as String).toLowerCase();
      return name.contains(q) || desc.contains(q);
    }).toList();

    if (found.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak ditemukan di data contoh.')),
      );
      return;
    }

    _showPlaceDetails(found.first);
    _goTo(found.first['location'], zoom: 16);
  }

  Widget _buildTopOverlay() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          children: [
            Material(
              elevation: 2,
              borderRadius: BorderRadius.circular(16),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Cari tempat...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.tune),
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Filter lanjutan: nanti')),
                      );
                    },
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                ),
                onSubmitted: _searchAndGo,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _filters.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  return ChoiceChip(
                    label: Text(_filters[i]),
                    selected: _activeFilter == i,
                    onSelected: (_) {
                      setState(() => _activeFilter = i);
                      _rebuildMarkersAndPolylines();
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionBanner() {
    if (_uiState == LocationUiState.ready || _uiState == LocationUiState.loading) {
      return const SizedBox.shrink();
    }

    String title;
    String desc;
    List<Widget> actions;

    if (_uiState == LocationUiState.deniedForever) {
      title = 'Izin lokasi ditolak permanen';
      desc = 'Aktifkan izin lokasi lewat Settings (Android/iOS).';
      actions = [
        FilledButton(
          onPressed: () => Geolocator.openAppSettings(),
          child: const Text('Buka Settings'),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: _initLocationAndData,
          child: const Text('Coba lagi'),
        ),
      ];
    } else if (_uiState == LocationUiState.denied) {
      title = 'Izin lokasi belum diberikan';
      desc = 'Aplikasi masih jalan, tapi lokasi pakai default.';
      actions = [
        FilledButton(
          onPressed: _initLocationAndData,
          child: const Text('Minta izin lagi'),
        ),
      ];
    } else {
      title = 'Lokasi tidak tersedia';
      desc = 'Pastikan GPS aktif. Aplikasi pakai lokasi default.';
      actions = [
        FilledButton(
          onPressed: _initLocationAndData,
          child: const Text('Coba lagi'),
        ),
      ];
    }

    return Positioned(
      left: 16,
      right: 16,
      top: 120,
      child: Material(
        elevation: 2,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(desc, style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 12),
              Row(children: actions),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loading = _uiState == LocationUiState.loading;

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: GoogleMap(
              onMapCreated: _onMapCreated,
              initialCameraPosition: CameraPosition(
                target: _currentLocation,
                zoom: _zoomLevel,
              ),
              markers: _markers,
              polylines: _polylines,
              // ✅ FIX: enable hanya kalau permission OK
              myLocationEnabled: _uiState == LocationUiState.ready,
              myLocationButtonEnabled: false,
              compassEnabled: true,
              zoomControlsEnabled: false,
              onCameraMove: (pos) => _zoomLevel = pos.zoom,
            ),
          ),

          _buildTopOverlay(),

          _buildPermissionBanner(),

          if (loading)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withOpacity(0.08),
                child: const Center(child: CircularProgressIndicator()),
              ),
            ),

          // zoom panel kanan
          Positioned(
            right: 16,
            bottom: 120,
            child: Material(
              elevation: 2,
              borderRadius: BorderRadius.circular(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Zoom in',
                    icon: const Icon(Icons.add),
                    onPressed: _zoomIn,
                  ),
                  const Divider(height: 1),
                  IconButton(
                    tooltip: 'Zoom out',
                    icon: const Icon(Icons.remove),
                    onPressed: _zoomOut,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: _goToCurrentLocation,
        icon: const Icon(Icons.my_location),
        label: const Text('Lokasi saya'),
      ),
    );
  }
}

class PlacesScreen extends StatelessWidget {
  const PlacesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tempat Menarik')),
      body: ListView(
        children: const [
          ListTile(
            leading: Icon(Icons.landscape, color: Colors.red),
            title: Text('Monumen Nasional'),
            subtitle: Text('Jakarta Pusat'),
            trailing: Icon(Icons.chevron_right),
          ),
          ListTile(
            leading: Icon(Icons.shopping_cart, color: Colors.green),
            title: Text('Grand Indonesia'),
            subtitle: Text('Shopping Mall'),
            trailing: Icon(Icons.chevron_right),
          ),
          ListTile(
            leading: Icon(Icons.park, color: Colors.orange),
            title: Text('Taman Mini Indonesia'),
            subtitle: Text('Taman Budaya'),
            trailing: Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 50,
              backgroundImage: NetworkImage(
                'https://ui-avatars.com/api/?name=User&background=random',
              ),
            ),
            SizedBox(height: 20),
            Text(
              'Pengguna Google Maps',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 10),
            Text(
              'Selamat menggunakan aplikasi peta!',
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
