import 'package:flutter_test/flutter_test.dart';
import 'package:factory_app/core/utils/calculations.dart';

void main() {
  group('Target Weight Calculations', () {
    group('calculateTargetWeight()', () {
      test('Scenario 1 — single section full shift (12 hrs)', () {
        final segments = [
          {'section': '3x2', 'durationHours': 12.0},
        ];
        final targets = {'3x2': 100.0};
        expect(
          Calculations.calculateTargetWeight(
            segments: segments,
            targetPerHour: targets,
          ),
          1200.0,
        );
      });

      test('Scenario 2 — section change mid-shift', () {
        // 3x2 for 6 hours, 4x2 for 6 hours
        final segments = [
          {'section': '3x2', 'durationHours': 6.0},
          {'section': '4x2', 'durationHours': 6.0},
        ];
        final targets = {'3x2': 100.0, '4x2': 120.0};
        // (6×100) + (6×120) = 600 + 720 = 1320
        expect(
          Calculations.calculateTargetWeight(
            segments: segments,
            targetPerHour: targets,
          ),
          1320.0,
        );
      });

      test('Scenario 3 — multiple section changes', () {
        // 3x2: 2hrs, 4x2.5: 5hrs, 5x2.5: 5hrs
        final segments = [
          {'section': '3x2', 'durationHours': 2.0},
          {'section': '4x2.5', 'durationHours': 5.0},
          {'section': '5x2.5', 'durationHours': 5.0},
        ];
        final targets = {'3x2': 100.0, '4x2.5': 130.0, '5x2.5': 150.0};
        // (2×100) + (5×130) + (5×150) = 200 + 650 + 750 = 1600
        expect(
          Calculations.calculateTargetWeight(
            segments: segments,
            targetPerHour: targets,
          ),
          1600.0,
        );
      });

      test('Scenario 4 — empty segments → 0', () {
        expect(
          Calculations.calculateTargetWeight(
            segments: [],
            targetPerHour: {'3x2': 100.0},
          ),
          0.0,
        );
      });

      test('Scenario 5 — section not in target table uses 0 rate', () {
        final segments = [
          {'section': 'UnknownSection', 'durationHours': 12.0},
        ];
        expect(
          Calculations.calculateTargetWeight(
            segments: segments,
            targetPerHour: {'3x2': 100.0},
          ),
          0.0,
        );
      });

      test('Scenario 6 — 0 duration segments', () {
        final segments = [
          {'section': '3x2', 'durationHours': 0.0},
        ];
        expect(
          Calculations.calculateTargetWeight(
            segments: segments,
            targetPerHour: {'3x2': 100.0},
          ),
          0.0,
        );
      });
    });

    group('deriveProductionSegments()', () {
      test('single line item covers full shift', () {
        final shiftStart = DateTime(2026, 3, 15, 9, 0);
        final shiftEnd = DateTime(2026, 3, 15, 21, 0);
        final lineItems = [
          {'section': '3x2'},
        ];
        final segments = Calculations.deriveProductionSegments(
          lineItems: lineItems,
          shiftStart: shiftStart,
          shiftEnd: shiftEnd,
        );
        expect(segments.length, 1);
        expect(segments[0]['section'], '3x2');
        expect(segments[0]['durationHours'], 12.0);
      });

      test('two items with time-of-change', () {
        final shiftStart = DateTime(2026, 3, 15, 9, 0);
        final shiftEnd = DateTime(2026, 3, 15, 21, 0);
        final lineItems = [
          {'section': '3x2'},
          {'section': '4x2', 'timeOfChange': DateTime(2026, 3, 15, 15, 0)},
        ];
        final segments = Calculations.deriveProductionSegments(
          lineItems: lineItems,
          shiftStart: shiftStart,
          shiftEnd: shiftEnd,
        );
        expect(segments.length, 2);
        expect(segments[0]['section'], '3x2');
        expect(segments[0]['durationHours'], 6.0); // 9AM–3PM
        expect(segments[1]['section'], '4x2');
        expect(segments[1]['durationHours'], 6.0); // 3PM–9PM
      });

      test('three items with time-of-change', () {
        final shiftStart = DateTime(2026, 3, 15, 9, 0);
        final shiftEnd = DateTime(2026, 3, 15, 21, 0);
        final lineItems = [
          {'section': '3x2'},
          {'section': '4x2.5', 'timeOfChange': DateTime(2026, 3, 15, 11, 0)},
          {'section': '5x2.5', 'timeOfChange': DateTime(2026, 3, 15, 16, 0)},
        ];
        final segments = Calculations.deriveProductionSegments(
          lineItems: lineItems,
          shiftStart: shiftStart,
          shiftEnd: shiftEnd,
        );
        expect(segments.length, 3);
        expect(segments[0]['durationHours'], 2.0); // 9AM–11AM
        expect(segments[1]['durationHours'], 5.0); // 11AM–4PM
        expect(segments[2]['durationHours'], 5.0); // 4PM–9PM
      });

      test('night shift (9PM–9AM next day)', () {
        final shiftStart = DateTime(2026, 3, 15, 21, 0);
        final shiftEnd = DateTime(2026, 3, 16, 9, 0);
        final lineItems = [
          {'section': '3x2'},
          {'section': '4x2', 'timeOfChange': DateTime(2026, 3, 16, 3, 0)},
        ];
        final segments = Calculations.deriveProductionSegments(
          lineItems: lineItems,
          shiftStart: shiftStart,
          shiftEnd: shiftEnd,
        );
        expect(segments.length, 2);
        expect(segments[0]['durationHours'], 6.0); // 9PM–3AM
        expect(segments[1]['durationHours'], 6.0); // 3AM–9AM
      });

      test('empty line items → empty segments', () {
        final shiftStart = DateTime(2026, 3, 15, 9, 0);
        final shiftEnd = DateTime(2026, 3, 15, 21, 0);
        final segments = Calculations.deriveProductionSegments(
          lineItems: [],
          shiftStart: shiftStart,
          shiftEnd: shiftEnd,
        );
        expect(segments, isEmpty);
      });

      test('propagates density for section|density target lookup', () {
        final shiftStart = DateTime(2026, 3, 15, 9, 0);
        final shiftEnd = DateTime(2026, 3, 15, 21, 0);
        final segments = Calculations.deriveProductionSegments(
          lineItems: [
            {'section': '3x2', 'density': '0.75'},
            {
              'section': '3x2',
              'density': '0.90',
              'timeOfChange': DateTime(2026, 3, 15, 15, 0),
            },
          ],
          shiftStart: shiftStart,
          shiftEnd: shiftEnd,
        );
        expect(segments[0]['density'], '0.75');
        expect(segments[1]['density'], '0.90');
      });

      test('multi-size items with null timeOfChange do not double-count hours', () {
        final shiftStart = DateTime(2026, 3, 15, 9, 0);
        final shiftEnd = DateTime(2026, 3, 15, 21, 0);
        final segments = Calculations.deriveProductionSegments(
          lineItems: [
            {'section': '3x2', 'density': '0.80', 'timeOfChange': null},
            {'section': '3x2', 'density': '0.80', 'timeOfChange': null},
          ],
          shiftStart: shiftStart,
          shiftEnd: shiftEnd,
        );
        expect(segments.length, 1);
        expect(segments[0]['durationHours'], 12.0);
        expect(
          Calculations.calculateTargetWeight(
            segments: segments,
            targetPerHour: {'3x2|0.80': 80.0},
          ),
          960.0,
        );
      });

      test('two groups of two sizes split at 15:00 total 12 hours, not 36', () {
        final shiftStart = DateTime(2026, 3, 15, 9, 0);
        final shiftEnd = DateTime(2026, 3, 15, 21, 0);
        final segments = Calculations.deriveProductionSegments(
          lineItems: [
            {'section': '18mm', 'density': '0.60', 'timeOfChange': null},
            {'section': '18mm', 'density': '0.60', 'timeOfChange': null},
            {
              'section': '12mm',
              'density': '0.60',
              'timeOfChange': DateTime(2026, 3, 15, 15, 0),
            },
            {'section': '12mm', 'density': '0.60', 'timeOfChange': null},
          ],
          shiftStart: shiftStart,
          shiftEnd: shiftEnd,
        );
        expect(segments.length, 2);
        expect(segments[0]['durationHours'], 6.0);
        expect(segments[1]['durationHours'], 6.0);
      });

      test('night-shift after-midnight timeOfChange anchors to next day without crashing', () {
        final shiftStart = DateTime(2026, 3, 15, 21, 0);
        final shiftEnd = DateTime(2026, 3, 16, 9, 0);
        // Unanchored 02:00 on report date (as older pickers produced)
        final segments = Calculations.deriveProductionSegments(
          lineItems: [
            {'section': '3x2', 'density': '0.80', 'timeOfChange': null},
            {
              'section': '4x2',
              'density': '0.80',
              'timeOfChange': DateTime(2026, 3, 15, 2, 0),
            },
          ],
          shiftStart: shiftStart,
          shiftEnd: shiftEnd,
        );
        expect(segments.length, 2);
        expect(segments[0]['durationHours'], 5.0);
        expect(segments[1]['durationHours'], 7.0);
        expect(
          Calculations.calculateTargetWeight(
            segments: segments,
            targetPerHour: {'3x2|0.80': 80.0, '4x2|0.80': 100.0},
          ),
          1100.0,
        );
      });

      test('zero-length segment produces double 0.0 and does not throw in calculateTargetWeight', () {
        final shiftStart = DateTime(2026, 3, 15, 9, 0);
        final shiftEnd = DateTime(2026, 3, 15, 21, 0);
        final segments = Calculations.deriveProductionSegments(
          lineItems: [
            {'section': '3x2', 'density': '0.80', 'timeOfChange': null},
            {
              'section': '4x2',
              'density': '0.80',
              'timeOfChange': DateTime(2026, 3, 15, 9, 0),
            },
          ],
          shiftStart: shiftStart,
          shiftEnd: shiftEnd,
        );
        expect(segments[0]['durationHours'], isA<double>());
        expect(segments[0]['durationHours'], 0.0);
        expect(segments[1]['durationHours'], 12.0);
        expect(
          Calculations.calculateTargetWeight(
            segments: segments,
            targetPerHour: {'3x2|0.80': 80.0, '4x2|0.80': 100.0},
          ),
          1200.0,
        );
      });

      test('calculateTargetWeight tolerates numeric key formatting like 0.8 vs 0.80', () {
        final segments = [
          {'section': '3x2', 'density': '0.8', 'durationHours': 12.0},
        ];
        expect(
          Calculations.calculateTargetWeight(
            segments: segments,
            targetPerHour: {'3x2|0.80': 80.0},
          ),
          960.0,
        );
      });
    });

    group('anchorTimeToShift()', () {
      test('Night Shift before 09:00 anchors to next day', () {
        expect(
          Calculations.anchorTimeToShift(
            DateTime(2026, 3, 15),
            'Night Shift',
            2,
            0,
          ),
          DateTime(2026, 3, 16, 2, 0),
        );
      });

      test('Night Shift at 23:00 stays on report date', () {
        expect(
          Calculations.anchorTimeToShift(
            DateTime(2026, 3, 15),
            'Night Shift',
            23,
            0,
          ),
          DateTime(2026, 3, 15, 23, 0),
        );
      });

      test('Day Shift stays on report date', () {
        expect(
          Calculations.anchorTimeToShift(
            DateTime(2026, 3, 15),
            'Day Shift',
            8,
            30,
          ),
          DateTime(2026, 3, 15, 8, 30),
        );
      });
    });

    group('shiftEndTime()', () {
      test('Day Shift ends at 9PM same day', () {
        final end = Calculations.shiftEndTime(
          DateTime(2026, 3, 15),
          'Day Shift',
        );
        expect(end, DateTime(2026, 3, 15, 21, 0));
      });

      test('Night Shift ends at 9AM next day', () {
        final end = Calculations.shiftEndTime(
          DateTime(2026, 3, 15),
          'Night Shift',
        );
        expect(end, DateTime(2026, 3, 16, 9, 0));
      });
    });
  });
}
