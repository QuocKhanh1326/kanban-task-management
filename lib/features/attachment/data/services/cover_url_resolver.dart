import '../datasources/attachment_remote_data_source.dart';
import '../repositories/attachment_repository_impl.dart';

class CoverUrlResolverImpl {
  final AttachmentRemoteDataSource remote;
  CoverUrlResolverImpl(this.remote);

  Future<String?> resolve(String source) async {
    final path = AttachmentRepositoryImpl.extractStoragePath(source);
    if (path.isEmpty || path.startsWith('http')) return null;
    if (source.contains('/covers/')) {
      try {
        return await remote.createCoverSignedUrl(path: path, expiresIn: 3600);
      } catch (_) {
        return null;
      }
    }
    try {
      return await remote.createSignedUrl(path: path, expiresIn: 315360000);
    } catch (_) {
      try {
        return await remote.createCoverSignedUrl(path: path, expiresIn: 3600);
      } catch (_) {
        return null;
      }
    }
  }
}
