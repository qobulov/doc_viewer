import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/app_icons.dart';
import '../../shared/save_files.dart';
import '../file_manager/file_icon.dart';
import '../file_manager/local_file.dart';
import 'viewer_scaffold.dart';

const _bytesPerRow = 16;
const _bytesPerBlock = 4096;

/// Any other file: its bytes as numbers and letters. Only the part on the
/// screen is read, so the size does not matter.
class BytesViewer extends StatefulWidget {
  const BytesViewer({super.key, required this.file});

  final LocalFile file;

  @override
  State<BytesViewer> createState() => _BytesViewerState();
}

class _BytesViewerState extends State<BytesViewer> {
  static const _maxBlocks = 32;

  RandomAccessFile? _open;
  int _length = 0;
  final _blocks = <int, Uint8List>{};

  @override
  void initState() {
    super.initState();
    try {
      final open = File(widget.file.path).openSync();
      _open = open;
      _length = open.lengthSync();
    } on FileSystemException {
      // The name and the size are still shown.
    }
  }

  @override
  void dispose() {
    _open?.closeSync();
    super.dispose();
  }

  Uint8List _row(int index) {
    final start = index * _bytesPerRow;
    final number = start ~/ _bytesPerBlock;
    final block = _blocks.remove(number) ?? _read(number);
    // The one that was used last is dropped last.
    _blocks[number] = block;
    if (_blocks.length > _maxBlocks) _blocks.remove(_blocks.keys.first);
    final from = start % _bytesPerBlock;
    return from >= block.length
        ? Uint8List(0)
        : Uint8List.sublistView(
            block,
            from,
            min(from + _bytesPerRow, block.length),
          );
  }

  Uint8List _read(int number) {
    try {
      return (_open!..setPositionSync(number * _bytesPerBlock)).readSync(
        _bytesPerBlock,
      );
    } on FileSystemException {
      return Uint8List(0);
    }
  }

  @override
  Widget build(BuildContext context) => ViewerScaffold(
    file: widget.file,
    body: CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _Head(widget.file)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverFixedExtentList.builder(
            itemExtent: 22,
            itemCount: (_length / _bytesPerRow).ceil(),
            itemBuilder: (context, index) => _Row(index, _row(index)),
          ),
        ),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.index, this.bytes);

  final int index;
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    String hex(int value, int length) =>
        value.toRadixString(16).toUpperCase().padLeft(length, '0');
    final numbers = [for (final byte in bytes) hex(byte, 2)].join(' ');
    final letters = String.fromCharCodes([
      for (final byte in bytes) byte > 0x20 && byte < 0x7F ? byte : 0xB7,
    ]);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '${hex(index * _bytesPerRow, 8)}  ',
              style: TextStyle(color: colors.outline),
            ),
            TextSpan(text: numbers.padRight(_bytesPerRow * 3 + 1)),
            TextSpan(
              text: letters,
              style: TextStyle(color: colors.primary),
            ),
          ],
        ),
        textScaler: TextScaler.noScaling,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.file);

  final LocalFile file;

  Future<void> _save(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    var message = l10n.saved;
    try {
      if (!await saveToPhone(file)) return;
    } catch (_) {
      message = l10n.cannotSaveFile;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
    child: Column(
      children: [
        FileIcon(name: file.name, size: 96),
        const SizedBox(height: 16),
        Text(
          file.extension.isEmpty
              ? context.l10n.unknownFile
              : context.l10n.fileOfType(file.extension.toUpperCase()),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(formatSize(file.size)),
        // A large file from another app's folder is not copied here.
        if (file.path.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(context.l10n.showsBytes, textAlign: TextAlign.center),
          if (!file.isOriginal) ...[
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: () => _save(context),
              icon: Icon(AppIcons.save),
              label: Text(context.l10n.saveToPhone),
            ),
          ],
        ],
      ],
    ),
  );
}
