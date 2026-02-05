import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'safety_model.dart'; // Ensures we use the model created earlier

class SafetyRatingScreen extends StatefulWidget {
  final LatLng location;

  const SafetyRatingScreen({super.key, required this.location});

  @override
  State<SafetyRatingScreen> createState() => _SafetyRatingScreenState();
}

class _SafetyRatingScreenState extends State<SafetyRatingScreen> {
  int _rating = 3;
  final List<String> _selectedTags = [];
  bool _isSubmitting = false;

  final List<String> _availableTags = [
    "Poor Lighting",
    "Deserted",
    "Harassment",
    "Safe & Crowded",
    "Police Presence",
    "Good Lighting"
  ];

  Future<void> _submitRating() async {
    setState(() => _isSubmitting = true);

    try {
      // Create the data object using the model we defined
      final ratingData = SafetyRating(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        latitude: widget.location.latitude,
        longitude: widget.location.longitude,
        rating: _rating,
        tags: _selectedTags.join(", "),
        timestamp: DateTime.now(),
      );

      // Save to Firestore
      await FirebaseFirestore.instance
          .collection('safety_ratings')
          .add(ratingData.toMap());

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Rating submitted! Thank you for contributing.")),
        );
        Navigator.pop(context); // Go back to map
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e")),
        );
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Rate This Location")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "How safe do you feel here?",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            
            // Star Rating UI
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (index) {
                return IconButton(
                  icon: Icon(
                    index < _rating ? Icons.star : Icons.star_border,
                    color: Colors.amber,
                    size: 40,
                  ),
                  onPressed: () {
                    setState(() => _rating = index + 1);
                  },
                );
              }),
            ),
            Center(child: Text("Rating: $_rating/5", style: const TextStyle(fontSize: 16, color: Colors.grey))),
            const SizedBox(height: 30),

            const Text("What did you observe?", style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
            const SizedBox(height: 10),
            
            // Choice Chips for Tags
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _availableTags.map((tag) {
                final isSelected = _selectedTags.contains(tag);
                return FilterChip(
                  label: Text(tag),
                  selected: isSelected,
                  selectedColor: Colors.blue.shade100,
                  checkmarkColor: Colors.blue,
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _selectedTags.add(tag);
                      } else {
                        _selectedTags.remove(tag);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            
            const Spacer(),
            
            // Submit Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _submitRating,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _rating < 3 ? Colors.red : Colors.green,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: _isSubmitting
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text("Submit Rating", style: TextStyle(fontSize: 18, color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}