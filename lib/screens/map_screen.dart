import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'setting_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  StreamSubscription<DatabaseEvent>? _partnerSub;
  String _partnerId = '';
  double? _lat;
  double? _lon;
  String _status = '—';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _startListening();
  }

  @override
  void dispose() {
    _partnerSub?.cancel();
    super.dispose();
  }

  /// Load the partner ID from settings, then listen to their Firebase node.
  Future<void> _startListening() async {
    final prefs = await SharedPreferences.getInstance();
    _partnerId = prefs.getString(SettingsKeys.partnerId) ?? '';
    if (_partnerId.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    final ref = FirebaseDatabase.instance.ref(_partnerId);
    // onValue fires immediately and again whenever the data changes.
    _partnerSub = ref.onValue.listen((event) {
      final data = event.snapshot.value;
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        setState(() {
          _lat = (map['latitude'] as num?)?.toDouble();
          _lon = (map['longitude'] as num?)?.toDouble();
          _status = (map['status'] as String?) ?? '—';
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
      }
    }, onError: (e) {
      setState(() => _loading = false);
      _showSnack('Firebase error: $e');
    });
  }

  /// Open the partner's location in Google Maps (browser or app).
  Future<void> _openInGoogleMaps() async {
    if (_lat == null || _lon == null) {
      _showSnack('No partner location yet.');
      return;
    }
    final uri = Uri.parse('https://maps.google.com/?q=$_lat,$_lon');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      _showSnack('Could not open Google Maps.');
    }
  }

  void _showSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bool isAccident = _status == 'Accident';
    final bool hasLocation = _lat != null && _lon != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Partner Map')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _partnerId.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No Partner ID set.\nGo to Settings and enter a Partner ID.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16),
                    ),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ---- Partner header ----
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 26,
                                backgroundColor: scheme.primaryContainer,
                                child: Icon(
                                  Icons.person_pin_circle,
                                  color: scheme.primary,
                                  size: 30,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _partnerId,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    // Status chip
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: isAccident
                                            ? Colors.red
                                            : Colors.green,
                                        borderRadius:
                                            BorderRadius.circular(20),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isAccident
                                                ? Icons.warning
                                                : Icons.check_circle,
                                            color: Colors.white,
                                            size: 16,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            _status,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // ---- Live indicator ----
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Colors.green,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'Live location',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // ---- Location card ----
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Icon(
                                hasLocation
                                    ? Icons.location_on
                                    : Icons.location_searching,
                                size: 48,
                                color: hasLocation
                                    ? scheme.primary
                                    : Colors.grey,
                              ),
                              const SizedBox(height: 12),
                              if (hasLocation) ...[
                                Text(
                                  'Lat: ${_lat!.toStringAsFixed(5)}',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Lon: ${_lon!.toStringAsFixed(5)}',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ] else
                                const Text(
                                  'Waiting for partner location...',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      fontSize: 16, color: Colors.grey),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // ---- Open in Maps button ----
                      FilledButton.icon(
                        onPressed: _openInGoogleMaps,
                        icon: const Icon(Icons.map),
                        label: const Text('Open in Google Maps'),
                      ),
                    ],
                  ),
                ),
    );
  }
}