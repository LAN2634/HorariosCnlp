import 'dart:io';
import 'package:file_picker/file_picker.dart';

abstract class FileImporter {
  Future<List<int>?> pickFile();
}

class FileImporterIO implements FileImporter {
  @override
  Future<List<int>?> pickFile() async {
    final result = await FilePicker.platform.pickFiles();
    if (result == null) return null;
    return result.files.first.bytes ?? File(result.files.first.path!).readAsBytes();
  }
}

FileImporter getFileImporter() => FileImporterIO();
