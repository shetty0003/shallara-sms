import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/admin_features/account_service.dart';
import 'package:shallara/admin_features/create_account_screen.dart';
import 'package:shallara/admin_features/school_directory.dart';

class AccountManagementScreen extends StatefulWidget {
  const AccountManagementScreen({super.key});

  @override
  State<AccountManagementScreen> createState() => _AccountManagementScreenState();
}

class _AccountManagementScreenState extends State<AccountManagementScreen> {
  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _users =
  FirebaseFirestore.instance.collection('users').snapshots();

  final _search = TextEditingController();
  final _me = FirebaseAuth.instance.currentUser?.uid;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<bool> _confirm(String title, String body, String action,
      {bool danger = false}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              action,
              style: TextStyle(color: danger ? Colors.red : null),
            ),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _resetPassword(Map<String, dynamic> d) async {
    final email = (d['email'] ?? '').toString();
    if (email.isEmpty) {
      _snack('This account has no email on file.');
      return;
    }
    final ok = await _confirm(
      'Send reset email?',
      'A password reset link will be sent to $email.',
      'Send',
    );
    if (!ok) return;

    try {
      await AccountService.sendPasswordReset(email);
      if (!mounted) return;
      _snack('Reset email sent to $email.');
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      _snack('Could not send: ${e.code}');
    }
  }

  Future<void> _toggleSuspend(String uid, String name, bool suspend) async {
    final ok = await _confirm(
      suspend ? 'Suspend $name?' : 'Reactivate $name?',
      suspend
          ? 'They will be signed out and blocked from the app until reactivated.'
          : 'They will be able to sign in and use the app again.',
      suspend ? 'Suspend' : 'Reactivate',
      danger: suspend,
    );
    if (!ok) return;

    try {
      await AccountService.setSuspended(uid, suspend);
      if (!mounted) return;
      _snack(suspend ? '$name suspended.' : '$name reactivated.');
    } catch (e) {
      if (!mounted) return;
      _snack('Could not update: $e');
    }
  }

  Future<void> _remove(String uid, String name, String role) async {
    final effects = switch (role) {
      'student' => 'Their parent will no longer list them.',
      'parent' => 'Their children will be unlinked from them.',
      'staff' => 'They will be removed as class teacher of any class they lead.',
      _ => '',
    };

    final ok = await _confirm(
      'Remove $name?',
      'This deletes their profile and login ID, so they can no longer use the app. '
          '$effects\n\n'
          'Their attendance and grade history is kept. Their login stays in '
          'Authentication until you delete it in the Firebase console.',
      'Remove',
      danger: true,
    );
    if (!ok) return;

    try {
      await AccountService.removeProfile(uid);
      if (!mounted) return;
      _snack('$name removed. Delete their login in Authentication to finish.');
    } catch (e) {
      if (!mounted) return;
      _snack('Could not remove: $e');
    }
  }

  void _showActions(String uid, Map<String, dynamic> d) {
    final name = fullName(d).isEmpty ? 'this user' : fullName(d);
    final role = (d['role'] ?? '').toString();
    final suspended = d['suspended'] == true;
    final protected = role == 'admin' || uid == _me;

    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('${d['customId'] ?? ''}  •  $role'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.lock_reset),
              title: const Text('Send password reset email'),
              onTap: () {
                Navigator.pop(ctx);
                _resetPassword(d);
              },
            ),
            if (!protected)
              ListTile(
                leading: Icon(suspended ? Icons.lock_open : Icons.block),
                title: Text(suspended ? 'Reactivate account' : 'Suspend account'),
                onTap: () {
                  Navigator.pop(ctx);
                  _toggleSuspend(uid, name, !suspended);
                },
              ),
            if (!protected)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('Remove profile', style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.pop(ctx);
                  _remove(uid, name, role);
                },
              ),
            if (protected)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Admin accounts and your own account cannot be suspended or removed here.',
                  style: TextStyle(color: Colors.black54),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static const _roleOrder = {'admin': 0, 'staff': 1, 'parent': 2, 'student': 3};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounts'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final created = await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => const CreateAccountScreen()),
          );
          if (created == true && mounted) _snack('Account created.');
        },
        backgroundColor: Colors.teal,
        icon: const Icon(Icons.person_add, color: Colors.white),
        label: const Text('New account', style: TextStyle(color: Colors.white)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              decoration: const InputDecoration(
                hintText: 'Search by name or ID',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _users,
              builder: (context, snap) {
                if (snap.hasError) {
                  return const Center(child: Text('Could not load accounts.'));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final rows = snap.data!.docs.where((doc) {
                  if (_query.isEmpty) return true;
                  final d = doc.data();
                  return fullName(d).toLowerCase().contains(_query) ||
                      (d['customId'] ?? '').toString().toLowerCase().contains(_query);
                }).toList()
                  ..sort((a, b) {
                    final ra = _roleOrder[a.data()['role']] ?? 9;
                    final rb = _roleOrder[b.data()['role']] ?? 9;
                    if (ra != rb) return ra.compareTo(rb);
                    return fullName(a.data())
                        .toLowerCase()
                        .compareTo(fullName(b.data()).toLowerCase());
                  });

                if (rows.isEmpty) {
                  return const Center(child: Text('No matching accounts.'));
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 88),
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final doc = rows[i];
                    final d = doc.data();
                    final name = fullName(d);
                    final suspended = d['suspended'] == true;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        onTap: () => _showActions(doc.id, d),
                        leading: CircleAvatar(
                          backgroundColor: suspended
                              ? Colors.red.shade50
                              : Colors.teal.shade50,
                          child: Text(name.isEmpty ? '?' : name[0].toUpperCase()),
                        ),
                        title: Text(name.isEmpty ? 'Unnamed' : name),
                        subtitle: Text(
                          '${d['customId'] ?? ''}  •  ${d['role'] ?? ''}',
                        ),
                        trailing: suspended
                            ? Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Suspended',
                            style: TextStyle(color: Colors.red, fontSize: 12),
                          ),
                        )
                            : const Icon(Icons.more_vert),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}