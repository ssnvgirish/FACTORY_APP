import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../domain/entities/scrap_regrind_entities.dart';
import '../../domain/repositories/scrap_regrind_repository.dart';
import '../../../../core/services/dropdown_config_provider.dart';
import '../../../../core/utils/calculations.dart';
import '../../../../core/utils/report_list_pagination.dart';

// ═══════════════════════════════════════
// EVENTS
// ═══════════════════════════════════════

abstract class ScrapRegrindEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

// Machine Cleaning
class LoadScrapCleaningReports extends ScrapRegrindEvent {
  final String? machineNumber;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool append;
  LoadScrapCleaningReports({
    this.machineNumber,
    this.startDate,
    this.endDate,
    this.append = false,
  });
}

class SubmitScrapCleaningReport extends ScrapRegrindEvent {
  final ScrapCleaningReport report;
  SubmitScrapCleaningReport(this.report);
}

class DeleteScrapCleaningReport extends ScrapRegrindEvent {
  final String id;
  DeleteScrapCleaningReport(this.id);
  @override
  List<Object?> get props => [id];
}

// Tools Count
class LoadScrapToolsCountReports extends ScrapRegrindEvent {
  final String? machineNumber;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool append;
  LoadScrapToolsCountReports({
    this.machineNumber,
    this.startDate,
    this.endDate,
    this.append = false,
  });
}

class SubmitScrapToolsCountReport extends ScrapRegrindEvent {
  final ScrapToolsCountReport report;
  SubmitScrapToolsCountReport(this.report);
}

class DeleteScrapToolsCountReport extends ScrapRegrindEvent {
  final String id;
  DeleteScrapToolsCountReport(this.id);
  @override
  List<Object?> get props => [id];
}

// Machine Health
class LoadScrapHealthReports extends ScrapRegrindEvent {
  final String? machineNumber;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool append;
  LoadScrapHealthReports({
    this.machineNumber,
    this.startDate,
    this.endDate,
    this.append = false,
  });
}

class SubmitScrapHealthReport extends ScrapRegrindEvent {
  final ScrapMachineHealthReport report;
  SubmitScrapHealthReport(this.report);
}

class LoadScrapHealthReportForShift extends ScrapRegrindEvent {
  final String machineNumber;
  final DateTime date;
  final String shift;
  LoadScrapHealthReportForShift({
    required this.machineNumber,
    required this.date,
    required this.shift,
  });
}

class DeleteScrapHealthReport extends ScrapRegrindEvent {
  final String id;
  DeleteScrapHealthReport(this.id);
  @override
  List<Object?> get props => [id];
}

// Production Details
class LoadScrapProductionDetailsReports extends ScrapRegrindEvent {
  final String? machineNumber;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool append;
  LoadScrapProductionDetailsReports({
    this.machineNumber,
    this.startDate,
    this.endDate,
    this.append = false,
  });
}

class SubmitScrapProductionDetailsReport extends ScrapRegrindEvent {
  final ScrapProductionDetailsReport report;
  SubmitScrapProductionDetailsReport(this.report);
}

class LoadScrapProductionDetailsForShift extends ScrapRegrindEvent {
  final String machineNumber;
  final DateTime date;
  final String shift;
  LoadScrapProductionDetailsForShift({
    required this.machineNumber,
    required this.date,
    required this.shift,
  });
}

class DeleteScrapProductionDetailsReport extends ScrapRegrindEvent {
  final String id;
  DeleteScrapProductionDetailsReport(this.id);
  @override
  List<Object?> get props => [id];
}

// Production Weight
class LoadScrapProductionWeightReports extends ScrapRegrindEvent {
  final String? machineNumber;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool append;
  LoadScrapProductionWeightReports({
    this.machineNumber,
    this.startDate,
    this.endDate,
    this.append = false,
  });
}

class SubmitScrapProductionWeightReport extends ScrapRegrindEvent {
  final ScrapProductionWeightReport report;
  SubmitScrapProductionWeightReport(this.report);
}

class DeleteScrapProductionWeightReport extends ScrapRegrindEvent {
  final String id;
  DeleteScrapProductionWeightReport(this.id);
  @override
  List<Object?> get props => [id];
}

