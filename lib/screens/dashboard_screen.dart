import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../bridge/android_bridge.dart';
import '../models/models.dart';
import 'settings_screen.dart';
import 'contacts_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  // State
  List<ConversationThread> _threads = [];
  AppStats _stats = AppStats.empty();
  AssistantMode _mode = AssistantMode.normal;
  bool _hasAccess = false;
  bool _isLoading = true;
  bool _isEnabled = true; // Global ON/OFF
  String _userName = 'Gopal';
  String _customModeText = ''; // User-defined custom mode text
  bool _gemmaReady = false;
  String _gemmaModel = 'none';
  String _gemmaStatus = 'Checking...';
  bool _loadingModel = false;

  // Animation
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  // Event subscription
  StreamSubscription? _eventSub;

  @override
  void initState() {
    super.initState();
    _pulseCtrl =
        AnimationController(vsync: this, duration: const Duration(seconds: 2))
          ..repeat(reverse: true);
    _pulseAnim = Tween(begin: 0.7, end: 1.0).animate(
        CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
    _init();
  }

  Future<void> _init() async {
    await AndroidBridge.startForegroundService();
    final access = await AndroidBridge.isNotificationAccessGranted();
    final mode = await AndroidBridge.getMode();
    final threads = await AndroidBridge.getConversations();
    final stats = await AndroidBridge.getStats();
    final userName = await AndroidBridge.getUserName();
    final enabled = await AndroidBridge.isEnabled();
    final customText = await AndroidBridge.getCustomModeText();
    final gemmaStatus = await AndroidBridge.getGemmaStatus();

    setState(() {
      _hasAccess = access;
      _mode = mode;
      _threads = threads;
      _stats = stats;
      _userName = userName;
      _isEnabled = enabled;
      _customModeText = customText;
      _gemmaReady = gemmaStatus['isReady'] as bool;
      _gemmaModel = gemmaStatus['modelName'] as String;
      _gemmaStatus = gemmaStatus['status'] as String;
      _isLoading = false;
    });

    // Listen to real-time events from Android
    _eventSub = AndroidBridge.eventStream.listen(_onEvent);
  }

  void _onEvent(Map<dynamic, dynamic> event) {
    final type = event['type'] as String?;
    if (type == 'newMessage' || type == 'replySent') {
      // Refresh conversation list and stats
      _refreshData();
    }
  }

  Future<void> _refreshData() async {
    final threads = await AndroidBridge.getConversations();
    final stats = await AndroidBridge.getStats();
    if (mounted) {
      setState(() {
        _threads = threads;
        _stats = stats;
      });
    }
  }

  Future<void> _setMode(AssistantMode mode) async {
    if (mode == AssistantMode.custom) {
      _showCustomModeDialog();
      return;
    }
    await AndroidBridge.setMode(mode);
    setState(() => _mode = mode);
  }

  void _showCustomModeDialog() {
    final ctrl = TextEditingController(text: _customModeText);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1A2E),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Custom Mode',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text(
              'Enter what Sir is currently doing. This will be told to contacts.',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'e.g. in a meeting, at gym, having dinner...',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: Colors.white10,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
                prefixIcon:
                    const Icon(Icons.edit_note, color: Color(0xFF7C4DFF)),
              ),
              onSubmitted: (val) {
                Navigator.pop(ctx);
                _applyCustomMode(val);
              },
            ),
            const SizedBox(height: 12),
            // Quick presets
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                'in a meeting',
                'at gym',
                'having dinner',
                'studying',
                'travelling',
                'in class',
                'praying',
                'at work',
              ].map((preset) {
                return GestureDetector(
                  onTap: () {
                    ctrl.text = preset;
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF7C4DFF).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: const Color(0xFF7C4DFF).withOpacity(0.4)),
                    ),
                    child: Text(preset,
                        style: const TextStyle(
                            color: Color(0xFF7C4DFF), fontSize: 12)),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _applyCustomMode(ctrl.text);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C4DFF),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Set Custom Mode',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _applyCustomMode(String text) async {
    if (text.trim().isEmpty) return;
    await AndroidBridge.setCustomModeText(text.trim());
    await AndroidBridge.setMode(AssistantMode.custom);
    setState(() {
      _customModeText = text.trim();
      _mode = AssistantMode.custom;
    });
  }

  Future<void> _toggleEnabled() async {
    final newVal = !_isEnabled;
    await AndroidBridge.setEnabled(newVal);
    setState(() => _isEnabled = newVal);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(newVal ? '✅ AutoPA is now ON' : '⏸ AutoPA is paused'),
        backgroundColor: newVal ? const Color(0xFF00C853) : Colors.orange,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ));
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _eventSub?.cancel();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF7C4DFF)))
          : RefreshIndicator(
              color: const Color(0xFF7C4DFF),
              onRefresh: _refreshData,
              child: CustomScrollView(
                slivers: [
                  _buildAppBar(),
                  if (!_hasAccess) _buildAccessBanner(),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        const SizedBox(height: 4),
                        _buildStatusCard(),
                        const SizedBox(height: 20),
                        _buildModeSelector(),
                        const SizedBox(height: 20),
                        _buildGemmaCard(),
                        const SizedBox(height: 24),
                        _buildSectionHeader('Conversations', _threads.length),
                        const SizedBox(height: 10),
                        if (_threads.isEmpty) _buildEmptyState(),
                        ..._threads.map(_buildThreadCard),
                        const SizedBox(height: 40),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Contacts whitelist button
          FloatingActionButton.small(
            heroTag: 'contacts',
            onPressed: () async {
              final senders = _threads.map((t) => t.sender).toList();
              await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => ContactsScreen(knownSenders: senders)),
              );
            },
            backgroundColor: const Color(0xFF1A1A2E),
            child: const Icon(Icons.people, color: Color(0xFF7C4DFF)),
          ),
          const SizedBox(height: 8),
          // Settings button
          FloatingActionButton.small(
            heroTag: 'settings',
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const SettingsScreen())),
            backgroundColor: const Color(0xFF1A1A2E),
            child: const Icon(Icons.settings, color: Colors.white54),
          ),
          const SizedBox(height: 12),
          // Power ON/OFF (main FAB)
          FloatingActionButton.extended(
            heroTag: 'power',
            onPressed: _toggleEnabled,
            backgroundColor:
                _isEnabled ? const Color(0xFF00C853) : Colors.orange,
            icon: Icon(
                _isEnabled ? Icons.power_settings_new : Icons.pause_circle,
                color: Colors.white),
            label: Text(
              _isEnabled ? 'AutoPA ON' : 'Paused',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // ── App Bar ───────────────────────────────────────────────────────────────

  Widget _buildAppBar() {
    return SliverAppBar(
      expandedHeight: 100,
      floating: false,
      pinned: true,
      backgroundColor: const Color(0xFF0D0D1A),
      elevation: 0,
      flexibleSpace: FlexibleSpaceBar(
        titlePadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: Row(
          children: [
            ScaleTransition(
              scale: _pulseAnim,
              child: Container(
                width: 10, height: 10,
                decoration: BoxDecoration(
                  color: _hasAccess ? const Color(0xFF00E676) : Colors.red,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: (_hasAccess
                              ? const Color(0xFF00E676)
                              : Colors.red)
                          .withOpacity(0.6),
                      blurRadius: 10,
                    )
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Text('AutoPA',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white)),
          ],
        ),
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0x4D7C4DFF), Color(0xFF0D0D1A)],
            ),
          ),
        ),
      ),
    );
  }

  // ── Access Banner ─────────────────────────────────────────────────────────

  Widget _buildAccessBanner() {
    return SliverToBoxAdapter(
      child: GestureDetector(
        onTap: AndroidBridge.openNotificationSettings,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.orange.withOpacity(0.15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.orange.withOpacity(0.5)),
          ),
          child: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Tap to grant Notification Access so AutoPA can read and reply to messages.',
                  style: TextStyle(color: Colors.orange, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Status Card ───────────────────────────────────────────────────────────

  Widget _buildStatusCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: _isEnabled
              ? [const Color(0xFF7C4DFF), const Color(0xFF3D5AFE)]
              : [const Color(0xFF2A2A2A), const Color(0xFF1A1A2E)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: (_isEnabled
                    ? const Color(0xFF7C4DFF)
                    : Colors.orange)
                .withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
        border: _isEnabled
            ? null
            : Border.all(color: Colors.orange.withOpacity(0.5), width: 1.5),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hello, $_userName 👋',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  _isEnabled
                      ? (_hasAccess ? '🟢 AutoPA is active' : '⚠️ Access required')
                      : '⏸ AutoPA is paused — tap the button to resume',
                  style: TextStyle(
                      color: Colors.white.withOpacity(0.8), fontSize: 13),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _statChip('${_stats.repliedToday}', 'Replied today'),
                    const SizedBox(width: 20),
                    _statChip('${_stats.importantToday}', 'Important'),
                    const SizedBox(width: 20),
                    _statChip('${_threads.length}', 'Threads'),
                  ],
                ),
              ],
            ),
          ),
          AnimatedOpacity(
            opacity: _isEnabled ? 1.0 : 0.3,
            duration: const Duration(milliseconds: 400),
            child: const Icon(Icons.smart_toy_rounded,
                size: 64, color: Colors.white24),
          ),
        ],
      ),
    );
  }

  Widget _statChip(String val, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(val,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold)),
        Text(label,
            style:
                TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 10)),
      ],
    );
  }

  // ── Gemma AI Status Card ────────────────────────────────────────────────

  Widget _buildGemmaCard() {
    final color = _gemmaReady ? const Color(0xFF00C853) : Colors.orange;
    final icon = _gemmaReady ? Icons.psychology : Icons.psychology_outlined;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _gemmaReady ? 'Gemma AI Active' : 'Gemma AI Not Loaded',
                  style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 15),
                ),
              ),
              if (!_gemmaReady && !_loadingModel)
                SizedBox(
                  height: 32,
                  child: ElevatedButton.icon(
                    onPressed: _pickModelFile,
                    icon: const Icon(Icons.file_open, size: 16, color: Colors.white),
                    label: const Text('Select Model',
                        style: TextStyle(color: Colors.white, fontSize: 12)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF7C4DFF),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
              if (_loadingModel)
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Color(0xFF7C4DFF)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _gemmaReady
                ? 'Model: $_gemmaModel \u2022 Using Gemma for intelligent replies'
                : 'Using heuristic replies. Load Gemma model for AI-powered responses.',
            style: TextStyle(color: color.withOpacity(0.8), fontSize: 11),
          ),
          if (!_gemmaReady) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('How to load Gemma:',
                      style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                  SizedBox(height: 4),
                  Text(
                    '1. Open Edge Gallery app\n'
                    '2. Go to model \u2192 tap \u22ee menu \u2192 Export/Share\n'
                    '3. Save the .bin file to Downloads\n'
                    '4. Tap "Select Model" above and pick the file',
                    style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickModelFile() async {
    setState(() => _loadingModel = true);
    try {
      final result = await AndroidBridge.pickModelFile();
      if (result['success'] == true) {
        setState(() {
          _gemmaReady = true;
          _gemmaModel = result['modelName'] as String;
          _gemmaStatus = result['status'] as String;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('\u2705 Gemma model loaded: ${result['modelName']}'),
              backgroundColor: const Color(0xFF00C853),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        final error = result['error'] ?? 'Unknown error';
        if (mounted && error != 'File selection cancelled') {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('\u274C Failed: $error'),
              backgroundColor: Colors.redAccent,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
    setState(() => _loadingModel = false);
  }

  // ── Mode Selector ─────────────────────────────────────────────────────────

  Widget _buildModeSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader('Mode', null),
        const SizedBox(height: 10),
        if (_mode == AssistantMode.custom && _customModeText.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF7C4DFF).withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF7C4DFF).withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.edit_note, color: Color(0xFF7C4DFF), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Sir is currently: $_customModeText',
                      style: const TextStyle(color: Color(0xFF7C4DFF), fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Row(
          children: AssistantMode.values.map((m) {
            final selected = _mode == m;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: GestureDetector(
                  onTap: () => _setMode(m),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFF7C4DFF)
                          : const Color(0xFF1A1A2E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected
                            ? const Color(0xFF7C4DFF)
                            : Colors.white12,
                      ),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                  color: const Color(0xFF7C4DFF)
                                      .withOpacity(0.4),
                                  blurRadius: 12)
                            ]
                          : [],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(m.emoji,
                            style: const TextStyle(fontSize: 18)),
                        const SizedBox(height: 4),
                        Text(m.label,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ── Section Header ────────────────────────────────────────────────────────

  Widget _buildSectionHeader(String title, int? count) {
    return Row(
      children: [
        Text(title.toUpperCase(),
            style: const TextStyle(
                color: Colors.white54,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2)),
        if (count != null) ...
          [
            const SizedBox(width: 8),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF7C4DFF).withOpacity(0.3),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('$count',
                  style: const TextStyle(
                      color: Color(0xFF7C4DFF),
                      fontSize: 11,
                      fontWeight: FontWeight.bold)),
            )
          ],
      ],
    );
  }

  // ── Empty State ───────────────────────────────────────────────────────────

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: const Column(
        children: [
          Icon(Icons.chat_bubble_outline,
              size: 60, color: Colors.white12),
          SizedBox(height: 16),
          Text('No conversations yet',
              style: TextStyle(color: Colors.white38, fontSize: 16)),
          SizedBox(height: 6),
          Text(
            'Send a WhatsApp message to this device\nand AutoPA will handle it automatically.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white24, fontSize: 13),
          ),
        ],
      ),
    );
  }

  // ── Thread Card ───────────────────────────────────────────────────────────

  Widget _buildThreadCard(ConversationThread t) {
    final isImportant = t.importance == 'IMPORTANT';
    final time = _formatTime(t.lastTimestamp);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: t.isVip
              ? const Color(0xFFFFD700).withOpacity(0.4)
              : isImportant
                  ? Colors.orangeAccent.withOpacity(0.4)
                  : Colors.white10,
          width: 1,
        ),
      ),
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        leading: Stack(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor:
                  const Color(0xFF7C4DFF).withOpacity(0.2),
              child: Text(
                t.sender.isNotEmpty ? t.sender[0].toUpperCase() : '?',
                style: const TextStyle(
                    color: Color(0xFF7C4DFF),
                    fontWeight: FontWeight.bold,
                    fontSize: 18),
              ),
            ),
            if (t.isVip)
              const Positioned(
                right: 0, bottom: 0,
                child: Text('⭐', style: TextStyle(fontSize: 12)),
              ),
          ],
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(t.sender,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600)),
            ),
            if (isImportant)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.orangeAccent.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                      color: Colors.orangeAccent.withOpacity(0.5)),
                ),
                child: const Text('URGENT',
                    style: TextStyle(
                        color: Colors.orangeAccent,
                        fontSize: 9,
                        fontWeight: FontWeight.bold)),
              ),
            if (t.isMuted)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(Icons.volume_off,
                    size: 14, color: Colors.white38),
              ),
            const SizedBox(width: 6),
            Text(time,
                style:
                    const TextStyle(color: Colors.white38, fontSize: 11)),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(t.lastMessage,
                style:
                    const TextStyle(color: Colors.white54, fontSize: 12),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            if (t.autoReplied > 0) ...
              [
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.smart_toy_rounded,
                        size: 11, color: Color(0xFF7C4DFF)),
                    const SizedBox(width: 4),
                    Text(
                      'AutoPA replied ${t.autoReplied}× · ${t.style} mode',
                      style: const TextStyle(
                          color: Color(0xFF7C4DFF), fontSize: 11),
                    ),
                  ],
                ),
              ],
          ],
        ),
        onLongPress: () => _showContactOptions(t),
      ),
    );
  }

  void _showContactOptions(ConversationThread t) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A2E),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _ContactRuleSheet(
        thread: t,
        onSave: (updated) async {
          await AndroidBridge.setContactRule(
            threadKey: updated.threadKey,
            isVip: updated.isVip,
            isMuted: updated.isMuted,
            style: updated.style,
          );
          _refreshData();
        },
      ),
    );
  }

  String _formatTime(int timestamp) {
    if (timestamp == 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final now = DateTime.now();
    if (now.difference(dt).inDays == 0) {
      return DateFormat('HH:mm').format(dt);
    } else if (now.difference(dt).inDays == 1) {
      return 'Yesterday';
    }
    return DateFormat('dd/MM').format(dt);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Contact Rule Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────

class _ContactRuleSheet extends StatefulWidget {
  final ConversationThread thread;
  final ValueChanged<ConversationThread> onSave;
  const _ContactRuleSheet({required this.thread, required this.onSave});

  @override
  State<_ContactRuleSheet> createState() => _ContactRuleSheetState();
}

class _ContactRuleSheetState extends State<_ContactRuleSheet> {
  late bool _isVip;
  late bool _isMuted;
  late String _style;

  @override
  void initState() {
    super.initState();
    _isVip = widget.thread.isVip;
    _isMuted = widget.thread.isMuted;
    _style = widget.thread.style;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor:
                    const Color(0xFF7C4DFF).withOpacity(0.2),
                child: Text(
                  widget.thread.sender[0].toUpperCase(),
                  style: const TextStyle(color: Color(0xFF7C4DFF)),
                ),
              ),
              const SizedBox(width: 12),
              Text(widget.thread.sender,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 18)),
            ],
          ),
          const SizedBox(height: 24),
          _SwitchRow(
            icon: Icons.star_rounded,
            label: 'VIP Contact',
            subtitle: 'Voice alerts + priority handling',
            value: _isVip,
            color: const Color(0xFFFFD700),
            onChanged: (v) => setState(() => _isVip = v),
          ),
          _SwitchRow(
            icon: Icons.volume_off,
            label: 'Mute',
            subtitle: 'AutoPA will not reply to this contact',
            value: _isMuted,
            color: Colors.red,
            onChanged: (v) => setState(() => _isMuted = v),
          ),
          const SizedBox(height: 12),
          const Text('Reply Style',
              style: TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                  fontSize: 13)),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final s in ['friendly', 'formal', 'brief'])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: GestureDetector(
                      onTap: () => setState(() => _style = s),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _style == s
                              ? const Color(0xFF7C4DFF)
                              : Colors.white10,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          s[0].toUpperCase() + s.substring(1),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                widget.onSave(widget.thread.copyWith(
                    isVip: _isVip, isMuted: _isMuted, style: _style));
                Navigator.pop(context);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7C4DFF),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Save Rules',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final bool value;
  final Color color;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.value,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w500)),
                Text(subtitle,
                    style: const TextStyle(
                        color: Colors.white38, fontSize: 11)),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: color,
          ),
        ],
      ),
    );
  }
}
