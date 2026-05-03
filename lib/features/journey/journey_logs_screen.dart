// lib/features/journey/journey_logs_screen.dart
//
// Displays the signed-in user's completed journeys pulled live from Firestore.
// Each card shows: date, duration, ETA accuracy, and whether an alert fired.
// Swipe left on a card to delete it permanently.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import 'journey_model.dart';
import 'journey_service.dart';

class JourneyLogsScreen extends StatefulWidget {
  const JourneyLogsScreen({super.key});

  @override
  State<JourneyLogsScreen> createState() => _JourneyLogsScreenState();
}

class _JourneyLogsScreenState extends State<JourneyLogsScreen>
    with SingleTickerProviderStateMixin {
  final _service = JourneyService();
  late final AnimationController _headerAnim;

  List<JourneySession> _journeys = [];
  bool _loading = true;
  String? _error;
  StreamSubscription<List<JourneySession>>? _sub;

  @override
  void initState() {
    super.initState();
    _headerAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();

    _sub = _service.watchCompletedJourneys().listen(
      (list) {
        if (!mounted) return;
        setState(() {
          _journeys = list;
          _loading = false;
          _error = null;
        });
      },
      onError: (e) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = e.toString().contains('FAILED_PRECONDITION')
              ? 'index_missing'
              : e.toString();
        });
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    _headerAnim.dispose();
    super.dispose();
  }

  // ── Stats ──────────────────────────────────────────────────────────────────

  int get _totalJourneys => _journeys.length;

  int get _alertCount => _journeys.where((j) => j.alertTriggered).length;

  String get _avgDuration {
    final withDuration =
        _journeys.where((j) => j.actualDuration != null).toList();
    if (withDuration.isEmpty) return '—';
    final totalMin = withDuration
        .map((j) => j.actualDuration!.inMinutes)
        .reduce((a, b) => a + b);
    final avg = totalMin ~/ withDuration.length;
    if (avg < 60) return '${avg}m';
    return '${avg ~/ 60}h ${avg % 60}m';
  }

  // ── Delete ─────────────────────────────────────────────────────────────────

  Future<void> _deleteJourney(JourneySession journey) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Journey?'),
        content: const Text(
            'This will permanently remove this log entry. It cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _service.deleteJourney(journey.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to delete journey.')),
        );
      }
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.history_rounded, size: 22),
            SizedBox(width: 8),
            Text('Journey Logs'),
          ],
        ),
        backgroundColor: AppColors.surface,
        elevation: 0,
        scrolledUnderElevation: 2,
      ),
      body: _loading
          ? const _LoadingView()
          : _error != null
              ? _ErrorView(error: _error!)
              : _journeys.isEmpty
                  ? const _EmptyView()
                  : CustomScrollView(
                      slivers: [
                        // ── Stats header ──────────────────────────────────
                        SliverToBoxAdapter(
                          child: FadeTransition(
                            opacity: _headerAnim,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, -0.2),
                                end: Offset.zero,
                              ).animate(CurvedAnimation(
                                parent: _headerAnim,
                                curve: Curves.easeOut,
                              )),
                              child: _StatsHeader(
                                totalJourneys: _totalJourneys,
                                alertCount: _alertCount,
                                avgDuration: _avgDuration,
                              ),
                            ),
                          ),
                        ),

                        // ── Section label ─────────────────────────────────
                        const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                            child: Text(
                              'COMPLETED JOURNEYS',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.2,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ),

                        // ── Journey cards ─────────────────────────────────
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final journey = _journeys[index];
                                return _AnimatedJourneyCard(
                                  journey: journey,
                                  index: index,
                                  onDelete: () => _deleteJourney(journey),
                                );
                              },
                              childCount: _journeys.length,
                            ),
                          ),
                        ),
                      ],
                    ),
    );
  }
}

// ── Stats header ─────────────────────────────────────────────────────────────

class _StatsHeader extends StatelessWidget {
  const _StatsHeader({
    required this.totalJourneys,
    required this.alertCount,
    required this.avgDuration,
  });
  final int totalJourneys;
  final int alertCount;
  final String avgDuration;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.route_rounded,
                  color: Colors.white70, size: 18),
              const SizedBox(width: 8),
              Text(
                'Your Journey History',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _StatChip(
                label: 'Total',
                value: '$totalJourneys',
                icon: Icons.check_circle_outline_rounded,
              ),
              const SizedBox(width: 12),
              _StatChip(
                label: 'Avg Time',
                value: avgDuration,
                icon: Icons.timer_outlined,
              ),
              const SizedBox(width: 12),
              _StatChip(
                label: 'Alerts',
                value: '$alertCount',
                icon: Icons.notification_important_outlined,
                highlight: alertCount > 0,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    required this.icon,
    this.highlight = false,
  });
  final String label;
  final String value;
  final IconData icon;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: highlight
              ? Colors.red.withValues(alpha: 0.25)
              : Colors.white.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.2),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon,
                color: highlight ? Colors.redAccent[100] : Colors.white70,
                size: 16),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.7),
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Animated journey card ─────────────────────────────────────────────────────

class _AnimatedJourneyCard extends StatefulWidget {
  const _AnimatedJourneyCard({
    required this.journey,
    required this.index,
    required this.onDelete,
  });
  final JourneySession journey;
  final int index;
  final VoidCallback onDelete;

  @override
  State<_AnimatedJourneyCard> createState() => _AnimatedJourneyCardState();
}

