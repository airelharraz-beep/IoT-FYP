import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';

class SensorScreen extends StatefulWidget {
  const SensorScreen({super.key});

  @override
  State<SensorScreen> createState() => _SensorScreenState();
}

class _SensorScreenState extends State<SensorScreen> {
  double _x = 0;
  double _y = 0;
  double _z = 0;
  StreamSubscription<AccelerometerEvent>? _subscription;

  @override
  void initState() {
    super.initState();
    // Listen to the accelerometer stream and update the display.
    _subscription = accelerometerEventStream().listen((event) {
      if (!mounted) return;
      setState(() {
        _x = event.x;
        _y = event.y;
        _z = event.z;
      });
    });
  }

  @override
  void dispose() {
    // Always cancel the stream to avoid leaks.
    _subscription?.cancel();
    super.dispose();
  }

  /// Total force = magnitude of the (x, y, z) acceleration vector.
  double get _totalForce => sqrt(_x * _x + _y * _y + _z * _z);

  @override
  Widget build(BuildContext context) {
    final bool isHighForce = _totalForce >= 40;
    final double ratio = (_totalForce / 40).clamp(0.0, 1.0);
    final Color forceColor = Color.lerp(Colors.green, Colors.red, ratio)!;

    return Scaffold(
      appBar: AppBar(title: const Text('Sensor')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
                  'Live accelerometer',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.grey,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ---- Axis bars ----
            _AxisBar(label: 'X', value: _x, color: Colors.red),
            const SizedBox(height: 12),
            _AxisBar(label: 'Y', value: _y, color: Colors.green),
            const SizedBox(height: 12),
            _AxisBar(label: 'Z', value: _z, color: Colors.blue),
            const SizedBox(height: 24),

            // ---- Total force card ----
            Card(
              color: isHighForce ? Colors.red.shade50 : null,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Text(
                      'Total Force',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _totalForce.toStringAsFixed(2),
                      style: TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.bold,
                        color: forceColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 10,
                        backgroundColor: Colors.grey.withOpacity(0.2),
                        valueColor:
                            AlwaysStoppedAnimation<Color>(forceColor),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isHighForce
                          ? '⚠️ Above accident threshold (40)'
                          : 'Threshold: 40',
                      style: TextStyle(
                        color: isHighForce ? Colors.red : Colors.grey,
                        fontWeight: isHighForce
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A live bar showing one accelerometer axis.
class _AxisBar extends StatelessWidget {
  final String label;
  final double value;
  final Color color;

  const _AxisBar({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    // Accelerometer values are typically within about ±20 m/s².
    final double ratio = (value.abs() / 20).clamp(0.0, 1.0);

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: color,
              child: Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 10,
                  backgroundColor: Colors.grey.withOpacity(0.15),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            ),
            const SizedBox(width: 16),
            SizedBox(
              width: 64,
              child: Text(
                value.toStringAsFixed(2),
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}