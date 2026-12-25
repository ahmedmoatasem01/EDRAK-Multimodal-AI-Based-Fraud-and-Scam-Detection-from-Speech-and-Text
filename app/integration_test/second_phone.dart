import 'package:edrak/config.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/repositories/server_backend.dart';
import 'package:flutter_test/flutter_test.dart';

/// The phone of another person: the same connection to the server, without pages.
ServerBackend secondPhone() {
  final backend = ServerBackend(
    url: Config.serverUrl,
    phone: _Memory(),
    version: () async => '0.1.0',
  );
  addTearDown(backend.close);
  return backend;
}

class _Memory implements OnPhone {
  final _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<String?> need(String key) async => _values[key];

  @override
  Future<void> keep(String key, String value) async => _values[key] = value;

  @override
  Future<void> clear() async => _values.clear();

  @override
  Future<void> write(String key, String? value) async =>
      value == null ? _values.remove(key) : _values[key] = value;
}
