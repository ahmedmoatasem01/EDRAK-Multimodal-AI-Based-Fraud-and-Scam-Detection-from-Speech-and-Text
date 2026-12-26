import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

final soundFilesProvider = Provider<SoundFiles>(
  (_) => SoundFiles(getTemporaryDirectory),
);

/// The phone records into a file and plays from a file, and neither is encrypted. So such a file lives only for that
/// moment, in the part of the phone that no other app sees and no backup takes. The sound is kept in the database.
class SoundFiles {
  SoundFiles(this._place);

  final Future<Directory> Function() _place;
  int _number = 0;

  Future<Directory> get _folder async =>
      Directory('${(await _place()).path}/sound');

  /// The place for a new one. There is nothing in it yet.
  Future<File> next() async {
    final folder = await _folder;
    await folder.create(recursive: true);
    return File('${folder.path}/${_number++}.m4a');
  }

  Future<void> remove(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // It is gone already, or [clear] takes it away.
    }
  }

  /// At the start of the app: what was left when it was closed in the middle.
  Future<void> clear() async {
    try {
      await (await _folder).delete(recursive: true);
    } on FileSystemException {
      // There was nothing.
    }
  }
}
