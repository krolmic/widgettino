import 'package:flutter_bloc/flutter_bloc.dart';

import 'brew_stats_state.dart';

class BrewStatsCubit extends Cubit<BrewStatsState> {
  BrewStatsCubit() : super(const BrewStatsLoading());
}
