import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../domain/book.dart';

/// Where the book, the slip photos and export files live.
///
/// Behind an interface so the screens and the store can be tested without a
/// phone. There is no server and no sync: nothing here opens a socket.
abstract class BookRepository {
  /// Whether anything written here survives the app closing.
  bool get isPersistent;

  Future<Book> load();

  /// Writes the whole book. Returns false if the platform refused.
  Future<bool> save(Book book);

  /// Keeps a slip photo and returns where it is, or null on failure.
  Future<String?> savePhoto(String slipId, Uint8List bytes);

  /// Writes an export file for the share sheet and returns its path.
  Future<String?> writeExport(String fileName, String content);

  /// Deletes the book and every photo.
  Future<void> clear();
}

/// One JSON file plus a folder of photos, in the app's own documents folder.
///
/// A gate book is a few thousand slips at most; a file a person can open
/// and read beats a database engine for that.
class FileBookRepository implements BookRepository {
  FileBookRepository(this.root);

  final Directory root;

  File get _book => File('${root.path}/book.json');
  Directory get _photos => Directory('${root.path}/photos');
  Directory get _exports => Directory('${root.path}/exports');

  @override
  bool get isPersistent => true;

  @override
  Future<Book> load() async {
    try {
      if (!await _book.exists()) return Book.empty;
      return Book.fromJson(jsonDecode(await _book.readAsString()));
    } on FormatException {
      // A corrupt file is kept aside, not overwritten, so it can be rescued.
      await _book.rename('${_book.path}.corrupt-${_stamp()}');
      return Book.empty;
    } on FileSystemException {
      return Book.empty;
    }
  }

  @override
  Future<bool> save(Book book) async {
    try {
      await root.create(recursive: true);
      // Write-then-rename, so a crash mid-write never leaves half a book.
      final tmp = File('${_book.path}.tmp');
      await tmp.writeAsString(jsonEncode(book.toJson()), flush: true);
      await tmp.rename(_book.path);
      return true;
    } on FileSystemException {
      return false;
    }
  }

  @override
  Future<String?> savePhoto(String slipId, Uint8List bytes) async {
    try {
      await _photos.create(recursive: true);
      final f = File('${_photos.path}/$slipId.jpg');
      await f.writeAsBytes(bytes, flush: true);
      return f.path;
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<String?> writeExport(String fileName, String content) async {
    try {
      await _exports.create(recursive: true);
      final f = File('${_exports.path}/$fileName');
      await f.writeAsString(content, flush: true);
      return f.path;
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<void> clear() async {
    for (final e in [_book, _photos, _exports]) {
      try {
        if (await e.exists()) await e.delete(recursive: true);
      } on FileSystemException {
        // Already gone or locked; the in-memory book is emptied regardless.
      }
    }
  }

  static String _stamp() => DateTime.now().millisecondsSinceEpoch.toString();
}

/// Keeps everything in memory: for tests, and for a phone that would not
/// give the app a folder (the app then says nothing is being kept).
class MemoryBookRepository implements BookRepository {
  MemoryBookRepository({this.isPersistent = false, Book? initial})
    : stored = initial;

  @override
  final bool isPersistent;

  Book? stored;
  final Map<String, Uint8List> photos = {};
  final Map<String, String> exports = {};

  @override
  Future<Book> load() async => stored ?? Book.empty;

  @override
  Future<bool> save(Book book) async {
    stored = book;
    return isPersistent;
  }

  @override
  Future<String?> savePhoto(String slipId, Uint8List bytes) async {
    photos[slipId] = bytes;
    return 'memory://$slipId.jpg';
  }

  @override
  Future<String?> writeExport(String fileName, String content) async {
    exports[fileName] = content;
    return 'memory://$fileName';
  }

  @override
  Future<void> clear() async {
    stored = null;
    photos.clear();
    exports.clear();
  }
}
