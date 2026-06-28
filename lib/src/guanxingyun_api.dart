import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'models.dart';

class GuanxingyunApiClient {
  GuanxingyunApiClient({http.Client? client})
    : _client = client ?? http.Client();

  static const _endpoint =
      'https://www.guanxingyun.com/addons?_plugin=gxyun_pan&_controller=index&_action=';

  final http.Client _client;

  Future<void> checkSubscription(String apiKey) async {
    await _postJson(
      action: 'checkSubscription',
      apiKey: apiKey,
      body: const {},
      tolerateNotFound: true,
    );
  }

  Future<int?> createUserDirectory(String apiKey, {String? folderPrefix}) async {
    final body = <String, dynamic>{
      'folder_prefix': folderPrefix?.trim(),
    }..removeWhere((_, value) => value == null || value == '');
    final data = await _postJson(
      action: 'createUserDirectory',
      apiKey: apiKey,
      body: body,
    );
    return int.tryParse((data['dirID'] ?? data['dirId'] ?? '').toString());
  }

  Future<FileListResult> getFileList(String apiKey, {int? folderId}) async {
    final body = <String, dynamic>{
      'folder_id': folderId,
    }..removeWhere((_, value) => value == null);
    final data = await _postJson(
      action: 'getFileList',
      apiKey: apiKey,
      body: body,
    );
    final rawList = (data['fileList'] as List?) ?? const [];
    final items =
        rawList
            .whereType<Map>()
            .map((item) => DriveEntry.fromJson(Map<String, dynamic>.from(item)))
            .toList()
          ..sort((a, b) {
            if (a.isFolder != b.isFolder) {
              return a.isFolder ? -1 : 1;
            }
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });
    return FileListResult(
      items: items,
      lastFileId: data['lastFileId']?.toString(),
    );
  }

  Future<void> createFolder(
    String apiKey, {
    required String folderName,
    int? parentFolderId,
  }) async {
    final body = <String, dynamic>{
      'folder_name': folderName,
      'parent_folder_id': parentFolderId,
    }..removeWhere((_, value) => value == null);
    await _postJson(
      action: 'createFolder',
      apiKey: apiKey,
      body: body,
    );
  }

  Future<String?> uploadUserFile(
    String apiKey, {
    required XFile file,
    int? folderId,
  }) async {
    final uri = Uri.parse('${_endpoint}uploadUserFile');
    final multipartFile = await _buildMultipartFile(file);
    final request =
        http.MultipartRequest('POST', uri)
          ..headers['X-API-KEY'] = apiKey
          ..fields.addAll({
            if (folderId != null) 'folder_id': folderId.toString(),
          })
          ..files.add(multipartFile);

    final response = await http.Response.fromStream(await _client.send(request));
    final data = _decodeResponse(response);
    _ensureSuccess(data, tolerateNotFound: false);
    final payload = Map<String, dynamic>.from(data['data'] as Map? ?? const {});
    return payload['fileID']?.toString();
  }

  Future<http.MultipartFile> _buildMultipartFile(XFile file) async {
    final contentType = _mediaTypeFromMime(file.mimeType);
    if (file.path.isNotEmpty) {
      return http.MultipartFile.fromPath(
        'file',
        file.path,
        filename: file.name,
        contentType: contentType,
      );
    }
    return http.MultipartFile.fromBytes(
      'file',
      await file.readAsBytes(),
      filename: file.name,
      contentType: contentType,
    );
  }

  Future<void> deleteItems(
    String apiKey, {
    List<String> fileIds = const [],
    List<String> folderIds = const [],
  }) async {
    await _postJson(
      action: 'deleteFile',
      apiKey: apiKey,
      body: {
        if (fileIds.isNotEmpty) 'file_ids': fileIds,
        if (folderIds.isNotEmpty) 'folder_ids': folderIds,
      },
    );
  }

  Future<List<DriveEntry>> getRecycleFiles(String apiKey) async {
    final data = await _postJson(
      action: 'getRecycleFiles',
      apiKey: apiKey,
      body: const {},
    );
    final rawList =
        (data['fileList'] as List?) ??
        (data['recycleList'] as List?) ??
        const [];
    return rawList
        .whereType<Map>()
        .map((item) => DriveEntry.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<void> recoverItems(
    String apiKey, {
    List<String> fileIds = const [],
    List<String> folderIds = const [],
  }) async {
    await _postJson(
      action: 'recoverFile',
      apiKey: apiKey,
      body: {
        if (fileIds.isNotEmpty) 'file_ids': fileIds,
        if (folderIds.isNotEmpty) 'folder_ids': folderIds,
      },
    );
  }

  Future<void> permanentDeleteItems(
    String apiKey, {
    List<String> fileIds = const [],
    List<String> folderIds = const [],
  }) async {
    await _postJson(
      action: 'permanentDelete',
      apiKey: apiKey,
      body: {
        if (fileIds.isNotEmpty) 'file_ids': fileIds,
        if (folderIds.isNotEmpty) 'folder_ids': folderIds,
      },
    );
  }

  Future<ShareLinkResult> createShareLink(
    String apiKey, {
    required String fileId,
    String? password,
    int expireDays = -1,
  }) async {
    final data = await _postJson(
      action: 'createShareLink',
      apiKey: apiKey,
      body: {
        'file_id': fileId,
        'expire_days': expireDays,
        if (password != null && password.isNotEmpty) 'password': password,
      },
    );
    return ShareLinkResult.fromJson(data);
  }

  Future<Map<String, dynamic>> _postJson({
    required String action,
    required String apiKey,
    required Map<String, dynamic> body,
    bool tolerateNotFound = false,
  }) async {
    final response = await _client.post(
      Uri.parse('$_endpoint$action'),
      headers: {
        'Content-Type': 'application/json',
        'X-API-KEY': apiKey,
      },
      body: jsonEncode(body),
    );
    final json = _decodeResponse(response);
    _ensureSuccess(json, tolerateNotFound: tolerateNotFound);
    return Map<String, dynamic>.from(json['data'] as Map? ?? const {});
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    final body = response.body.trim();
    if (body.isEmpty) {
      throw const ApiException('服务器返回了空响应。');
    }

    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const ApiException('服务器返回了无法识别的数据格式。');
    }
    return decoded;
  }

  void _ensureSuccess(
    Map<String, dynamic> json, {
    required bool tolerateNotFound,
  }) {
    final code = int.tryParse((json['code'] ?? '').toString()) ?? -1;
    if (code == 0) {
      return;
    }
    if (tolerateNotFound && code == 404) {
      return;
    }
    throw ApiException(
      (json['message'] ?? '请求失败').toString(),
      code: code,
    );
  }
}

MediaType? _mediaTypeFromMime(String? mimeType) {
  if (mimeType == null || mimeType.trim().isEmpty) {
    return null;
  }
  return MediaType.parse(mimeType);
}
