import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shared keys so every screen reads/writes the same settings.
class SettingsKeys {
  static const String myUserId = 'myUserId';
  static const String partnerId = 'partnerId';
  static const String partnerPhone = 'partnerPhone';
}

class SettingScreen extends StatefulWidget {
  const SettingScreen({super.key});

  @override
  State<SettingScreen> createState() => _SettingScreenState();
}

class _SettingScreenState extends State<SettingScreen> {
  final _myUserIdController = TextEditingController();
  final _partnerIdController = TextEditingController();
  final _partnerPhoneController = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _myUserIdController.dispose();
    _partnerIdController.dispose();
    _partnerPhoneController.dispose();
    super.dispose();
  }

  /// Load any previously saved settings into the text fields.
  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _myUserIdController.text = prefs.getString(SettingsKeys.myUserId) ?? '';
      _partnerIdController.text = prefs.getString(SettingsKeys.partnerId) ?? '';
      _partnerPhoneController.text =
          prefs.getString(SettingsKeys.partnerPhone) ?? '';
      _loading = false;
    });
  }

  /// Save the current field values to the device.
  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        SettingsKeys.myUserId, _myUserIdController.text.trim());
    await prefs.setString(
        SettingsKeys.partnerId, _partnerIdController.text.trim());
    await prefs.setString(
        SettingsKeys.partnerPhone, _partnerPhoneController.text.trim());

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.white),
            SizedBox(width: 8),
            Text('Settings saved'),
          ],
        ),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String helper,
    required IconData icon,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        prefixIcon: Icon(icon),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ---- Info card ----
                  Card(
                    color: scheme.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline,
                              color: scheme.onPrimaryContainer),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Your "My User ID" identifies this phone. '
                              'Set "Partner ID" to your partner\'s User ID so '
                              'you can see each other. Partner Phone receives '
                              'the accident SMS + call.',
                              style: TextStyle(
                                color: scheme.onPrimaryContainer,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ---- Fields ----
                  _buildField(
                    controller: _myUserIdController,
                    label: 'My User ID',
                    helper: 'Your own ID used in Firebase',
                    icon: Icons.badge,
                  ),
                  const SizedBox(height: 16),
                  _buildField(
                    controller: _partnerIdController,
                    label: 'Partner ID',
                    helper: 'The ID you track on the Map screen',
                    icon: Icons.people,
                  ),
                  const SizedBox(height: 16),
                  _buildField(
                    controller: _partnerPhoneController,
                    label: 'Partner Phone',
                    helper: 'Number that receives the SMS alert + call',
                    icon: Icons.phone,
                    keyboardType: TextInputType.phone,
                  ),
                  const SizedBox(height: 28),

                  // ---- Save button ----
                  FilledButton.icon(
                    onPressed: _saveSettings,
                    icon: const Icon(Icons.save),
                    label: const Text('Save Settings'),
                  ),
                ],
              ),
            ),
    );
  }
}