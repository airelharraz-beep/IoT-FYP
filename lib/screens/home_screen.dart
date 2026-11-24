import 'dart:async';
import 'dart:math';

import 'package:flutter_phone_direct_caller/flutter_phone_direct_caller.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:another_telephony/telephony.dart';
import 'package:intl/intl.dart';

import '../services/database_service.dart';
import 'setting_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const double accidentThreshold = 40;
  static const Duration saveInterval = Duration(seconds: 10);

  final Telephony _telephony = Telephony.instance;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  Timer? _saveTimer;

  double _x = 0, _y = 0, _z = 0;
  Position? _lastPosition;
  String _status = 'Idle';
  bool _tracking = false;

  String _myUserId = '';
  String _partnerPhone = '';
  bool _alertCooldown = false;

  double get _totalForce => sqrt(_x * _x + _y * _y + _z * _z);

  @override
  void dispose() {
    _stopTracking();
    super.dispose();
  }

  Future<bool> _ensurePermissions() async {
    final statuses = await [
      Permission.location,
      Permission.sms,
      Permission.phone,
    ].request();
    final locationOk = statuses[Permission.location]?.isGranted ?? false;
    if (!locationOk) {
      _showSnack('Location permission is required to track.');
      return false;
    }
    return true;
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _myUserId = prefs.getString(SettingsKeys.myUserId) ?? '';
    _partnerPhone = prefs.getString(SettingsKeys.partnerPhone) ?? '';
  }

  Future<void> _startTracking() async {
    await _loadSettings();
    if (_myUserId.isEmpty) {
      _showSnack('Please set your "My User ID" in Settings first.');
      return;
    }
    final granted = await _ensurePermissions();
    if (!granted) return;

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _showSnack('Please turn on location services (GPS).');
      return;
    }

    _accelSub = accelerometerEventStream().listen((event) {
      _x = event.x;
      _y = event.y;
      _z = event.z;
      if (_totalForce >= accidentThreshold) {
        _handleAccident();
      }
      if (mounted) setState(() {});
    });

    _saveTimer = Timer.periodic(saveInterval, (_) => _savePoint('Normal'));

    setState(() {
      _tracking = true;
      _status = 'Tracking';
    });
  }

  void _stopTracking() {
    _accelSub?.cancel();
    _accelSub = null;
    _saveTimer?.cancel();
    _saveTimer = null;
    if (mounted) {
      setState(() {
        _tracking = false;
        _status = 'Stopped';
      });
    }
  }

  Future<void> _savePoint(String status) async {
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      _lastPosition = position;
      final timeStr =
          DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

      // 1) Save to SQLite
      await DatabaseService.instance.insertRecord(
        TrackingRecord(
          time: timeStr,
          latitude: position.latitude,
          longitude: position.longitude,
          status: status,
        ),
      );

      // 2) Upload latest to Firebase under {myUserId}
      final ref = FirebaseDatabase.instance.ref(_myUserId);
      await ref.update({
        'latitude': position.latitude,
        'longitude': position.longitude,
        'status': status,
      });

      // 3) Append to history list under {myUserId}/history
      await FirebaseDatabase.instance.ref('$_myUserId/history').push().set({
        'time': timeStr,
        'latitude': position.latitude,
        'longitude': position.longitude,
        'status': status,
      });

      if (mounted) {
        setState(() => _status = '$status @ $timeStr');
      }
    } catch (e) {
      _showSnack('Save failed: $e');
    }
  }

  Future<void> _handleAccident() async {
    if (_alertCooldown) return;
    _alertCooldown = true;

    await _savePoint('Accident');
    await _sendAccidentSms();
    await _callPartner();

    Timer(const Duration(seconds: 30), () => _alertCooldown = false);
  }

  Future<void> _sendAccidentSms() async {
  final phone = _partnerPhone.trim();

  if (phone.isEmpty) {
    _showSnack('No partner phone set — cannot send SMS.');
    return;
  }

  final position = _lastPosition;

  if (position == null) {
    _showSnack('Current location is unavailable — cannot send SMS.');
    return;
  }

  final latitude = position.latitude.toStringAsFixed(6);
  final longitude = position.longitude.toStringAsFixed(6);

  final message =
      'SAFETRACK EMERGENCY\n'
      'Accident detected!\n'
      'Coordinates: $latitude, $longitude\n'
      'Copy the coordinates and paste them into Google Maps.';

  try {
    await _telephony.sendSms(
      to: phone,
      message: message,
      isMultipart: true,
    );

    debugPrint('Emergency SMS submitted to $phone');
    debugPrint('SMS content: $message');

    _showSnack('Accident SMS sent to $phone');
  } catch (e, stackTrace) {
    debugPrint('SMS failed: $e');
    debugPrintStack(stackTrace: stackTrace);

    _showSnack('SMS failed: $e');
  }
}

  Future<void> _callPartner() async {
    if (_partnerPhone.isEmpty) {
      _showSnack('No partner phone set — cannot call.');
      return;
    }
    try {
      await FlutterPhoneDirectCaller.callNumber(_partnerPhone);
      _showSnack('Calling $_partnerPhone...');
    } catch (e) {
      _showSnack('Call failed: $e');
    }
  }

  void _showSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final double ratio = (_totalForce / accidentThreshold).clamp(0.0, 1.0);
    final Color gaugeColor = Color.lerp(Colors.green, Colors.red, ratio)!;
    final bool isHighForce = _totalForce >= accidentThreshold;

    return Scaffold(
      appBar: AppBar(title: const Text('SafeTrack Home')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ---- Status banner ----
            Container(
              padding:
                  const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              decoration: BoxDecoration(
                color: _tracking
                    ? Colors.green.withOpacity(0.12)
                    : Colors.grey.withOpacity(0.15),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _tracking ? Icons.shield : Icons.shield_outlined,
                    color: _tracking ? Colors.green : Colors.grey,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _status,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color:
                            _tracking ? Colors.green[800] : Colors.grey[700],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // ---- Circular force gauge ----
            Center(
              child: SizedBox(
                width: 220,
                height: 220,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 220,
                      height: 220,
                      child: CircularProgressIndicator(
                        value: ratio,
                        strokeWidth: 14,
                        backgroundColor: Colors.grey.withOpacity(0.15),
                        valueColor:
                            AlwaysStoppedAnimation<Color>(gaugeColor),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _totalForce.toStringAsFixed(1),
                          style: TextStyle(
                            fontSize: 46,
                            fontWeight: FontWeight.bold,
                            color: gaugeColor,
                          ),
                        ),
                        const Text(
                          'Total Force',
                          style: TextStyle(fontSize: 14, color: Colors.grey),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Threshold: ${accidentThreshold.toStringAsFixed(0)}',
                          style: const TextStyle(
                              fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            if (isHighForce)
              const Center(
                child: Text(
                  '⚠️ Accident-level force detected!',
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            const SizedBox(height: 24),

            // ---- Location card ----
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: scheme.primaryContainer,
                  child: Icon(Icons.location_on, color: scheme.primary),
                ),
                title: Text(
                  _lastPosition == null
                      ? 'No location yet'
                      : 'Lat: ${_lastPosition!.latitude.toStringAsFixed(5)}',
                ),
                subtitle: Text(
                  _lastPosition == null
                      ? 'Start tracking to capture your location'
                      : 'Lon: ${_lastPosition!.longitude.toStringAsFixed(5)}',
                ),
              ),
            ),
            const SizedBox(height: 28),

            // ---- Start / Stop button ----
            FilledButton.icon(
              onPressed: _tracking ? _stopTracking : _startTracking,
              icon: Icon(_tracking ? Icons.stop : Icons.play_arrow),
              label: Text(_tracking ? 'Stop Tracking' : 'Start Tracking'),
              style: FilledButton.styleFrom(
                backgroundColor: _tracking ? Colors.red : Colors.green,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}