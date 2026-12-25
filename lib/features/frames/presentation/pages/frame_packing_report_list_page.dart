import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../../core/services/dropdown_config_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../../../core/widgets/report_detail_page.dart';
import '../../../../core/widgets/report_list_page_shell.dart';
import '../bloc/frame_reports_bloc.dart';
import 'frame_packing_report_form_page.dart';

class FramePackingReportListPage extends StatelessWidget {
  const FramePackingReportListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ReportListPageShell(
      refreshBloc: context.read<FrameReportsBloc>(),
      refreshWhen: (state) => state is FrameReportsSubmitted,
      title: 'Shift Packing Reports',
      machines: ddp.frameMachines,
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const FramePackingReportFormPage()),
        ),
        child: const Icon(Icons.add),
      ),
      onQueryChanged: (q) => context.read<FrameReportsBloc>().add(
        LoadShiftPackingReports(
          machineNumber: q.machineNumber,
          startDate: q.startDate,
          endDate: q.endDate,
        ),
      ),
      bodyBuilder: (context, query) {
        return BlocBuilder<FrameReportsBloc, FrameReportsState>(
          builder: (context, state) {
            if (state is FrameReportsLoading) return const LoadingWidget();
            if (state is FrameReportsError) {
              return ErrorRetryWidget(
                message: state.message,
                onRetry: () => context.read<FrameReportsBloc>().add(
                  LoadShiftPackingReports(
                    machineNumber: query.machineNumber,
                    startDate: query.startDate,
                    endDate: query.endDate,
                  ),
                ),
              );
            }
            if (state is ShiftPackingReportsLoaded) {
              return PaginatedListView(
                items: state.reports,
                onRefresh: () async {
                  context.read<FrameReportsBloc>().add(
                    LoadShiftPackingReports(
                      machineNumber: query.machineNumber,
                      startDate: query.startDate,
                      endDate: query.endDate,
                    ),
                  );
                },
                emptyMessage: 'No packing reports yet',
                itemBuilder: (context, report, index) {
                  return ReportCard(
                    key: ValueKey(report.id),
                    title: '${report.machineNumber} — ${report.shift}',
                    subtitle:
                        '${DateFormat('dd MMM yyyy').format(report.date)} — Quality: ${report.qualityAcceptancePercentage.toStringAsFixed(1)}%',
                    trailing: '${report.packingEfficiency.toStringAsFixed(1)}%',
                    statusColor: report.packingEfficiency >= 90
                        ? AppTheme.successGreen
                        : AppTheme.warningYellow,
                    onDelete: report.id == null
                        ? null
                        : () => context.read<FrameReportsBloc>().add(
                            DeleteShiftPackingReport(report.id!),
                          ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ReportDetailPage(
                          title: 'Packing Report',
                          fields: [
                            ReportField(
                              'Date',
                              DateFormat('dd MMM yyyy').format(report.date),
                            ),
                            ReportField('Machine', report.machineNumber),
                            ReportField('Shift', report.shift),
                            ReportField(
                              'Total Rejected Weight',
                              '${report.totalRejectedWeight.toStringAsFixed(3)} kg',
                            ),
                            ReportField(
                              'Quality Acceptance',
                              '${report.qualityAcceptancePercentage.toStringAsFixed(1)}%',
                            ),
                            ReportField(
                              'Packing Efficiency',
                              '${report.packingEfficiency.toStringAsFixed(1)}%',
                            ),
                          ],
                          sections: [
                            ReportSection(
                              title: 'Packing Items',
                              items: report.lineItems
                                  .map(
                                    (li) => ReportSectionItem(
                                      fields: [
                                        ReportField('Section', li.section),
                                        ReportField('Density', li.density),
                                        ReportField('Color', li.color),
                                        ReportField(
                                          'Length',
                                          '${li.length} ft',
                                        ),
                                        ReportField(
                                          'Production Qty',
                                          '${li.productionQuantity}',
                                        ),
                                        ReportField('Packed', '${li.packed}'),
                                        ReportField(
                                          'Rejected (Quality)',
                                          '${li.rejectedQuality}',
                                        ),
                                        ReportField(
                                          'Rejected Weight',
                                          '${li.rejectedWeight.toStringAsFixed(3)} kg',
                                        ),
                                      ],
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            }
            return const LoadingWidget();
          },
        );
      },
    );
  }
}
