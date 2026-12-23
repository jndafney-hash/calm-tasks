import 'package:calm_tasks/ui/habits/water_card.dart';
import 'package:calm_tasks/ui/widgets/scroll_slosh.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Probe extends StatefulWidget {
  const _Probe();
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with SingleTickerProviderStateMixin {
  late final slosh = Slosh(this, () => setState(() {}));
  double most = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    slosh.listen(ScrollSlosh.of(context));
  }

  @override
  void dispose() {
    slosh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (slosh.tilt.abs() > most) most = slosh.tilt.abs();
    return const SizedBox(height: 80);
  }
}

void main() {
  testWidgets('scrolling sloshes, then it settles and stops', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (c, child) => ScrollSlosh(child: child!),
        home: Scaffold(
          body: ListView(
            children: [
              const _Probe(),
              const WaterGlass(fraction: 0.5, color: Colors.blue, marks: 8),
              for (var i = 0; i < 40; i++)
                SizedBox(height: 60, child: Text('$i')),
            ],
          ),
        ),
      ),
    );
    final probe = tester.state<_ProbeState>(find.byType(_Probe));
    expect(probe.slosh.tilt, 0);
    await tester.drag(find.text('3'), const Offset(0, -300));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(probe.most, greaterThan(0.05));
    // Settles on its own (pumpAndSettle would time out if it kept ticking).
    await tester.pumpAndSettle();
    expect(probe.slosh.tilt, 0);
    expect(probe.slosh.energy, 0);
  });
}
