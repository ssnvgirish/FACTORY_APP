import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../theme/app_theme.dart';
import '../utils/machine_access.dart';
import '../utils/report_week_range.dart';
import 'common_widgets.dart';

class ReportListQuery {
  final String? machineNumber;
  final DateTime startDate;
  final DateTime endDate;

  const ReportListQuery({
    this.machineNumber,
    required this.startDate,
    required this.endDate,
  });
}

/// List page chrome: FAB stays at the bottom-right, filters sit at the top.
class ReportListPageShell extends StatefulWidget {
  final String title;
  final List<String> machines;
  final Widget? floatingActionButton;
  final void Function(ReportListQuery query) onQueryChanged;
  final Widget Function(BuildContext context, ReportListQuery query)
  bodyBuilder;

  /// When set, a successful save reloads the list with the filters on screen.
  final BlocBase<dynamic>? refreshBloc;
  final bool Function(dynamic state)? refreshWhen;

  const ReportListPageShell({
    super.key,
    required this.title,
    this.machines = const [],
    required this.onQueryChanged,
    required this.bodyBuilder,
    this.floatingActionButton,
    this.refreshBloc,
    this.refreshWhen,
  });

  @override
  State<ReportListPageShell> createState() => _ReportListPageShellState();
}

class _ReportListPageShellState extends State<ReportListPageShell> {
  String? _machine;
  late List<String> _allowedMachines;
  late bool _restricted;
  late DateTime _fromDate;
  late DateTime _toDate;
  late ReportListQuery _activeQuery;
  StreamSubscription<dynamic>? _refreshSub;

  @override
  void initState() {
    super.initState();
    // Machine operators see only their assigned machines; everyone else sees
    // the full list. When restricted, the machine filter is forced to one of
    // the operator's machines so the query is never sent for "all machines".
    _allowedMachines = allowedMachines(context, widget.machines);
    _restricted = _allowedMachines.length != widget.machines.length;
    if (_restricted && _allowedMachines.isNotEmpty) {
      _machine = _allowedMachines.first;
    }

    final range = ReportWeekRange.initial();
    _fromDate = range.start;
    _toDate = range.end;
    _activeQuery = _buildQuery();
    _subscribeRefresh();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !(_restricted && _allowedMachines.isEmpty)) {
        widget.onQueryChanged(_activeQuery);
      }
    });
  }

  @override
  void didUpdateWidget(covariant ReportListPageShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.refreshBloc, widget.refreshBloc)) {
      _subscribeRefresh();
    }
  }

  @override
  void dispose() {
    _refreshSub?.cancel();
    super.dispose();
  }

  void _subscribeRefresh() {
    _refreshSub?.cancel();
    _refreshSub = null;
    final bloc = widget.refreshBloc;
    if (bloc == null || widget.refreshWhen == null) return;
    _refreshSub = bloc.stream.listen((state) {
      final when = widget.refreshWhen;
      if (!mounted || when == null || !when(state) || !_isValidRange) return;
      widget.onQueryChanged(_activeQuery);
    });
  }

  bool get _isValidRange => !_toDate.isBefore(_fromDate);

  ReportListQuery _buildQuery() => ReportListQuery(
    machineNumber: _machine,
    startDate: _fromDate,
    endDate: _toDate,
  );

  void _updateQueryIfValid() {
    if (!_isValidRange) return;
    _activeQuery = _buildQuery();
    widget.onQueryChanged(_activeQuery);
  }

  Future<void> _pickDate({required bool isFromDate}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFromDate ? _fromDate : _toDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (!mounted || picked == null) return;

    final normalizedPicked = ReportWeekRange.dateOnly(picked);

    setState(() {
      if (isFromDate) {
        _fromDate = normalizedPicked;
      } else {
        _toDate = normalizedPicked;
      }
    });
    _updateQueryIfValid();
  }

  Widget _dateField({
    required String label,
    required DateTime value,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, isDense: true),
          child: Text(DateFormat('dd MMM yyyy').format(value)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_restricted && _allowedMachines.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: const EmptyStateWidget(
          message: 'You don\'t have access to any machines in this section',
          icon: Icons.lock_outline,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      floatingActionButton: widget.floatingActionButton,
      body: Column(
        children: [
          Material(
            color: AppTheme.surfaceLight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (_allowedMachines.isNotEmpty) ...[
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            key: ValueKey(_machine ?? 'all'),
                            initialValue: _machine ?? '',
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Machine',
                              isDense: true,
                            ),
                            items: [
                              if (!_restricted)
                                const DropdownMenuItem<String>(
                                  value: '',
                                  child: Text('All machines'),
                                ),
                              ..._allowedMachines.map(
                                (machine) => DropdownMenuItem(
                                  value: machine,
                                  child: Text(machine),
                                ),
                              ),
                            ],
                            onChanged: (value) {
                              setState(() {
                                _machine = value == null || value.isEmpty
                                    ? null
                                    : value;
                              });
                              _updateQueryIfValid();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      _dateField(
                        label: 'From Date',
                        value: _fromDate,
                        onTap: () => _pickDate(isFromDate: true),
                      ),
                      const SizedBox(width: 8),
                      _dateField(
                        label: 'To Date',
                        value: _toDate,
                        onTap: () => _pickDate(isFromDate: false),
                      ),
                    ],
                  ),
                  if (!_isValidRange)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'To Date cannot be before From Date',
                        style: TextStyle(color: AppTheme.errorRed),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(child: widget.bodyBuilder(context, _activeQuery)),
        ],
      ),
    );
  }
}
