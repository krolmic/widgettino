import 'package:flutter_bloc/flutter_bloc.dart';

import 'brew_detail_state.dart';

class BrewDetailCubit extends Cubit<BrewDetailState> {
  BrewDetailCubit() : super(const BrewDetailLoading());
}
