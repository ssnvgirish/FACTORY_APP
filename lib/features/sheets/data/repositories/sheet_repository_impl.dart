import '../../../frames/domain/entities/frame_entities.dart';
import '../../domain/entities/sheet_entities.dart';
import '../../domain/repositories/sheet_repository.dart';
import '../datasources/sheet_remote_datasource.dart';

class SheetRepositoryImpl implements SheetRepository {
  final SheetRemoteDataSource remoteDataSource;

  SheetRepositoryImpl({required this.remoteDataSource});

  @override
  Future<void> submitMachineCleaningReport(MachineCleaningReport report) =>
      remoteDataSource.submitMachineCleaningReport(report);
  @override
  Future<List<MachineCleaningReport>> getMachineCleaningReports({
    String? machineNumber,
    DateTime? startDate,
    DateTime? endDate,
  }) => remoteDataSource.getMachineCleaningReports(
    machineNumber: machineNumber,
    startDate: startDate,
    endDate: endDate,
  );
  @override
  Future<void> deleteMachineCleaningReport(String id) =>
      remoteDataSource.deleteMachineCleaningReport(id);
  @override
  Future<void> submitToolsCountReport(ToolsCountReport report) =>
      remoteDataSource.submitToolsCountReport(report);
  @override
  Future<List<ToolsCountReport>> getToolsCountReports({
    String? machineNumber,
    DateTime? startDate,
    DateTime? endDate,
  }) => remoteDataSource.getToolsCountReports(
    machineNumber: machineNumber,
    startDate: startDate,
    endDate: endDate,
  );
  @override
  Future<void> deleteToolsCountReport(String id) =>
      remoteDataSource.deleteToolsCountReport(id);
  @override
  Future<void> submitMachineHealthReport(MachineHealthReport report) =>
      remoteDataSource.submitMachineHealthReport(report);
  @override
  Future<List<MachineHealthReport>> getMachineHealthReports({
    String? machineNumber,
    DateTime? startDate,
    DateTime? endDate,
  }) => remoteDataSource.getMachineHealthReports(
    machineNumber: machineNumber,
    startDate: startDate,
    endDate: endDate,
  );
  @override
  Future<List<MachineHealthReport>> getPendingApprovals() =>
      remoteDataSource.getPendingApprovals();
  @override
  Future<void> deleteMachineHealthReport(String id) =>
      remoteDataSource.deleteMachineHealthReport(id);
  @override
  Future<void> submitProductionDetailsReport(
    SheetProductionDetailsReport report, {
    SheetProductionRunningFeetReport? runningFeetReport,
    ReportWritingEfficiencyRecord? writingEfficiency,
    String? replaceId,
  }) => remoteDataSource.submitProductionDetailsReport(
    report,
    runningFeetReport: runningFeetReport,
    writingEfficiency: writingEfficiency,
    replaceId: replaceId,
  );
  @override
  Future<List<SheetProductionDetailsReport>> getProductionDetailsReports({
    String? machineNumber,
    DateTime? startDate,
    DateTime? endDate,
  }) => remoteDataSource.getProductionDetailsReports(
    machineNumber: machineNumber,
    startDate: startDate,
    endDate: endDate,
  );
  @override
  Future<SheetProductionDetailsReport?> getProductionDetailsReport(
    String machineNumber,
    DateTime date,
    String shift,
  ) => remoteDataSource.getProductionDetailsReport(machineNumber, date, shift);
  @override
  Future<void> deleteProductionDetailsReport(String id) =>
      remoteDataSource.deleteProductionDetailsReport(id);
  @override
  Future<void> submitProductionRunningFeetReport(
    SheetProductionRunningFeetReport report,
  ) => remoteDataSource.submitProductionRunningFeetReport(report);
  @override
  Future<List<SheetProductionRunningFeetReport>>
  getProductionRunningFeetReports({
    String? machineNumber,
    DateTime? startDate,
    DateTime? endDate,
  }) => remoteDataSource.getProductionRunningFeetReports(
    machineNumber: machineNumber,
    startDate: startDate,
    endDate: endDate,
  );
  @override
  Future<void> deleteProductionRunningFeetReport(String id) =>
      remoteDataSource.deleteProductionRunningFeetReport(id);
  @override
  Future<void> submitShiftPackingReport(SheetShiftPackingReport report) =>
      remoteDataSource.submitShiftPackingReport(report);
  @override
  Future<List<SheetShiftPackingReport>> getShiftPackingReports({
    String? machineNumber,
    DateTime? startDate,
    DateTime? endDate,
  }) => remoteDataSource.getShiftPackingReports(
    machineNumber: machineNumber,
    startDate: startDate,
    endDate: endDate,
  );
  @override
  Future<void> deleteShiftPackingReport(String id) =>
      remoteDataSource.deleteShiftPackingReport(id);
  @override
  Future<List<ReportWritingEfficiencyRecord>> getReportWritingEfficiency({
    String? operatorId,
    DateTime? startDate,
    DateTime? endDate,
  }) => remoteDataSource.getReportWritingEfficiency(
    operatorId: operatorId,
    startDate: startDate,
    endDate: endDate,
  );
  @override
  Future<void> deleteWritingEfficiency(String id) =>
      remoteDataSource.deleteWritingEfficiency(id);