class _AnimatedJourneyCardState extends State<_AnimatedJourneyCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 350 + widget.index * 60),
    );
    _opacity = CurvedAnimation(parent: _anim, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0.15, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOut));

    // Staggered delay so cards ripple in one by one
    Future.delayed(Duration(milliseconds: widget.index * 70), () {
      if (mounted) _anim.forward();
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: _JourneyCard(
          journey: widget.journey,
          onDelete: widget.onDelete,
        ),
      ),
    );
  }
}

// ── Journey card ──────────────────────────────────────────────────────────────

class _JourneyCard extends StatelessWidget {
  const _JourneyCard({required this.journey, required this.onDelete});
  final JourneySession journey;
  final VoidCallback onDelete;

  String _formatDate(DateTime dt) =>
      DateFormat('d MMM yyyy  •  HH:mm').format(dt);

  String _formatDuration(Duration d) {
    if (d.inMinutes < 60) return '${d.inMinutes} min';
    return '${d.inHours}h ${d.inMinutes.remainder(60)}m';
  }

  String _etaAccuracy() {
    final actual = journey.actualDuration;
    if (actual == null) return 'N/A';
    final eta = Duration(minutes: journey.etaMinutes);
    final diff = actual.inMinutes - eta.inMinutes;
    if (diff <= 0) return '✅ On time';
    if (diff <= 10) return '⏱ +${diff}m';
    return '⚠️ +${diff}m late';
  }

  Color _etaColor() {
    final actual = journey.actualDuration;
    if (actual == null) return AppColors.textSecondary;
    final diff = actual.inMinutes - journey.etaMinutes;
    if (diff <= 0) return AppColors.success;
    if (diff <= 10) return AppColors.warning;
    return AppColors.error;
  }

  @override
  Widget build(BuildContext context) {
    final completedAt = journey.completedAt;
    final duration = journey.actualDuration;

    return Dismissible(
      key: Key(journey.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        onDelete();
        return false; // let the stream update handle the UI
      },
      background: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: AppColors.error,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.delete_outline_rounded,
                color: Colors.white, size: 28),
            SizedBox(height: 4),
            Text('Delete',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: journey.alertTriggered
              ? Border.all(
                  color: AppColors.error.withValues(alpha: 0.4), width: 1.5)
              : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header row ──────────────────────────────────────────────
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.check_circle_rounded,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          completedAt != null
                              ? _formatDate(completedAt)
                              : _formatDate(journey.startedAt),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Journey completed',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Alert badge
                  if (journey.alertTriggered)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppColors.error.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.warning_amber_rounded,
                              color: AppColors.error, size: 12),
                          const SizedBox(width: 4),
                          Text(
                            'Alert sent',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.error,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 14),

              // ── Stats row ────────────────────────────────────────────────
              Row(
                children: [
                  _InfoPill(
                    icon: Icons.timer_outlined,
                    label: 'Duration',
                    value: duration != null
                        ? _formatDuration(duration)
                        : '—',
                    color: const Color(0xFF6366F1),
                  ),
                  const SizedBox(width: 8),
                  _InfoPill(
                    icon: Icons.schedule_rounded,
                    label: 'ETA set',
                    value: '${journey.etaMinutes}m',
                    color: const Color(0xFF0891B2),
                  ),
                  const SizedBox(width: 8),
                  _InfoPill(
                    icon: Icons.track_changes_rounded,
                    label: 'Accuracy',
                    value: _etaAccuracy(),
                    color: _etaColor(),
                  ),
                ],
              ),

              // ── Started at ───────────────────────────────────────────────
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.play_circle_outline_rounded,
                      size: 14, color: AppColors.textSecondary),
                  const SizedBox(width: 6),
                  Text(
                    'Started: ${_formatDate(journey.startedAt)}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),

              // ── Coordinates hint ─────────────────────────────────────────
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.location_on_outlined,
                      size: 14, color: AppColors.textSecondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${journey.startLocation.latitude.toStringAsFixed(4)}, '
                      '${journey.startLocation.longitude.toStringAsFixed(4)}'
                      '  →  '
                      '${journey.destination.latitude.toStringAsFixed(4)}, '
                      '${journey.destination.longitude.toStringAsFixed(4)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),

              // Swipe hint (only for first card)
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Empty / Loading / Error views ────────────────────────────────────────────

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Loading your journeys…',
              style: TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: const Color(0xFF6366F1).withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.route_rounded,
                size: 56, color: Color(0xFF6366F1)),
          ),
          const SizedBox(height: 24),
          const Text(
            'No journeys yet',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 8),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 48),
            child: Text(
              'Start a journey from the map and mark it\nas complete — it will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error});
  final String error;

  @override
  Widget build(BuildContext context) {
    final isMissingIndex = error == 'index_missing';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isMissingIndex
                  ? Icons.construction_rounded
                  : Icons.cloud_off_rounded,
              size: 56,
              color: isMissingIndex ? AppColors.warning : AppColors.error,
            ),
            const SizedBox(height: 20),
            Text(
              isMissingIndex
                  ? 'Firestore Index Required'
                  : 'Could not load journeys',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              isMissingIndex
                  ? 'A composite index is missing in Firestore. '
                      'Open the Firebase Console → Firestore → Indexes '
                      'and create an index for the journeys collection '
                      'on fields: userId (ASC), status (ASC), completedAt (DESC).\n\n'
                      'Tip: Firestore will show a direct link in the error log.'
                  : error,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
