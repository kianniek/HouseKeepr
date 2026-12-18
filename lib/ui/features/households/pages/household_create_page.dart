import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import './join_household_page.dart';

class HouseholdCreatePage extends StatefulWidget {
  final User user;
  final void Function(String householdId) onCreated;
  const HouseholdCreatePage({
    super.key,
    required this.user,
    required this.onCreated,
  });

  @override
  State<HouseholdCreatePage> createState() => _HouseholdCreatePageState();
}

class _HouseholdCreatePageState extends State<HouseholdCreatePage> {
  final _nameCtl = TextEditingController();
  bool _loading = false;

  static String _generateInviteCode({int length = 8}) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = Random.secure();
    return List.generate(
      length,
      (_) => chars[rng.nextInt(chars.length)],
    ).join();
  }

  @override
  void dispose() {
    _nameCtl.dispose();
    super.dispose();
  }

  Future<void> _createHousehold() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _loading = true);
    try {
      final firestore = FirebaseFirestore.instance;
      if (kDebugMode) {
        debugPrint('DEBUG createHousehold: widgetUser=${widget.user.uid}');
      }
      final payload = {
        'name': _nameCtl.text.trim(),
        'createdBy': widget.user.uid,
        'members': [widget.user.uid],
        'inviteCode': _generateInviteCode(),
        'createdAt': FieldValue.serverTimestamp(),
      };
      final doc = await firestore.collection('households').add(payload);
      // Optionally, update user profile with householdId
      final userPayload = {'householdId': doc.id};
      await firestore
          .collection('users')
          .doc(widget.user.uid)
          .set(userPayload, SetOptions(merge: true));
      if (mounted) {
        widget.onCreated(doc.id);
      }
    } catch (e) {
      if (mounted && messenger != null) {
        messenger.showSnackBar(
          SnackBar(content: Text('Failed to create household: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Create Household')),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameCtl,
              decoration: const InputDecoration(labelText: 'Household name'),
            ),
            const SizedBox(height: 24),
            _loading
                ? const CircularProgressIndicator()
                : ElevatedButton(
                    onPressed: _createHousehold,
                    child: const Text('Create'),
                  ),
            const SizedBox(height: 16),
            Text(
              'or',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () async {
                final joinedId = await Navigator.of(context).push<String>(
                  MaterialPageRoute(
                    builder: (_) => JoinHouseholdPage(
                      user: widget.user,
                      onJoined: (id) => Navigator.of(context).pop(id),
                    ),
                  ),
                );
                if (joinedId != null) {
                  widget.onCreated(joinedId);
                }
              },
              child: const Text('Join with invite code'),
            ),
          ],
        ),
      ),
    );
  }
}
