import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../features/auth/domain/entities/user_entity.dart';
import '../../features/auth/presentation/bloc/auth_bloc.dart';

/// True when [user] is a machine operator holding no broader role, so their
/// access must be restricted to their assigned machines.
bool isRestrictedOperator(AppUser user) =>
    user.isMachineOperator &&
    !user.isFramesSenior &&
    !user.isSheetSenior &&
    !user.isPlantManager &&
    !user.isAdmin &&
    !user.isQualityPacking;

/// The subset of [allMachines] the current user may view. Restricted
/// operators see only their assigned machines; everyone else sees the full
/// list (senior operators, plant managers and admins can view all). Returns
/// [allMachines] when there is no AuthBloc in scope (e.g. unit tests).
List<String> allowedMachines(BuildContext context, List<String> allMachines) {
  AppUser? user;
  try {
    final state = context.read<AuthBloc>().state;
    user = state is AuthAuthenticated ? state.user : null;
  } catch (_) {
    user = null;
  }
  if (user == null || !isRestrictedOperator(user)) return allMachines;
  return allMachines.where(user.assignedMachines.contains).toList();
}