  @override
  Future<void> submitWritingEfficiency(ReportWritingEfficiencyRecord record) =>
      remoteDataSource.submitWritingEfficiency(record);
  @override
  Future<void> submitCustomerRejectionReport(
    SheetCustomerRejectionReport report,
  ) => remoteDataSource.submitCustomerRejectionReport(report);
  @override
  Future<List<SheetCustomerRejectionReport>> getCustomerRejectionReports({
    String? machineNumber,
    DateTime? startDate,
    DateTime? endDate,
  }) => remoteDataSource.getCustomerRejectionReports(
    machineNumber: machineNumber,
    startDate: startDate,
    endDate: endDate,
  );
  @override
  Future<void> deleteCustomerRejectionReport(String id) =>
      remoteDataSource.deleteCustomerRejectionReport(id);

  @override
  Future<Map<String, double>> getMonthlyAggregates(
    String operatorId,
    int year,
    int month, {
    List<String> assignedMachines = const [],
  }) async {
    final startDate = DateTime(year, month, 1);
    final endDate = DateTime(year, month + 1, 0, 23, 59, 59);

    double avg(Iterable<double> values) {
      final list = values.toList();
      return list.isEmpty ? 0.0 : list.reduce((a, b) => a + b) / list.length;
    }

    // Cleaning/tools/packing are evaluated *for* the operator and carry only a
    // machine number, so they are attributed via assigned machines.
    bool onAssigned(String machine) => assignedMachines.contains(machine);

    final cleaningReports = await getMachineCleaningReports(
      startDate: startDate,
      endDate: endDate,
    );
    final a = avg(
      cleaningReports
          .where((r) => onAssigned(r.machineNumber))
          .map((r) => r.percentage),
    );

    final toolsReports = await getToolsCountReports(
      startDate: startDate,
      endDate: endDate,
    );
    final b = avg(
      toolsReports
          .where((r) => onAssigned(r.machineNumber))
          .map((r) => r.percentageAvailable),
    );

    // Production efficiency is attributed to the operator who submitted the
    // production details (createdBy == operatorId).
    final rfReports = await getProductionRunningFeetReports(
      startDate: startDate,
      endDate: endDate,
    );
    final c = avg(
      rfReports
          .where((r) => r.createdBy == operatorId)
          .map((r) => r.efficiencyPercentage),
    );

    final packingReports = await getShiftPackingReports(
      startDate: startDate,
      endDate: endDate,
    );
    final d = avg(
      packingReports
          .where((r) => onAssigned(r.machineNumber))
          .map((r) => r.qualityAcceptancePercentage),
    );
    final e = avg(
      packingReports
          .where((r) => onAssigned(r.machineNumber))
          .map((r) => r.packingEfficiency),
    );

    final rwReports = await getReportWritingEfficiency(
      operatorId: operatorId,
      startDate: startDate,
      endDate: endDate,
    );
    final f = rwReports.isEmpty
        ? 0.0
        : (rwReports.map((r) => r.score).reduce((a, b) => a + b) /
                  rwReports.length /
                  5) *
              100;

    return {'a': a, 'b': b, 'c': c, 'd': d, 'e': e, 'f': f};
  }
}
