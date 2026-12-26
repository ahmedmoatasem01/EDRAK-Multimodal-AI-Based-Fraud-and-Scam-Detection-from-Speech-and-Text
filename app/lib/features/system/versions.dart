import 'package:edrak/data/models/rest.dart';

/// The version of the protocol in Appendix C that this app speaks.
const appProtocol = 1;

/// Whether the server no longer takes this app. An unknown [version] is not too old: a mistake here shuts everybody out.
bool isTooOld(String? version, ServerConfig? config) {
  if (config == null) return false;
  if (config.protocol > appProtocol) return true;
  final mine = _numbers(version);
  final needed = _numbers(config.minAppVersion);
  if (mine == null || needed == null) return false;
  for (var i = 0; i < 3; i++) {
    if (mine[i] != needed[i]) return mine[i] < needed[i];
  }
  return false;
}

/// "1.4.0+12" and "1.4.0-pilot" are 1.4.0.
List<int>? _numbers(String? version) {
  final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(version ?? '');
  if (match == null) return null;
  return [for (var i = 1; i <= 3; i++) int.parse(match[i]!)];
}
