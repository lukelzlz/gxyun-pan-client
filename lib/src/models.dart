class ApiException implements Exception {
  const ApiException(this.message, {this.code});

  final String message;
  final int? code;

  @override
  String toString() => message;
}

class DriveEntry {
  const DriveEntry({
    required this.id,
    required this.name,
    required this.isFolder,
    this.size,
    this.rawType,
  });

  final String id;
  final String name;
  final bool isFolder;
  final int? size;
  final dynamic rawType;

  factory DriveEntry.fromJson(Map<String, dynamic> json) {
    final fileId = _stringValue(
      json['fileId'] ?? json['file_id'] ?? json['id'] ?? json['fileID'],
    );
    final folderId = _stringValue(
      json['folderId'] ?? json['folder_id'] ?? json['dirID'],
    );
    final rawType = json['type'];
    final isFolder =
        json['isFolder'] == true ||
        json['is_folder'] == true ||
        rawType == 1 ||
        rawType == 'folder' ||
        (folderId != null && fileId == null);

    return DriveEntry(
      id: folderId ?? fileId ?? '',
      name:
          _stringValue(
            json['filename'] ??
                json['file_name'] ??
                json['folder_name'] ??
                json['folderName'] ??
                json['name'],
          ) ??
          '未命名',
      isFolder: isFolder,
      size: _intValue(json['size']),
      rawType: rawType,
    );
  }
}

class FileListResult {
  const FileListResult({required this.items, this.lastFileId});

  final List<DriveEntry> items;
  final String? lastFileId;
}

class ShareLinkResult {
  const ShareLinkResult({
    required this.url,
    this.shareId,
    this.expireTime,
  });

  final String url;
  final String? shareId;
  final String? expireTime;

  factory ShareLinkResult.fromJson(Map<String, dynamic> json) {
    return ShareLinkResult(
      url: _stringValue(json['share_url']) ?? '',
      shareId: _stringValue(json['share_id']),
      expireTime: _stringValue(json['expire_time']),
    );
  }
}

class FolderNode {
  const FolderNode({required this.id, required this.name});

  final int? id;
  final String name;
}

String? _stringValue(dynamic value) {
  if (value == null) {
    return null;
  }
  return value.toString();
}

int? _intValue(dynamic value) {
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  return int.tryParse(value.toString());
}