// Report Writing Efficiency
class LoadScrapWritingEfficiency extends ScrapRegrindEvent {
  final String? operatorId;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool append;
  LoadScrapWritingEfficiency({
    this.operatorId,
    this.startDate,
    this.endDate,
    this.append = false,
  });
}

class DeleteScrapWritingEfficiency extends ScrapRegrindEvent {
  final String id;
  DeleteScrapWritingEfficiency(this.id);
  @override
  List<Object?> get props => [id];
}

// Scrap Quality
class LoadScrapQualityReports extends ScrapRegrindEvent {
  final String? machineNumber;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool append;
  LoadScrapQualityReports({
    this.machineNumber,
    this.startDate,
    this.endDate,
    this.append = false,
  });
}

class SubmitScrapQualityReport extends ScrapRegrindEvent {
  final ScrapQualityReport report;
  SubmitScrapQualityReport(this.report);
}

class DeleteScrapQualityReport extends ScrapRegrindEvent {
  final String id;
  DeleteScrapQualityReport(this.id);
  @override
  List<Object?> get props => [id];
}

// Salary
class LoadScrapSalaryCalculation extends ScrapRegrindEvent {
  final String operatorId;
  final int year;
  final int month;
  LoadScrapSalaryCalculation({
    required this.operatorId,
    required this.year,
    required this.month,
  });
}

// ═══════════════════════════════════════
// STATES
// ═══════════════════════════════════════

abstract class ScrapRegrindState extends Equatable {
  @override
  List<Object?> get props => [];
}

class ScrapRegrindInitial extends ScrapRegrindState {}

class ScrapRegrindLoading extends ScrapRegrindState {}

class ScrapRegrindSubmitting extends ScrapRegrindState {}

class ScrapRegrindSubmitted extends ScrapRegrindState {
  final String message;
  ScrapRegrindSubmitted([this.message = 'Report submitted successfully']);
  @override
  List<Object?> get props => [message];
}

class ScrapRegrindError extends ScrapRegrindState {
  final String message;
  ScrapRegrindError(this.message);
  @override
  List<Object?> get props => [message];
}

// Machine Cleaning
class ScrapCleaningReportsLoaded extends ScrapRegrindState {
  final List<ScrapCleaningReport> reports;
  final bool hasMore;
  final bool isLoadingMore;
  final DateTime? oldestLoadedStart;
  ScrapCleaningReportsLoaded(
    this.reports, {
    this.hasMore = true,
    this.isLoadingMore = false,
    this.oldestLoadedStart,
  });
  @override
  List<Object?> get props => [
    reports,
    hasMore,
    isLoadingMore,
    oldestLoadedStart,
  ];
}

// Tools Count
class ScrapToolsCountReportsLoaded extends ScrapRegrindState {
  final List<ScrapToolsCountReport> reports;
  final bool hasMore;
  final bool isLoadingMore;
  final DateTime? oldestLoadedStart;
  ScrapToolsCountReportsLoaded(
    this.reports, {
    this.hasMore = true,
    this.isLoadingMore = false,
    this.oldestLoadedStart,
  });
  @override
  List<Object?> get props => [
    reports,
    hasMore,
    isLoadingMore,
    oldestLoadedStart,
  ];
}

// Machine Health
class ScrapHealthReportsLoaded extends ScrapRegrindState {
  final List<ScrapMachineHealthReport> reports;
  final bool hasMore;
  final bool isLoadingMore;
  final DateTime? oldestLoadedStart;
  ScrapHealthReportsLoaded(
    this.reports, {
    this.hasMore = true,
    this.isLoadingMore = false,
    this.oldestLoadedStart,
  });
  @override
  List<Object?> get props => [
    reports,
    hasMore,
    isLoadingMore,
    oldestLoadedStart,
  ];
}

class ScrapHealthReportForShiftLoaded extends ScrapRegrindState {
  final ScrapMachineHealthReport? report;
  ScrapHealthReportForShiftLoaded(this.report);
  @override
  List<Object?> get props => [report];
}

