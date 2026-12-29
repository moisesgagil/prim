import '../../API/endpoint.dart';

/// Tablas y procesos que solo existen en el iDempiere de Panamá.
class PanamaEndPoints {
  static String get fePACConfig => '${Base.baseURL}/api/v1/models/FE_PAC_Config';
  static String get fePAC => '${Base.baseURL}/api/v1/models/FE_PAC';
  static String get syncFE => '${Base.baseURL}/api/v1/processes/factelecsyncinvoice';
}
