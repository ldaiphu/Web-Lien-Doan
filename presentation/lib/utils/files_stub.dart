import 'package:data/data.dart';

/// Outside the browser there is no file chooser: tests and tools hand [pickFile] its file here.
Future<PickedFile?> Function()? debugPickFile;

Future<PickedFile?> pickFile({String accept = '', int? maxBytes}) async => debugPickFile?.call();

void openUrl(String url) {}