// Production Details
class ScrapProductionDetailsReportsLoaded extends ScrapRegrindState {
  final List<ScrapProductionDetailsReport> reports;
  final bool hasMore;
  final bool isLoadingMore;
  final DateTime? oldestLoadedStart;
  ScrapProductionDetailsReportsLoaded(
    this.reports, {
    this.hasMore = true,
    this.isLoadingMore = false,
    this.oldestLoadedStart,
  });
  @override
  List<Object?> get props => [
    reports,
    hasMore,
    isLoadingMore,
    oldestLoadedStart,
  ];
}

class ScrapProductionDetailsForShiftLoaded extends ScrapRegrindState {
  final ScrapProductionDetailsReport? report;
  ScrapProductionDetailsForShiftLoaded(this.report);
  @override
  List<Object?> get props => [report];
}

// Production Weight
class ScrapProductionWeightReportsLoaded extends ScrapRegrindState {
  final List<ScrapProductionWeightReport> reports;
  final bool hasMore;
  final bool isLoadingMore;
  final DateTime? oldestLoadedStart;
  ScrapProductionWeightReportsLoaded(
    this.reports, {
    this.hasMore = true,
    this.isLoadingMore = false,
    this.oldestLoadedStart,
  });
  @override
  List<Object?> get props => [
    reports,
    hasMore,
    isLoadingMore,
    oldestLoadedStart,
  ];
}

// Report Writing Efficiency
class ScrapWritingEfficiencyLoaded extends ScrapRegrindState {
  final List<ScrapReportWritingEfficiency> records;
  final bool hasMore;
  final bool isLoadingMore;
  final DateTime? oldestLoadedStart;
  ScrapWritingEfficiencyLoaded(
    this.records, {
    this.hasMore = true,
    this.isLoadingMore = false,
    this.oldestLoadedStart,
  });
  @override
  List<Object?> get props => [
    records,
    hasMore,
    isLoadingMore,
    oldestLoadedStart,
  ];
}

// Scrap Quality
class ScrapQualityReportsLoaded extends ScrapRegrindState {
  final List<ScrapQualityReport> reports;
  final bool hasMore;
  final bool isLoadingMore;
  final DateTime? oldestLoadedStart;
  ScrapQualityReportsLoaded(
    this.reports, {
    this.hasMore = true,
    this.isLoadingMore = false,
    this.oldestLoadedStart,
  });
  @override
  List<Object?> get props => [
    reports,
    hasMore,
    isLoadingMore,
    oldestLoadedStart,
  ];
}

// Salary
class ScrapSalaryCalculationLoaded extends ScrapRegrindState {
  final ScrapSalaryCalculation calculation;
  ScrapSalaryCalculationLoaded(this.calculation);
  @override
  List<Object?> get props => [calculation];
}

// ═══════════════════════════════════════
// BLOC
// ═══════════════════════════════════════

class ScrapRegrindBloc extends Bloc<ScrapRegrindEvent, ScrapRegrindState> {
  final ScrapRegrindRepository scrapRegrindRepository;

  ScrapRegrindBloc({required this.scrapRegrindRepository})
    : super(ScrapRegrindInitial()) {
    // Machine Cleaning
    on<LoadScrapCleaningReports>(_onLoadCleaningReports);
    on<SubmitScrapCleaningReport>(_onSubmitCleaningReport);
    on<DeleteScrapCleaningReport>(_onDeleteCleaningReport);

    // Tools Count
    on<LoadScrapToolsCountReports>(_onLoadToolsCountReports);
    on<SubmitScrapToolsCountReport>(_onSubmitToolsCountReport);
    on<DeleteScrapToolsCountReport>(_onDeleteToolsCountReport);

    // Machine Health
    on<LoadScrapHealthReports>(_onLoadHealthReports);
    on<SubmitScrapHealthReport>(_onSubmitHealthReport);
    on<LoadScrapHealthReportForShift>(_onLoadHealthReportForShift);
    on<DeleteScrapHealthReport>(_onDeleteHealthReport);

    // Production Details
    on<LoadScrapProductionDetailsReports>(_onLoadProductionDetailsReports);
    on<SubmitScrapProductionDetailsReport>(_onSubmitProductionDetailsReport);
    on<LoadScrapProductionDetailsForShift>(_onLoadProductionDetailsForShift);
    on<DeleteScrapProductionDetailsReport>(_onDeleteProductionDetailsReport);

    // Production Weight
    on<LoadScrapProductionWeightReports>(_onLoadProductionWeightReports);
    on<SubmitScrapProductionWeightReport>(_onSubmitProductionWeightReport);
    on<DeleteScrapProductionWeightReport>(_onDeleteProductionWeightReport);

    // Report Writing Efficiency
    on<LoadScrapWritingEfficiency>(_onLoadWritingEfficiency);
    on<DeleteScrapWritingEfficiency>(_onDeleteWritingEfficiency);

    // Scrap Quality
    on<LoadScrapQualityReports>(_onLoadQualityReports);
    on<SubmitScrapQualityReport>(_onSubmitQualityReport);
    on<DeleteScrapQualityReport>(_onDeleteQualityReport);

    // Salary
    on<LoadScrapSalaryCalculation>(_onLoadSalaryCalculation);
  }

