import 'package:flutter/material.dart';
import '../bridge/android_bridge.dart';
import '../models/models.dart';

/// Contact Whitelist Screen
/// - Empty list = monitor ALL contacts (default but unknown numbers always active)
/// - Non-empty = only monitor listed contacts + unknown numbers
class ContactsScreen extends StatefulWidget {
  final List<String> knownSenders;
  const ContactsScreen({super.key, this.knownSenders = const []});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  List<AllowedContact> _contacts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final contacts = await AndroidBridge.getAllowedContacts();
    setState(() {
      _contacts = contacts;
      _loading = false;
    });
  }

  Future<void> _addContact(String name) async {
    if (name.trim().isEmpty) return;
    // Avoid duplicates
    if (_contacts.any((c) => c.name.toLowerCase() == name.trim().toLowerCase())) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('"${name.trim()}" is already in the list'),
            backgroundColor: Colors.orange,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    await AndroidBridge.addAllowedContact(name.trim());
    await _load();
  }

  Future<void> _removeContact(String name) async {
    await AndroidBridge.removeAllowedContact(name);
    await _load();
  }

  // ── Phone Book Picker ───────────────────────────────────────────────────
  void _showPhoneBookPicker() async {
    // Show loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: Color(0xFF7C4DFF)),
      ),
    );

    final phoneContacts = await AndroidBridge.getPhoneContacts();
    if (!mounted) return;
    Navigator.pop(context); // dismiss loading

    if (phoneContacts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No contacts found. Grant contact permission in Settings.'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Filter out already-added contacts
    final existing = _contacts.map((c) => c.name.toLowerCase()).toSet();
    final available = phoneContacts
        .where((c) => !existing.contains(c['name']!.toLowerCase()))
        .toList();

    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('All your phone contacts are already added!'),
          backgroundColor: Color(0xFF00C853),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Show contact picker bottom sheet
    final selected = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1A2E),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => _PhoneBookPickerSheet(contacts: available),
    );

    if (selected != null && selected.isNotEmpty) {
      for (final name in selected) {
        await _addContact(name);
      }
    }
  }

  // ── Manual Add ──────────────────────────────────────────────────────────
  void _showManualAddDialog() {
    final ctrl = TextEditingController();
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
            const Text('Add Contact Manually',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text(
              'Enter the contact name exactly as it appears in WhatsApp notifications.',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'e.g. Rahul Kumar',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: Colors.white10,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
                prefixIcon:
                    const Icon(Icons.person, color: Color(0xFF7C4DFF)),
              ),
              onSubmitted: (val) {
                Navigator.pop(ctx);
                _addContact(val);
              },
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _addContact(ctrl.text);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C4DFF),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Add Contact',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      appBar: AppBar(
        title: const Text('Monitored Contacts',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF0D0D1A),
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Phone book picker (primary)
          FloatingActionButton.extended(
            heroTag: 'phonebook',
            onPressed: _showPhoneBookPicker,
            backgroundColor: const Color(0xFF7C4DFF),
            icon: const Icon(Icons.contacts, color: Colors.white),
            label: const Text('From Phone Book',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 10),
          // Manual add
          FloatingActionButton.small(
            heroTag: 'manual',
            onPressed: _showManualAddDialog,
            backgroundColor: const Color(0xFF1A1A2E),
            child: const Icon(Icons.edit, color: Colors.white54),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF7C4DFF)))
          : Column(
              children: [
                // Info banner
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _contacts.isEmpty
                        ? const Color(0xFF00E676).withOpacity(0.08)
                        : const Color(0xFF7C4DFF).withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: _contacts.isEmpty
                            ? const Color(0xFF00E676).withOpacity(0.3)
                            : const Color(0xFF7C4DFF).withOpacity(0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _contacts.isEmpty
                            ? Icons.group_rounded
                            : Icons.filter_list_rounded,
                        color: _contacts.isEmpty
                            ? const Color(0xFF00E676)
                            : const Color(0xFF7C4DFF),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _contacts.isEmpty
                              ? 'Monitoring ALL contacts. Unknown numbers are always active. Add contacts below to restrict.'
                              : 'Auto-reply active for ${_contacts.length} contact${_contacts.length == 1 ? '' : 's'} + all unknown numbers.',
                          style: TextStyle(
                              color: _contacts.isEmpty
                                  ? const Color(0xFF00E676)
                                  : const Color(0xFF7C4DFF),
                              fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                if (_contacts.isEmpty)
                  Expanded(
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.people_outline,
                              size: 72, color: Colors.white12),
                          const SizedBox(height: 16),
                          const Text('No contacts added',
                              style: TextStyle(
                                  color: Colors.white38, fontSize: 16)),
                          const SizedBox(height: 6),
                          const Text(
                            'AutoPA currently replies to everyone.\nTap "From Phone Book" to select specific contacts.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: Colors.white24, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                      itemCount: _contacts.length,
                      itemBuilder: (_, i) {
                        final c = _contacts[i];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A1A2E),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: ListTile(
                            leading: CircleAvatar(
                              radius: 22,
                              backgroundColor:
                                  const Color(0xFF7C4DFF).withOpacity(0.15),
                              child: Text(
                                c.name.isNotEmpty
                                    ? c.name[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                    color: Color(0xFF7C4DFF),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16),
                              ),
                            ),
                            title: Text(c.name,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w500)),
                            subtitle: const Text('Auto-reply enabled',
                                style: TextStyle(
                                    color: Color(0xFF00E676), fontSize: 11)),
                            trailing: IconButton(
                              icon: const Icon(Icons.remove_circle_outline,
                                  color: Colors.redAccent, size: 22),
                              onPressed: () => _confirmRemove(c.name),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
    );
  }

  void _confirmRemove(String name) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('Remove Contact',
            style: TextStyle(color: Colors.white)),
        content: Text(
          'Remove "$name" from the whitelist?\nAutoPA will no longer auto-reply to this contact.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel',
                  style: TextStyle(color: Colors.white54))),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _removeContact(name);
            },
            child: const Text('Remove',
                style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }
}

// ── Phone Book Multi-Select Picker ──────────────────────────────────────────

class _PhoneBookPickerSheet extends StatefulWidget {
  final List<Map<String, String>> contacts;
  const _PhoneBookPickerSheet({required this.contacts});

  @override
  State<_PhoneBookPickerSheet> createState() => _PhoneBookPickerSheetState();
}

class _PhoneBookPickerSheetState extends State<_PhoneBookPickerSheet> {
  final Set<String> _selected = {};
  String _search = '';

  List<Map<String, String>> get _filtered => _search.isEmpty
      ? widget.contacts
      : widget.contacts
          .where((c) =>
              c['name']!.toLowerCase().contains(_search.toLowerCase()) ||
              c['number']!.contains(_search))
          .toList();

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      expand: false,
      builder: (ctx, scrollCtrl) => Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Select Contacts',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold)),
                ),
                if (_selected.isNotEmpty)
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, _selected.toList()),
                    child: Text('Add ${_selected.length}',
                        style: const TextStyle(
                            color: Color(0xFF7C4DFF),
                            fontWeight: FontWeight.bold,
                            fontSize: 16)),
                  ),
              ],
            ),
          ),
          // Search
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
            child: TextField(
              style: const TextStyle(color: Colors.white),
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText: 'Search contacts...',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: Colors.white10,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
                prefixIcon:
                    const Icon(Icons.search, color: Colors.white38),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          // Contact list
          Expanded(
            child: ListView.builder(
              controller: scrollCtrl,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _filtered.length,
              itemBuilder: (_, i) {
                final c = _filtered[i];
                final name = c['name']!;
                final number = c['number'] ?? '';
                final isSelected = _selected.contains(name);
                return Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF7C4DFF).withOpacity(0.12)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ListTile(
                    onTap: () {
                      setState(() {
                        if (isSelected) {
                          _selected.remove(name);
                        } else {
                          _selected.add(name);
                        }
                      });
                    },
                    leading: CircleAvatar(
                      radius: 20,
                      backgroundColor: isSelected
                          ? const Color(0xFF7C4DFF)
                          : Colors.white12,
                      child: isSelected
                          ? const Icon(Icons.check,
                              color: Colors.white, size: 20)
                          : Text(
                              name.isNotEmpty ? name[0].toUpperCase() : '?',
                              style: const TextStyle(
                                  color: Colors.white70,
                                  fontWeight: FontWeight.bold),
                            ),
                    ),
                    title: Text(name,
                        style: TextStyle(
                            color: isSelected
                                ? Colors.white
                                : Colors.white70,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.normal)),
                    subtitle: number.isNotEmpty
                        ? Text(number,
                            style: const TextStyle(
                                color: Colors.white38, fontSize: 12))
                        : null,
                    trailing: isSelected
                        ? const Icon(Icons.check_circle,
                            color: Color(0xFF7C4DFF), size: 22)
                        : null,
                  ),
                );
              },
            ),
          ),
          // Bottom add button
          if (_selected.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context, _selected.toList()),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7C4DFF),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(
                    'Add ${_selected.length} Contact${_selected.length == 1 ? '' : 's'}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
