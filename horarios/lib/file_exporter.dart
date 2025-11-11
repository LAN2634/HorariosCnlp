abstract class FileExporter {
  Future<void> saveFile(String fileName, List<int> bytes);
}

FileExporter getFileExporter() => throw UnimplementedError();
