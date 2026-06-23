import 'package:file_picker/file_picker.dart';

class FilePickerService {
  Future<String?> pickFile() async {
    FilePickerResult? result =
        await FilePicker.platform.pickFiles();

    if (result != null) {
      return result.files.single.path;
    }

    return null;
  }

  Future<String?> pickDirectory() async {
    return await FilePicker.platform.getDirectoryPath();
  }
}