  // ── Machine Cleaning ──

  Future<void> _onLoadCleaningReports(
    LoadScrapCleaningReports event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    final previous = state is ScrapCleaningReportsLoaded
        ? state as ScrapCleaningReportsLoaded
        : null;
    if (event.append && previous != null) {
      emit(
        ScrapCleaningReportsLoaded(
          previous.reports,
          hasMore: previous.hasMore,
          isLoadingMore: true,
          oldestLoadedStart: previous.oldestLoadedStart,
        ),
      );
    } else {
      emit(ScrapRegrindLoading());
    }
    try {
      final reports = await scrapRegrindRepository.getCleaningReports(
        machineNumber: event.machineNumber,
        startDate: event.startDate,
        endDate: event.endDate,
      );
      final merged = mergeReportPage(
        append: event.append && previous != null,
        existing: previous?.reports,
        fetched: reports,
        requestStart: event.startDate,
        previousOldestStart: previous?.oldestLoadedStart,
      );
      emit(
        ScrapCleaningReportsLoaded(
          merged.items,
          hasMore: merged.hasMore,
          oldestLoadedStart: merged.oldestLoadedStart,
        ),
      );
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onSubmitCleaningReport(
    SubmitScrapCleaningReport event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    emit(ScrapRegrindSubmitting());
    try {
      final existing = await scrapRegrindRepository.getCleaningReports(
        machineNumber: event.report.machineNumber,
        startDate: event.report.date,
        endDate: event.report.date,
      );
      if (existing.isNotEmpty) {
        emit(
          ScrapRegrindError(
            'A cleaning report already exists for ${event.report.machineNumber} on this date',
          ),
        );
        return;
      }
      await scrapRegrindRepository.submitCleaningReport(event.report);
      emit(ScrapRegrindSubmitted('Machine cleaning report submitted'));
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onDeleteCleaningReport(
    DeleteScrapCleaningReport event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    try {
      await scrapRegrindRepository.deleteCleaningReport(event.id);
      if (state is ScrapCleaningReportsLoaded) {
        final current = state as ScrapCleaningReportsLoaded;
        emit(
          ScrapCleaningReportsLoaded(
            current.reports.where((r) => r.id != event.id).toList(),
            hasMore: current.hasMore,
            isLoadingMore: current.isLoadingMore,
            oldestLoadedStart: current.oldestLoadedStart,
          ),
        );
      }
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  // ── Tools Count ──

  Future<void> _onLoadToolsCountReports(
    LoadScrapToolsCountReports event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    final previous = state is ScrapToolsCountReportsLoaded
        ? state as ScrapToolsCountReportsLoaded
        : null;
    if (event.append && previous != null) {
      emit(
        ScrapToolsCountReportsLoaded(
          previous.reports,
          hasMore: previous.hasMore,
          isLoadingMore: true,
          oldestLoadedStart: previous.oldestLoadedStart,
        ),
      );
    } else {
      emit(ScrapRegrindLoading());
    }
    try {
      final reports = await scrapRegrindRepository.getToolsCountReports(
        machineNumber: event.machineNumber,
        startDate: event.startDate,
        endDate: event.endDate,
      );
      final merged = mergeReportPage(
        append: event.append && previous != null,
        existing: previous?.reports,
        fetched: reports,
        requestStart: event.startDate,
        previousOldestStart: previous?.oldestLoadedStart,
      );
      emit(
        ScrapToolsCountReportsLoaded(
          merged.items,
          hasMore: merged.hasMore,
          oldestLoadedStart: merged.oldestLoadedStart,
        ),
      );
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onSubmitToolsCountReport(
    SubmitScrapToolsCountReport event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    emit(ScrapRegrindSubmitting());
    try {
      final existing = await scrapRegrindRepository.getToolsCountReports(
        machineNumber: event.report.machineNumber,
        startDate: event.report.date,
        endDate: event.report.date,
      );
      if (existing.isNotEmpty) {
        emit(
          ScrapRegrindError(
            'A tools count report already exists for ${event.report.machineNumber} on this date',
          ),
        );
        return;
      }
      await scrapRegrindRepository.submitToolsCountReport(event.report);
      emit(ScrapRegrindSubmitted('Tools count report submitted'));
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onDeleteToolsCountReport(
    DeleteScrapToolsCountReport event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    try {
      await scrapRegrindRepository.deleteToolsCountReport(event.id);
      if (state is ScrapToolsCountReportsLoaded) {
        final current = state as ScrapToolsCountReportsLoaded;
        emit(
          ScrapToolsCountReportsLoaded(
            current.reports.where((r) => r.id != event.id).toList(),
            hasMore: current.hasMore,
            isLoadingMore: current.isLoadingMore,
            oldestLoadedStart: current.oldestLoadedStart,
          ),
        );
      }
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  // ── Machine Health ──

  Future<void> _onLoadHealthReports(
    LoadScrapHealthReports event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    final previous = state is ScrapHealthReportsLoaded
        ? state as ScrapHealthReportsLoaded
        : null;
    if (event.append && previous != null) {
      emit(
        ScrapHealthReportsLoaded(
          previous.reports,
          hasMore: previous.hasMore,
          isLoadingMore: true,
          oldestLoadedStart: previous.oldestLoadedStart,
        ),
      );
    } else {
      emit(ScrapRegrindLoading());
    }
    try {
      final reports = await scrapRegrindRepository.getMachineHealthReports(
        machineNumber: event.machineNumber,
        startDate: event.startDate,
        endDate: event.endDate,
      );
      final merged = mergeReportPage(
        append: event.append && previous != null,
        existing: previous?.reports,
        fetched: reports,
        requestStart: event.startDate,
        previousOldestStart: previous?.oldestLoadedStart,
      );
      emit(
        ScrapHealthReportsLoaded(
          merged.items,
          hasMore: merged.hasMore,
          oldestLoadedStart: merged.oldestLoadedStart,
        ),
      );
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onSubmitHealthReport(
    SubmitScrapHealthReport event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    emit(ScrapRegrindSubmitting());
    try {
      final existing = await scrapRegrindRepository.getMachineHealthReport(
        event.report.machineNumber,
        event.report.date,
        event.report.shift,
      );
      if (existing != null) {
        emit(
          ScrapRegrindError(
            'A health report already exists for ${event.report.machineNumber} — ${event.report.shift} on this date',
          ),
        );
        return;
      }
      await scrapRegrindRepository.submitMachineHealthReport(event.report);
      emit(ScrapRegrindSubmitted('Machine health report submitted'));
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onLoadHealthReportForShift(
    LoadScrapHealthReportForShift event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    emit(ScrapRegrindLoading());
    try {
      final report = await scrapRegrindRepository.getMachineHealthReport(
        event.machineNumber,
        event.date,
        event.shift,
      );
      emit(ScrapHealthReportForShiftLoaded(report));
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onDeleteHealthReport(
    DeleteScrapHealthReport event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    try {
      await scrapRegrindRepository.deleteMachineHealthReport(event.id);
      if (state is ScrapHealthReportsLoaded) {
        final current = state as ScrapHealthReportsLoaded;
        emit(
          ScrapHealthReportsLoaded(
            current.reports.where((r) => r.id != event.id).toList(),
            hasMore: current.hasMore,
            isLoadingMore: current.isLoadingMore,
            oldestLoadedStart: current.oldestLoadedStart,
          ),
        );
      }
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  // ── Production Details ──

  Future<void> _onLoadProductionDetailsReports(
    LoadScrapProductionDetailsReports event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    final previous = state is ScrapProductionDetailsReportsLoaded
        ? state as ScrapProductionDetailsReportsLoaded
        : null;
    if (event.append && previous != null) {
      emit(
        ScrapProductionDetailsReportsLoaded(
          previous.reports,
          hasMore: previous.hasMore,
          isLoadingMore: true,
          oldestLoadedStart: previous.oldestLoadedStart,
        ),
      );
    } else {
      emit(ScrapRegrindLoading());
    }
    try {
      final reports = await scrapRegrindRepository.getProductionDetailsReports(
        machineNumber: event.machineNumber,
        startDate: event.startDate,
        endDate: event.endDate,
      );
      final merged = mergeReportPage(
        append: event.append && previous != null,
        existing: previous?.reports,
        fetched: reports,
        requestStart: event.startDate,
        previousOldestStart: previous?.oldestLoadedStart,
      );
      emit(
        ScrapProductionDetailsReportsLoaded(
          merged.items,
          hasMore: merged.hasMore,
          oldestLoadedStart: merged.oldestLoadedStart,
        ),
      );
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onSubmitProductionDetailsReport(
    SubmitScrapProductionDetailsReport event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    emit(ScrapRegrindSubmitting());
    try {
      final existing = await scrapRegrindRepository.getProductionDetailsReport(
        event.report.machineNumber,
        event.report.date,
        event.report.shift,
      );
      if (existing != null) {
        emit(
          ScrapRegrindError(
            'Production details already exist for ${event.report.machineNumber} — ${event.report.shift} on this date',
          ),
        );
        return;
      }

      // Derived reports are computed here and persisted atomically with the
      // source report in a single transaction.
      final maintenanceHours = await _maintenanceHoursFor(event.report);
      final weightReport = _deriveWeightReport(
        event.report,
        maintenanceHours: maintenanceHours,
      );
      final efficiency = _deriveWritingEfficiency(event.report);

      await scrapRegrindRepository.submitProductionDetailsReport(
        event.report,
        weightReport: weightReport,
        writingEfficiency: efficiency,
      );
      emit(ScrapRegrindSubmitted('Production details report submitted'));
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  /// Total maintenance duration for the same machine/date/shift, from the
  /// machine health report (`c` in the requirement). Zero when none exists.
  Future<double> _maintenanceHoursFor(
    ScrapProductionDetailsReport report,
  ) async {
    final health = await scrapRegrindRepository.getMachineHealthReport(
      report.machineNumber,
      report.date,
      report.shift,
    );
    return health?.totalMaintenanceDurationHours ?? 0;
  }

  /// Computes a [ScrapProductionWeightReport] derived from the submitted
  /// production details. Returns null for machines with no configured target.
  ScrapProductionWeightReport? _deriveWeightReport(
    ScrapProductionDetailsReport report, {
    required double maintenanceHours,
  }) {
    final targetPerHour = ddp.scrapTargets[report.machineNumber] ?? 0;
    if (targetPerHour <= 0) return null;

    // Requirement §5: maintenance weight = c × target/hour, and target is the
    // full 12-hour shift target (maintenance is credited, not removed from the
    // target, so a full-rate operator still scores 100%).
    const shiftHours = 12.0;
    final targetWeight = Calculations.scrapTargetWeight(
      shiftDurationHours: shiftHours,
      maintenanceDurationHours: 0,
      targetWeightPerHour: targetPerHour,
    );
    final maintenanceWeight = Calculations.scrapMaintenanceWeight(
      maintenanceHours,
      targetPerHour,
    );
    final totalWeight = report.totalProductionWeight + maintenanceWeight;
    final efficiency = Calculations.productionEfficiency(
      totalWeight,
      targetWeight,
    );

    return ScrapProductionWeightReport(
      date: report.date,
      machineNumber: report.machineNumber,
      shift: report.shift,
      totalProductionWeight: report.totalProductionWeight,
      maintenanceWeight: maintenanceWeight,
      totalWeight: totalWeight,
      targetWeight: targetWeight,
      efficiencyPercentage: efficiency,
      createdBy: report.createdBy,
    );
  }

  ScrapReportWritingEfficiency _deriveWritingEfficiency(
    ScrapProductionDetailsReport report,
  ) {
    final submittedAt = report.submittedAt ?? DateTime.now();
    final shiftEnd = Calculations.shiftEndTime(report.date, report.shift);
    return ScrapReportWritingEfficiency(
      date: report.date,
      machineNumber: report.machineNumber,
      shift: report.shift,
      submittedAt: submittedAt,
      shiftEndTime: shiftEnd,
      score: Calculations.reportWritingScore(submittedAt, shiftEnd),
      operatorId: report.createdBy,
    );
  }

  Future<void> _onLoadProductionDetailsForShift(
    LoadScrapProductionDetailsForShift event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    emit(ScrapRegrindLoading());
    try {
      final report = await scrapRegrindRepository.getProductionDetailsReport(
        event.machineNumber,
        event.date,
        event.shift,
      );
      emit(ScrapProductionDetailsForShiftLoaded(report));
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onDeleteProductionDetailsReport(
    DeleteScrapProductionDetailsReport event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    try {
      await scrapRegrindRepository.deleteProductionDetailsReport(event.id);
      if (state is ScrapProductionDetailsReportsLoaded) {
        final current = state as ScrapProductionDetailsReportsLoaded;
        emit(
          ScrapProductionDetailsReportsLoaded(
            current.reports.where((r) => r.id != event.id).toList(),
            hasMore: current.hasMore,
            isLoadingMore: current.isLoadingMore,
            oldestLoadedStart: current.oldestLoadedStart,
          ),
        );
      }
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  // ── Production Weight ──

  Future<void> _onLoadProductionWeightReports(
    LoadScrapProductionWeightReports event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    final previous = state is ScrapProductionWeightReportsLoaded
        ? state as ScrapProductionWeightReportsLoaded
        : null;
    if (event.append && previous != null) {
      emit(
        ScrapProductionWeightReportsLoaded(
          previous.reports,
          hasMore: previous.hasMore,
          isLoadingMore: true,
          oldestLoadedStart: previous.oldestLoadedStart,
        ),
      );
    } else {
      emit(ScrapRegrindLoading());
    }
    try {
      final reports = await scrapRegrindRepository.getProductionWeightReports(
        machineNumber: event.machineNumber,
        startDate: event.startDate,
        endDate: event.endDate,
      );
      final merged = mergeReportPage(
        append: event.append && previous != null,
        existing: previous?.reports,
        fetched: reports,
        requestStart: event.startDate,
        previousOldestStart: previous?.oldestLoadedStart,
      );
      emit(
        ScrapProductionWeightReportsLoaded(
          merged.items,
          hasMore: merged.hasMore,
          oldestLoadedStart: merged.oldestLoadedStart,
        ),
      );
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onSubmitProductionWeightReport(
    SubmitScrapProductionWeightReport event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    emit(ScrapRegrindSubmitting());
    try {
      await scrapRegrindRepository.submitProductionWeightReport(event.report);
      emit(ScrapRegrindSubmitted('Production weight report submitted'));
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onDeleteProductionWeightReport(
    DeleteScrapProductionWeightReport event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    try {
      await scrapRegrindRepository.deleteProductionWeightReport(event.id);
      if (state is ScrapProductionWeightReportsLoaded) {
        final current = state as ScrapProductionWeightReportsLoaded;
        emit(
          ScrapProductionWeightReportsLoaded(
            current.reports.where((r) => r.id != event.id).toList(),
            hasMore: current.hasMore,
            isLoadingMore: current.isLoadingMore,
            oldestLoadedStart: current.oldestLoadedStart,
          ),
        );
      }
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  // ── Report Writing Efficiency ──

  Future<void> _onLoadWritingEfficiency(
    LoadScrapWritingEfficiency event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    final previous = state is ScrapWritingEfficiencyLoaded
        ? state as ScrapWritingEfficiencyLoaded
        : null;
    if (event.append && previous != null) {
      emit(
        ScrapWritingEfficiencyLoaded(
          previous.records,
          hasMore: previous.hasMore,
          isLoadingMore: true,
          oldestLoadedStart: previous.oldestLoadedStart,
        ),
      );
    } else {
      emit(ScrapRegrindLoading());
    }
    try {
      final records = await scrapRegrindRepository.getReportWritingEfficiency(
        operatorId: event.operatorId,
        startDate: event.startDate,
        endDate: event.endDate,
      );
      final merged = mergeReportPage(
        append: event.append && previous != null,
        existing: previous?.records,
        fetched: records,
        requestStart: event.startDate,
        previousOldestStart: previous?.oldestLoadedStart,
      );
      emit(
        ScrapWritingEfficiencyLoaded(
          merged.items,
          hasMore: merged.hasMore,
          oldestLoadedStart: merged.oldestLoadedStart,
        ),
      );
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onDeleteWritingEfficiency(
    DeleteScrapWritingEfficiency event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    try {
      await scrapRegrindRepository.deleteWritingEfficiency(event.id);
      if (state is ScrapWritingEfficiencyLoaded) {
        final current = state as ScrapWritingEfficiencyLoaded;
        emit(
          ScrapWritingEfficiencyLoaded(
            current.records.where((r) => r.id != event.id).toList(),
            hasMore: current.hasMore,
            isLoadingMore: current.isLoadingMore,
            oldestLoadedStart: current.oldestLoadedStart,
          ),
        );
      }
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  // ── Scrap Quality ──

  Future<void> _onLoadQualityReports(
    LoadScrapQualityReports event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    final previous = state is ScrapQualityReportsLoaded
        ? state as ScrapQualityReportsLoaded
        : null;
    if (event.append && previous != null) {
      emit(
        ScrapQualityReportsLoaded(
          previous.reports,
          hasMore: previous.hasMore,
          isLoadingMore: true,
          oldestLoadedStart: previous.oldestLoadedStart,
        ),
      );
    } else {
      emit(ScrapRegrindLoading());
    }
    try {
      final reports = await scrapRegrindRepository.getScrapQualityReports(
        machineNumber: event.machineNumber,
        startDate: event.startDate,
        endDate: event.endDate,
      );
      final merged = mergeReportPage(
        append: event.append && previous != null,
        existing: previous?.reports,
        fetched: reports,
        requestStart: event.startDate,
        previousOldestStart: previous?.oldestLoadedStart,
      );
      emit(
        ScrapQualityReportsLoaded(
          merged.items,
          hasMore: merged.hasMore,
          oldestLoadedStart: merged.oldestLoadedStart,
        ),
      );
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onSubmitQualityReport(
    SubmitScrapQualityReport event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    emit(ScrapRegrindSubmitting());
    try {
      final existing = await scrapRegrindRepository.getScrapQualityReports(
        machineNumber: event.report.machineNumber,
        startDate: event.report.date,
        endDate: event.report.date,
      );
      if (existing.any(
        (r) =>
            r.shift == event.report.shift && r.product == event.report.product,
      )) {
        emit(
          ScrapRegrindError(
            'A quality report already exists for ${event.report.machineNumber} — ${event.report.shift} — ${event.report.product} on this date',
          ),
        );
        return;
      }
      await scrapRegrindRepository.submitScrapQualityReport(event.report);
      emit(ScrapRegrindSubmitted('Scrap quality report submitted'));
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  Future<void> _onDeleteQualityReport(
    DeleteScrapQualityReport event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    try {
      await scrapRegrindRepository.deleteScrapQualityReport(event.id);
      if (state is ScrapQualityReportsLoaded) {
        final current = state as ScrapQualityReportsLoaded;
        emit(
          ScrapQualityReportsLoaded(
            current.reports.where((r) => r.id != event.id).toList(),
            hasMore: current.hasMore,
            isLoadingMore: current.isLoadingMore,
            oldestLoadedStart: current.oldestLoadedStart,
          ),
        );
      }
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }

  // ── Salary ──

  Future<void> _onLoadSalaryCalculation(
    LoadScrapSalaryCalculation event,
    Emitter<ScrapRegrindState> emit,
  ) async {
    emit(ScrapRegrindLoading());
    try {
      final calculation = await scrapRegrindRepository.calculateSalary(
        event.operatorId,
        event.year,
        event.month,
      );
      emit(ScrapSalaryCalculationLoaded(calculation));
    } catch (e) {
      emit(ScrapRegrindError(e.toString()));
    }
  }
}
