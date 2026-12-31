import 'dart:async';

import '../material.dart';
import 'states.dart';

/// Shown while a score or outfits are worked out, which can take several seconds.
class StylzStylistLoading extends StatefulWidget {
  const StylzStylistLoading({super.key});

  @override
  State<StylzStylistLoading> createState() => _StylzStylistLoadingState();
}

class _StylzStylistLoadingState extends State<StylzStylistLoading> {
  static const _lines = [
    'Reading your style…',
    'Matching your proportions to the catalog…',
    "Filtering out everything that isn't you…",
    'Almost. The best things take a moment.',
    'Your edit is nearly ready.',
  ];

  late final Timer _timer;
  int _line = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 2), (timer) {
      setState(() => _line++);
      if (_line == _lines.length - 1) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StylzLoading(message: _lines[_line]);
}
