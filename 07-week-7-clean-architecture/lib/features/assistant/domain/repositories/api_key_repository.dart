abstract interface class ApiKeyRepository {
  Future<String?> read();
  Future<void> save(String key);
  Future<void> delete();
}
