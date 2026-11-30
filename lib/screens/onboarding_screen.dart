import 'package:flutter/material.dart';
import 'widgets.dart';

class _Page {
  final IconData icon;
  final String title;
  final String body;
  const _Page(this.icon, this.title, this.body);
}

const _pages = [
  _Page(
    Icons.school_rounded,
    'Run your school\nmore efficiently',
    'Students, fees, attendance, results and more, together in one app.',
  ),
  _Page(
    Icons.fact_check_rounded,
    'Do the daily work\nfrom your phone',
    'Take attendance, enter scores, read lesson notes and collect fees in a few taps.',
  ),
  _Page(
    Icons.cloud_sync_rounded,
    'Keep going without\na connection',
    'Attendance and scores you save offline upload by themselves when you are back online.',
  ),
];

/// Shown once, before the first school is chosen.
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _ctrl = PageController();
  int _i = 0;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _next() {
    if (_i >= _pages.length - 1) {
      widget.onDone();
      return;
    }
    _ctrl.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final last = _i == _pages.length - 1;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: PageView.builder(
              controller: _ctrl,
              itemCount: _pages.length,
              onPageChanged: (v) => setState(() => _i = v),
              itemBuilder: (_, i) {
                final p = _pages[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 200,
                        height: 200,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [cs.primaryContainer, cs.primaryContainer.withValues(alpha: 0.35)],
                          ),
                        ),
                        child: Icon(p.icon, size: 96, color: cs.primary),
                      ),
                      const SizedBox(height: 40),
                      Text(p.title,
                          textAlign: TextAlign.center,
                          style: t.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w800, color: const Color(0xFF0F1B3D))),
                      const SizedBox(height: 14),
                      Text(p.body,
                          textAlign: TextAlign.center,
                          style: t.bodyLarge?.copyWith(color: Colors.black54, height: 1.4)),
                    ],
                  ),
                );
              },
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var k = 0; k < _pages.length; k++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: k == _i ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: k == _i ? cs.primary : cs.primary.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
            child: FilledButton(
              onPressed: _next,
              child: Text(last ? 'Get started' : 'Next'),
            ),
          ),
          SizedBox(
            height: 48,
            child: last
                ? null
                : TextButton(onPressed: widget.onDone, child: const Text('Skip')),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }
}
