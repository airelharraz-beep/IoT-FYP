import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/database_service.dart';
import 'setting_screen.dart';

/// Opens a coordinate in Google Maps. Shared by both tabs.
Future<void> _openInMaps(
    BuildContext context, double lat, double lon) async {
  final uri = Uri.parse('https://maps.google.com/?q=$lat,$lon');
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps.')),
      );
    }
  }
}

/// A single row used by both tabs. Tap it to open Google Maps.
class _RecordTile extends StatelessWidget {
  final String time;
  final double latitude;
  final double longitude;
  final String status;

  const _RecordTile({
    required this.time,
    required this.latitude,
    required this.longitude,
    required this.status,
  });

  @override
  Widget build(BuildContext context) {
    final isAccident = status == 'Accident';
    return ListTile(
      leading: Icon(
        isAccident ? Icons.warning : Icons.location_on,
        color: isAccident ? Colors.red : Colors.blue,
      ),
      title: Text(
        '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}',
      ),
      subtitle: Text(time),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            status,
            style: TextStyle(
              color: isAccident ? Colors.red : Colors.green,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.map, size: 18, color: Colors.grey),
        ],
      ),
      onTap: () => _openInMaps(context, latitude, longitude),
    );
  }
}

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('History'),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(icon: Icon(Icons.person), text: 'Me'),
              Tab(icon: Icon(Icons.people), text: 'Partner'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _MyHistoryTab(),
            _PartnerHistoryTab(),
          ],
        ),
      ),
    );
  }
}

/// ---------------- ME TAB (local SQLite) ----------------
class _MyHistoryTab extends StatefulWidget {
  const _MyHistoryTab();

  @override
  State<_MyHistoryTab> createState() => _MyHistoryTabState();
}

class _MyHistoryTabState extends State<_MyHistoryTab>
    with AutomaticKeepAliveClientMixin {
  late Future<List<TrackingRecord>> _future;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    setState(() {
      _future = DatabaseService.instance.getAllRecords();
    });
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear my history?'),
        content: const Text('This deletes all of your saved records.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await DatabaseService.instance.clearAll();
      _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('History cleared')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh'),
              ),
              TextButton.icon(
                onPressed: _confirmClear,
                icon: const Icon(Icons.delete),
                label: const Text('Clear'),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<TrackingRecord>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text('Error: ${snapshot.error}'));
              }
              final records = snapshot.data ?? [];
              if (records.isEmpty) {
                return const Center(
                  child: Text(
                    'No history yet.\nStart tracking on the Home screen.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16),
                  ),
                );
              }
              return ListView.separated(
                itemCount: records.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final r = records[index];
                  return _RecordTile(
                    time: r.time,
                    latitude: r.latitude,
                    longitude: r.longitude,
                    status: r.status,
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

/// ---------------- PARTNER TAB (Firebase history) ----------------
class _PartnerHistoryTab extends StatefulWidget {
  const _PartnerHistoryTab();

  @override
  State<_PartnerHistoryTab> createState() => _PartnerHistoryTabState();
}

class _PartnerHistoryTabState extends State<_PartnerHistoryTab>
    with AutomaticKeepAliveClientMixin {
  bool _loading = true;
  String _partnerId = '';
  List<Map<String, dynamic>> _records = [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);

    final prefs = await SharedPreferences.getInstance();
    _partnerId = prefs.getString(SettingsKeys.partnerId) ?? '';

    if (_partnerId.isEmpty) {
      setState(() {
        _loading = false;
        _records = [];
      });
      return;
    }

    try {
      final snapshot =
          await FirebaseDatabase.instance.ref('$_partnerId/history').get();

      final List<Map<String, dynamic>> list = [];
      if (snapshot.exists && snapshot.value is Map) {
        final data = Map<dynamic, dynamic>.from(snapshot.value as Map);
        data.forEach((key, value) {
          if (value is Map) {
            final m = Map<dynamic, dynamic>.from(value);
            list.add({
              'time': m['time']?.toString() ?? '',
              'latitude': (m['latitude'] as num?)?.toDouble() ?? 0.0,
              'longitude': (m['longitude'] as num?)?.toDouble() ?? 0.0,
              'status': m['status']?.toString() ?? '',
            });
          }
        });
      }

      // Newest first (time format yyyy-MM-dd HH:mm:ss sorts correctly as text).
      list.sort(
          (a, b) => (b['time'] as String).compareTo(a['time'] as String));

      setState(() {
        _records = list;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading partner history: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_partnerId.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No Partner ID set.\nGo to Settings and enter a Partner ID.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16),
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh'),
              ),
            ],
          ),
        ),
        Expanded(
          child: _records.isEmpty
              ? const Center(
                  child: Text(
                    'No partner history yet.\nYour partner needs to start tracking.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16),
                  ),
                )
              : ListView.separated(
                  itemCount: _records.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final r = _records[index];
                    return _RecordTile(
                      time: r['time'] as String,
                      latitude: r['latitude'] as double,
                      longitude: r['longitude'] as double,
                      status: r['status'] as String,
                    );
                  },
                ),
        ),
      ],
    );
  }
}