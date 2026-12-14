import 'package:flutter_bloc/flutter_bloc.dart';

import 'brews_list_state.dart';

class BrewsListCubit extends Cubit<BrewsListState> {
  BrewsListCubit() : super(const BrewsListLoading());
}
