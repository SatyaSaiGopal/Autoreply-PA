import 'package:flutter/material.dart';
import '../bridge/android_bridge.dart';
import '../models/models.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _nameCtrl = TextEditingController();
  bool _loading = true;
  String _userName = '';
  AssistantMode _mode = AssistantMode.normal;
  
  // Gemma State
  bool _gemmaReady = false;
  String _gemmaModelName = 'checking...';
  String _gemmaStatus = 'Loading status...';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final name = await AndroidBridge.getUserName();
    final mode = await AndroidBridge.getMode();
    final gemma = await AndroidBridge.getGemmaStatus();
    _nameCtrl.text = name;
    setState(() {
      _userName = name;
      _mode = mode;
      _gemmaReady = gemma['isReady'] ?? false;
      _gemmaModelName = gemma['modelName'] ?? 'none';
      _gemmaStatus = gemma['status'] ?? 'Unknown';
      _loading = false;
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      appBar: AppBar(
        title: const Text('Settings',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF0D0D1A),
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF7C4DFF)))
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _sectionHeader('Profile'),
                _card([
                  _settingRow(
                    icon: Icons.person_rounded,
                    label: 'Your Name',
                    child: SizedBox(
                      width: 140,
                      child: TextField(
                        controller: _nameCtrl,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 14),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          hintText: 'Enter your name',
                          hintStyle: TextStyle(color: Colors.white38),
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        textAlign: TextAlign.end,
                        onSubmitted: (val) async {
                          if (val.trim().isNotEmpty) {
                            await AndroidBridge.setUserName(val.trim());
                            setState(() => _userName = val.trim());
                            _showSnack('Name updated!');
                          }
                        },
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 20),
                _sectionHeader('Assistant Mode'),
                _card([
                  for (final m in AssistantMode.values) ...
                    [
                      _settingRow(
                        icon: _modeIcon(m),
                        label: '${m.emoji} ${m.label}',
                        child: m == _mode
                            ? const Icon(Icons.check_circle_rounded,
                                color: Color(0xFF7C4DFF), size: 20)
                            : null,
                        onTap: () async {
                          await AndroidBridge.setMode(m);
                          setState(() => _mode = m);
                          _showSnack('Mode set to ${m.label}');
                        },
                      ),
                      if (m != AssistantMode.values.last)
                        const Divider(
                            color: Colors.white10, height: 1, indent: 52),
                    ],
                ]),
                const SizedBox(height: 20),
                _sectionHeader('Permissions'),
                _card([
                  _settingRow(
                    icon: Icons.notifications_active_rounded,
                    label: 'Notification Access',
                    subtitle: 'Required for message interception',
                    child: const Icon(Icons.chevron_right,
                        color: Colors.white38),
                    onTap: AndroidBridge.openNotificationSettings,
                  ),
                ]),
                const SizedBox(height: 20),
                _sectionHeader('About'),
                _card([
                  _settingRow(
                    icon: Icons.smart_toy_rounded,
                    label: 'AI Engine',
                    child: const Text('MediaPipe (TFLite)',
                        style: TextStyle(
                            color: Color(0xFF00E5FF), fontSize: 13)),
                  ),
                  const Divider(color: Colors.white10, height: 1, indent: 52),
                  _settingRow(
                    icon: Icons.file_present_rounded,
                    label: 'Gemma Model',
                    subtitle: _gemmaStatus,
                    child: ElevatedButton(
                      onPressed: _pickGemmaModel,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF7C4DFF).withOpacity(0.2),
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      child: Text(_gemmaReady ? 'Change' : 'Select Model', 
                        style: const TextStyle(color: Color(0xFF7C4DFF), fontSize: 12)),
                    ),
                  ),
                  const Divider(color: Colors.white10, height: 1, indent: 52),
                  _settingRow(
                    icon: Icons.security,
                    label: 'Privacy',
                    child: const Text('100% On-Device',
                        style: TextStyle(
                            color: Color(0xFF00E676), fontSize: 13)),
                  ),
                  const Divider(color: Colors.white10, height: 1, indent: 52),
                  _settingRow(
                    icon: Icons.info_outline,
                    label: 'Version',
                    child: const Text('1.0.0',
                        style: TextStyle(
                            color: Colors.white38, fontSize: 13)),
                  ),
                ]),
                const SizedBox(height: 40),
              ],
            ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(title.toUpperCase(),
          style: const TextStyle(
              color: Colors.white38,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2)),
    );
  }

  Widget _card(List<Widget> children) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(children: children),
    );
  }

  Widget _settingRow({
    required IconData icon,
    required String label,
    String? subtitle,
    Widget? child,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF7C4DFF), size: 20),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                          fontSize: 14)),
                  if (subtitle != null)
                    Text(subtitle,
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 11)),
                ],
              ),
            ),
            if (child != null) child,
          ],
        ),
      ),
    );
  }

  Future<void> _pickGemmaModel() async {
    setState(() {
      _gemmaStatus = 'Waiting for selection...';
    });
    final result = await AndroidBridge.pickModelFile();
    if (result['success'] == true) {
      _showSnack('Model loaded: ${result['modelName']}');
    } else {
      _showSnack(result['error'] ?? 'Failed to load model');
    }
    _load(); // Refresh status
  }

  IconData _modeIcon(AssistantMode m) {
    switch (m) {
      case AssistantMode.normal: return Icons.person_rounded;
      case AssistantMode.busy: return Icons.work_rounded;
      case AssistantMode.sleeping: return Icons.bedtime_rounded;
      case AssistantMode.driving: return Icons.directions_car_rounded;
      case AssistantMode.custom: return Icons.edit_note_rounded;
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: const Color(0xFF7C4DFF),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      duration: const Duration(seconds: 2),
    ));
  }
}
