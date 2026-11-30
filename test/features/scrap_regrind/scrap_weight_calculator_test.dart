import 'package:flutter_test/flutter_test.dart';
import 'package:factory_app/core/utils/calculations.dart';

void main() {
  group('Scrap production weight derivation', () {
    // Mirrors the formula in ScrapRegrindBloc._deriveWeightReport:
    //   target = 12h × rate (full shift)
    //   maintenanceWeight = c × rate
    //   efficiency = (production + maintenanceWeight) / target
    test('a full-rate operator with maintenance still scores 100%', () {
      const rate = 400.0; // kg/hour
      const shiftHours = 12.0;
      const maintenanceHours = 2.0;
      const production = (shiftHours - maintenanceHours) * rate; // 4000 kg

      final target = Calculations.scrapTargetWeight(
        shiftDurationHours: shiftHours,
        maintenanceDurationHours: 0,
        targetWeightPerHour: rate,
      );
      final maintenanceWeight = Calculations.scrapMaintenanceWeight(
        maintenanceHours,
        rate,
      );
      final total = production + maintenanceWeight;

      expect(target, 4800);
      expect(maintenanceWeight, 800);
      expect(total, 4800);
      expect(Calculations.productionEfficiency(total, target), 100.0);
    });

    test('no maintenance credits zero and target is the full shift', () {
      final target = Calculations.scrapTargetWeight(
        shiftDurationHours: 12,
        maintenanceDurationHours: 0,
        targetWeightPerHour: 500,
      );
      expect(target, 6000);
      expect(Calculations.scrapMaintenanceWeight(0, 500), 0);
    });
  });
}
