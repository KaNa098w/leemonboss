import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class OrganizationSelectionLocalDataSource {
  OrganizationSelectionLocalDataSource(this._storage, {required String scope})
    : _key = 'director_selected_organization:$scope';

  final FlutterSecureStorage _storage;
  final String _key;

  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (error) {
      debugPrint('Could not restore organization selection: $error');
      return null;
    }
  }

  Future<void> save(String organizationId) async {
    try {
      await _storage.write(key: _key, value: organizationId);
    } catch (error) {
      debugPrint('Could not save organization selection: $error');
    }
  }
}
