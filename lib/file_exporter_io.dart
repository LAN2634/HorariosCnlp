import 'dart:io';
import 'package:path_provider/path_provider.dart';

abstract class FileExporter {
  Future<void> saveFile(String fileName, List<int> bytes);
}

class FileExporterIO implements FileExporter {
  @override
  Future<void> saveFile(String fileName, List<int> bytes) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes);
  }
}

FileExporter getFileExporter() => FileExporterIO();
