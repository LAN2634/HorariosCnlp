abstract class FileImporter {
  Future<List<int>?> pickFile();
}

FileImporter getFileImporter() => throw UnimplementedError();
