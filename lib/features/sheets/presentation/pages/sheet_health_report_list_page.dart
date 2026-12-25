import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../../core/services/dropdown_config_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../../../core/widgets/report_detail_page.dart';
import '../../../../core/widgets/report_list_page_shell.dart';
import '../bloc/sheet_reports_bloc.dart';
import 'sheet_health_report_page.dart';

class SheetHealthReportListPage extends StatelessWidget {
  const SheetHealthReportListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ReportListPageShell(
      refreshBloc: context.read<SheetReportsBloc>(),
      refreshWhen: (state) => state is SheetReportsSubmitted,
      title: 'Sheet Machine Health Reports',
      machines: ddp.sheetMachines,
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const SheetHealthReportPage(machineId: ''),
          ),
        ),
        child: const Icon(Icons.add),
      ),
      onQueryChanged: (q) => context.read<SheetReportsBloc>().add(
        LoadSheetHealthReports(
          machineNumber: q.machineNumber,
          startDate: q.startDate,
          endDate: q.endDate,
        ),
      ),
      bodyBuilder: (context, query) {
        return BlocBuilder<SheetReportsBloc, SheetReportsState>(
          builder: (context, state) => _buildBody(context, state, query),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    SheetReportsState state,
    ReportListQuery query,
  ) {
    if (state is SheetReportsLoading) return const LoadingWidget();
    if (state is SheetReportsError) {
      return ErrorRetryWidget(
        message: state.message,
        onRetry: () => context.read<SheetReportsBloc>().add(
          LoadSheetHealthReports(
            machineNumber: query.machineNumber,
            startDate: query.startDate,
            endDate: query.endDate,
          ),
        ),
      );
    }
    if (state is SheetHealthReportsLoaded) {
      return PaginatedListView(
        items: state.reports,
        onRefresh: () async {
          context.read<SheetReportsBloc>().add(
            LoadSheetHealthReports(
              machineNumber: query.machineNumber,
              startDate: query.startDate,
              endDate: query.endDate,
            ),
          );
        },
        emptyMessage: 'No sheet machine health reports yet',
        itemBuilder: (context, report, index) {
          return ReportCard(
            key: ValueKey(report.id),
            title: '${report.machineNumber} - ${report.shift}',
            subtitle:
                '${DateFormat('dd MMM yyyy').format(report.date)} - ${report.entries.length} item(s)',
            trailing:
                '${report.totalMaintenanceDurationHours.toStringAsFixed(1)}h',
            statusColor: AppTheme.pendingBlue,
            onDelete: report.id == null
                ? null
                : () => context.read<SheetReportsBloc>().add(
                      DeleteSheetHealthReport(report.id!),
                    ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ReportDetailPage(
                  title: 'Machine Health Report',
                  fields: [
                    ReportField(
                      'Date',
                      DateFormat('dd MMM yyyy').format(report.date),
                    ),
                    ReportField('Machine', report.machineNumber),
                    ReportField('Shift', report.shift),
                    ReportField(
                      'Total Maintenance Duration',
                      '${report.totalMaintenanceDurationHours.toStringAsFixed(2)}h',
                    ),
                  ],
                  sections: [
                    ReportSection(
                      title: 'Maintenance Entries',
                      itemLabel: 'Entry',
                      items: report.entries
                          .map(
                            (e) => ReportSectionItem(
                              heading: e.maintenanceItem,
                              fields: [
                                ReportField(
                                  'Start',
                                  DateFormat('hh:mm a').format(e.startTime),
                                ),
                                ReportField(
                                  'End',
                                  DateFormat('hh:mm a').format(e.endTime),
                                ),
                                ReportField(
                                  'Duration',
                                  '${e.durationHours.toStringAsFixed(2)}h',
                                ),
                                ReportField('Person', e.personDoingMaintenance),
                                ReportField('Description', e.description),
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
  }
}
