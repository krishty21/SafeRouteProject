// lib/features/home/safety_rating_screen.dart
// FIX: SafetyService moved to a field; uses theme colors throughout.
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../core/theme/app_colors.dart';
import 'safety_service.dart';

class SafetyRatingScreen extends StatefulWidget {
  const SafetyRatingScreen({super.key, required this.location});
  final LatLng location;

  @override
  State<SafetyRatingScreen> createState() => _SafetyRatingScreenState();
}

class _SafetyRatingScreenState extends State<SafetyRatingScreen> {
  // FIX: Instantiate once as a field, not inside the async method
  final SafetyService _safetyService = SafetyService();

  int _rating = 3;
  final List<String> _selectedTags = [];
  bool _isSubmitting = false;

  static const _tags = [
    ('Poor Lighting', Icons.lightbulb_outline_rounded, AppColors.unsafe),
    ('Deserted', Icons.person_off_rounded, AppColors.unsafe),
    ('Harassment', Icons.report_rounded, AppColors.unsafe),
    ('Safe & Crowded', Icons.groups_rounded, AppColors.safe),
    ('Police Presence', Icons.local_police_rounded, AppColors.info),
    ('Good Lighting', Icons.wb_sunny_rounded, AppColors.safe),
    ('CCTV Cameras', Icons.videocam_rounded, AppColors.moderate),
    ('Well-maintained Road', Icons.map_rounded, AppColors.safe),
  ];

  static const _ratingLabels = [
    '',
    'Very Unsafe',
    'Unsafe',
    'Moderate',
    'Safe',
    'Very Safe',
  ];

  Color get _ratingColor {
    if (_rating <= 2) return AppColors.unsafe;
    if (_rating == 3) return AppColors.moderate;
    return AppColors.safe;
  }

  Future<void> _submitRating() async {
    setState(() => _isSubmitting = true);
    try {
      await _safetyService.submitRating(
        latitude: widget.location.latitude,
        longitude: widget.location.longitude,
        rating: _rating,
        tags: _selectedTags.join(', '),
      );

      final recentCount = await _safetyService.getRecentRatingsCount(
        latitude: widget.location.latitude,
        longitude: widget.location.longitude,
      );

      final slot = _safetyService.calculateTimeSlot();
      final slotDesc = _safetyService.getTimeSlotDescription(slot);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            'Rating submitted for $slotDesc! '
            '${recentCount > 1 ? '$recentCount users rated this area.' : 'You\'re the first to rate here!'}',
          ),
          duration: const Duration(seconds: 4),
        ));
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e')));
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rate This Location'),
        leading: const BackButton(),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Safety score card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Text(
                            'How safe do you feel here?',
                            style:
                                Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 20),
                          // Star row
                          Row(
                            mainAxisAlignment:
                                MainAxisAlignment.center,
                            children: List.generate(5, (i) {
                              return GestureDetector(
                                onTap: () =>
                                    setState(() => _rating = i + 1),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4),
                                  child: Icon(
                                    i < _rating
                                        ? Icons.star_rounded
                                        : Icons.star_outline_rounded,
                                    color: i < _rating
                                        ? _ratingColor
                                        : AppColors.border,
                                    size: 44,
                                  ),
                                ),
                              );
                            }),
                          ),
                          const SizedBox(height: 8),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 6),
                            decoration: BoxDecoration(
                              color: _ratingColor
                                  .withValues(alpha: 0.12),
                              borderRadius:
                                  BorderRadius.circular(20),
                            ),
                            child: Text(
                              _ratingLabels[_rating],
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _ratingColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  Text('What did you observe?',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),

                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _tags.map((tag) {
                      final (label, icon, color) = tag;
                      final selected = _selectedTags.contains(label);
                      return FilterChip(
                        avatar: Icon(icon,
                            size: 16,
                            color: selected ? color : AppColors.textSecondary),
                        label: Text(label),
                        selected: selected,
                        selectedColor: color.withValues(alpha: 0.15),
                        checkmarkColor: color,
                        side: BorderSide(
                          color: selected
                              ? color.withValues(alpha: 0.6)
                              : AppColors.border,
                        ),
                        onSelected: (v) => setState(() {
                          if (v) {
                            _selectedTags.add(label);
                          } else {
                            _selectedTags.remove(label);
                          }
                        }),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 24),

                  // Info note
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:
                          AppColors.info.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: AppColors.info.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded,
                            color: AppColors.info, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Your rating is time-slot-aware and anonymous. It helps other users plan safer routes.',
                            style:
                                Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Submit button pinned at bottom
          Padding(
            padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                MediaQuery.of(context).padding.bottom + 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isSubmitting ? null : _submitRating,
                style: FilledButton.styleFrom(
                  backgroundColor: _ratingColor,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check_circle_rounded),
                label: const Text('Submit Rating',
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}