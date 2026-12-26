import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:shallara/admin_features/academic_settings_screen.dart';
import 'package:shallara/admin_features/promotion_service.dart';
import 'package:shallara/admin_features/school_directory.dart';

class PromotionsScreen extends StatefulWidget {
  const PromotionsScreen({super.key});

  @override
  State<PromotionsScreen> createState() => _PromotionsScreenState();
}

class _PromotionsScreenState extends State<PromotionsScreen> {
  AcademicConfig? _cfg;
  PromotionPlan? _plan;
  bool _loading = true;
  bool _running = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cfg = AcademicConfig.fromMap((await AcademicConfig.docRef.get()).data());
      final plan = await PromotionService.preview(cfg.year);
      if (!mounted) return;
      setState(() {
        _cfg = cfg;
        _plan = plan;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load: $e';
        _loading = false;
      });
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _run() async {
    final plan = _plan;
    final cfg = _cfg;
    if (plan == null || cfg == null) return;

    final graduating = plan.moves.where((m) => m.graduates).length;
    final promoting = plan.moves.length - graduating;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Run promotions?'),
        content: Text(
          'Move $promoting student${promoting == 1 ? '' : 's'} up one grade'
              '${graduating > 0 ? ' and graduate $graduating Grade 12 student${graduating == 1 ? '' : 's'}' : ''}.\n\n'
              'Every moved student loses their class. Attendance and grades are kept.\n\n'
              'This can only run once for ${cfg.year}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Run', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _running = true);
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      final count = await PromotionService.run(year: cfg.year, byUid: uid);
      if (!mounted) return;
      _snack('Promoted $count student${count == 1 ? '' : 's'}.');
      await _load();
    } on StateError catch (e) {
      if (!mounted) return;
      _snack(e.message.toString());
    } catch (e) {
      if (!mounted) return;
      _snack('Promotion failed: $e. Run it again to finish.');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Widget _banner(IconData icon, Color color, String text) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withOpacity(0.1),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: color))),
      ],
    ),
  );

  Widget _groupCard(String fromGrade, List<PromotionMove> moves) {
    final first = moves.first;
    final destination = first.graduates ? 'Graduates' : first.toGrade;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        title: Text('$fromGrade  →  $destination'),
        subtitle: Text('${moves.length} student${moves.length == 1 ? '' : 's'}'),
        children: [
          for (final m in moves)
            ListTile(
              dense: true,
              leading: const Icon(Icons.person_outline),
              title: Text(m.name),
              subtitle: Text(
                '${m.customId}  •  ${m.fromClass.isEmpty ? 'no class' : 'clears ${m.fromClass}'}',
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = _cfg;
    final plan = _plan;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Promotions'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      )
          : cfg == null || plan == null
          ? const Center(child: Text('Academic year is not set.'))
          : _body(cfg, plan),
      bottomNavigationBar: plan == null || _loading
          ? null
          : SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: (_running || plan.alreadyRan || plan.moves.isEmpty)
                  ? null
                  : _run,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal,
                foregroundColor: Colors.white,
              ),
              icon: _running
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.trending_up),
              label: Text(
                plan.alreadyRan
                    ? 'Already run for ${plan.year}'
                    : plan.moves.isEmpty
                    ? 'Nothing to promote'
                    : 'Run promotions',
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(AcademicConfig cfg, PromotionPlan plan) {
    final byGrade = <String, List<PromotionMove>>{};
    for (final m in plan.moves) {
      byGrade.putIfAbsent(m.fromGrade, () => []).add(m);
    }
    final grades = byGrade.keys.toList()
      ..sort((a, b) => gradeNumber(a).compareTo(gradeNumber(b)));

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          'Year ${cfg.year} to ${int.parse(cfg.year) + 1}',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (plan.alreadyRan)
          _banner(
            Icons.verified,
            Colors.green,
            'Promotions for ${plan.year} ran on '
                '${DateFormat('d MMM yyyy, HH:mm').format(plan.ranAt!.toLocal())}.',
          ),
        if (!plan.alreadyRan)
          _banner(
            Icons.info_outline,
            Colors.orange,
            'Review the list, then run promotions once. Run this before you start the new year.',
          ),
        if (plan.moves.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('No students to promote.')),
          ),
        for (final g in grades) _groupCard(g, byGrade[g]!),
        if (plan.skipped.isNotEmpty) ...[
          const SizedBox(height: 8),
          _banner(
            Icons.warning_amber,
            Colors.red,
            'Skipped because they have no valid grade. Fix them in Manage Users first:\n'
                '${plan.skipped.join('\n')}',
          ),
        ],
      ],
    );
  }
}