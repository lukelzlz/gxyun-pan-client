import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guanxingyun_pan_client/src/guanxingyun_api.dart';
import 'package:http/http.dart' as http;

void main() {
  test('uploadUserFile sends multipart request with auth, folder id, and file metadata', () async {
    final client = _RecordingClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.toString(), contains('_action=uploadUserFile'));
      expect(request.headers['X-API-KEY'], 'demo-key');
      expect(request.fields['folder_id'], '42');
      expect(request.files, hasLength(1));
      expect(request.files.single.field, 'file');
      expect(request.files.single.filename, 'demo.txt');
      expect(request.files.single.contentType.mimeType, 'text/plain');
      return http.StreamedResponse(
        Stream.value(utf8.encode('{"code":0,"data":{"fileID":"1"}}')),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final api = GuanxingyunApiClient(client: client);
    final tempDir = await Directory.systemTemp.createTemp('gxy-upload-test');
    addTearDown(() => tempDir.delete(recursive: true));
    final localFile = File('${tempDir.path}/demo.txt');
    await localFile.writeAsString('hello');

    await api.uploadUserFile(
      'demo-key',
      file: XFile(
        localFile.path,
        name: 'demo.txt',
        mimeType: 'text/plain',
      ),
      folderId: 42,
    );
  });
}

class _RecordingClient extends http.BaseClient {
  _RecordingClient(this._handler);

  final Future<http.StreamedResponse> Function(http.MultipartRequest request) _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request is! http.MultipartRequest) {
      throw StateError('Expected MultipartRequest, got ${request.runtimeType}');
    }
    return _handler(request);
  }
}
