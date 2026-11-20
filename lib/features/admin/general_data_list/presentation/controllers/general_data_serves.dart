import '../../data/models/employee_data_model.dart';
import '../../../../../platform/tenant_scope.dart';

class GeneralDataServes {
  final List<GeneralDataModel> employeeDataList = [];
  final List<GeneralDataModel> sellersDataList = [];
  final List<GeneralDataModel> inCompleteDataList = [];

  // singleton pattern
  static final GeneralDataServes _instance = GeneralDataServes._internal();
  factory GeneralDataServes() => PlatformRuntime.installed
      ? PlatformRuntime.scoped('general-data-service', GeneralDataServes._internal) : _instance;
  GeneralDataServes._internal();
}
