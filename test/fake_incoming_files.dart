import 'dart:ui';

import 'package:doc_viewer/features/file_manager/incoming_files.dart';
import 'package:doc_viewer/features/file_manager/local_file.dart';

class FakeIncomingFiles implements IncomingFiles {
  FakeIncomingFiles([this.waiting]);

  LocalFile? waiting;
  bool unreadable = false;
  int returns = 0;
  VoidCallback? _onArrival;

  void arrive(LocalFile file) {
    waiting = file;
    _onArrival!();
  }

  @override
  void listen(VoidCallback onArrival) => _onArrival = onArrival;

  @override
  Future<LocalFile?> take() async {
    if (unreadable) throw Exception('unreadable');
    final file = waiting;
    waiting = null;
    return file;
  }

  @override
  Future<void> returnToSender() async => returns++;
}
