import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'guanxingyun_api.dart';
import 'models.dart';
import 'settings_store.dart';

class GuanxingyunPanApp extends StatelessWidget {
  const GuanxingyunPanApp({super.key});

  @override
  Widget build(BuildContext context) {
    final baseTheme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF0F766E),
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: const Color(0xFFF3F7F6),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '观星云盘',
      theme: baseTheme,
      home: const DriveHomePage(),
    );
  }
}

class DriveHomePage extends StatefulWidget {
  const DriveHomePage({super.key});

  @override
  State<DriveHomePage> createState() => _DriveHomePageState();
}

class _DriveHomePageState extends State<DriveHomePage> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _store = SettingsStore();
  final _api = GuanxingyunApiClient();

  AppSettings? _settings;
  bool _initializing = true;
  bool _loading = false;
  bool _subscriptionChecked = false;
  String? _error;
  int? _currentFolderId;
  final List<FolderNode> _breadcrumbs = [const FolderNode(id: null, name: '根目录')];
  List<DriveEntry> _items = const [];
  List<DriveEntry> _recycleItems = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    try {
      final settings = await _store.load();
      if (!mounted) {
        return;
      }
      setState(() {
        _settings = settings;
        _initializing = false;
      });
      if (settings.apiKey.isNotEmpty) {
        await _refresh();
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _initializing = false;
        _error = '初始化失败：$error';
      });
    }
  }

  Future<void> _refresh() async {
    final settings = _settings;
    if (settings == null || settings.apiKey.isEmpty) {
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (!_subscriptionChecked) {
        try {
          await _api.checkSubscription(settings.apiKey);
        } on ApiException catch (error) {
          if (error.code != 404) {
            rethrow;
          }
        }
        _subscriptionChecked = true;
      }
      final result = await _api.getFileList(
        settings.apiKey,
        folderId: _currentFolderId,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _items = result.items;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _saveSettings(AppSettings settings) async {
    await _store.save(settings);
    if (!mounted) {
      return;
    }
    setState(() {
      _settings = settings;
      _subscriptionChecked = false;
    });
    if (settings.apiKey.isNotEmpty) {
      await _refresh();
    }
  }

  Future<void> _showSettingsDialog() async {
    final current = _settings ?? const AppSettings(apiKey: '', folderPrefix: '观星云盘');
    final apiKeyController = TextEditingController(text: current.apiKey);
    final prefixController = TextEditingController(text: current.folderPrefix);

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('连接设置'),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: apiKeyController,
                  decoration: const InputDecoration(
                    labelText: 'API Key',
                    hintText: '输入你的观星云 API Key',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: prefixController,
                  decoration: const InputDecoration(
                    labelText: '根目录前缀',
                    hintText: '首次创建根目录时使用',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('保存'),
            ),
          ],
        );
      },
    );

    if (saved == true) {
      await _saveSettings(
        current.copyWith(
          apiKey: apiKeyController.text.trim(),
          folderPrefix: prefixController.text.trim(),
        ),
      );
    }
  }

  Future<void> _createRootDirectory() async {
    final settings = _requireSettings();
    if (settings == null) {
      return;
    }
    await _runAction(() async {
      await _api.createUserDirectory(
        settings.apiKey,
        folderPrefix: settings.folderPrefix,
      );
      _showSnackBar('根目录创建成功。');
      await _refresh();
    });
  }

  Future<void> _createFolder() async {
    final settings = _requireSettings();
    if (settings == null) {
      return;
    }
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('新建文件夹'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '文件夹名称',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(controller.text.trim()),
              child: const Text('创建'),
            ),
          ],
        );
      },
    );

    if (name == null || name.isEmpty) {
      return;
    }

    await _runAction(() async {
      await _api.createFolder(
        settings.apiKey,
        folderName: name,
        parentFolderId: _currentFolderId,
      );
      _showSnackBar('已创建文件夹：$name');
      await _refresh();
    });
  }

  Future<void> _uploadFile() async {
    final settings = _requireSettings();
    if (settings == null) {
      return;
    }
    final file = await openFile();
    if (file == null) {
      return;
    }
    await _runAction(() async {
      await _api.uploadUserFile(
        settings.apiKey,
        file: file,
        folderId: _currentFolderId,
      );
      _showSnackBar('上传成功：${file.name}');
      await _refresh();
    });
  }

  Future<void> _openFolder(DriveEntry entry) async {
    final folderId = int.tryParse(entry.id);
    setState(() {
      _currentFolderId = folderId;
      _breadcrumbs.add(FolderNode(id: folderId, name: entry.name));
    });
    await _refresh();
  }

  Future<void> _jumpToCrumb(int index) async {
    setState(() {
      _breadcrumbs.removeRange(index + 1, _breadcrumbs.length);
      _currentFolderId = _breadcrumbs.last.id;
    });
    await _refresh();
  }

  Future<void> _deleteEntry(DriveEntry entry) async {
    final settings = _requireSettings();
    if (settings == null) {
      return;
    }
    final confirmed = await _confirm(
      title: '删除确认',
      content: '要把“${entry.name}”移入回收站吗？',
    );
    if (!confirmed) {
      return;
    }

    await _runAction(() async {
      await _api.deleteItems(
        settings.apiKey,
        fileIds: entry.isFolder ? const [] : [entry.id],
        folderIds: entry.isFolder ? [entry.id] : const [],
      );
      _showSnackBar('已移入回收站。');
      await _refresh();
    });
  }

  Future<void> _showShareDialog(DriveEntry entry) async {
    final settings = _requireSettings();
    if (settings == null) {
      return;
    }
    final passwordController = TextEditingController();
    final expireController = TextEditingController(text: '-1');

    final shouldCreate = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('分享 ${entry.name}'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: passwordController,
                  decoration: const InputDecoration(
                    labelText: '访问密码',
                    hintText: '可选',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: expireController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '有效天数',
                    hintText: '-1 表示永久',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('生成链接'),
            ),
          ],
        );
      },
    );

    if (shouldCreate != true) {
      return;
    }

    await _runAction(() async {
      final share = await _api.createShareLink(
        settings.apiKey,
        fileId: entry.id,
        password: passwordController.text.trim(),
        expireDays: int.tryParse(expireController.text.trim()) ?? -1,
      );
      if (!context.mounted) {
        return;
      }
      await Clipboard.setData(ClipboardData(text: share.url));
      // ignore: use_build_context_synchronously
      await showDialog<void>(
        // ignore: use_build_context_synchronously
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text('分享链接已生成'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(share.url),
                if (share.expireTime != null && share.expireTime!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('过期时间：${share.expireTime}'),
                  ),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('链接已复制到剪贴板。'),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('关闭'),
              ),
              FilledButton(
                onPressed: () async {
                  final uri = Uri.tryParse(share.url);
                  if (uri != null) {
                    await launchUrl(uri, mode: LaunchMode.platformDefault);
                  }
                },
                child: const Text('打开链接'),
              ),
            ],
          );
        },
      );
    });
  }

  Future<void> _showRecycleBin() async {
    final settings = _requireSettings();
    if (settings == null) {
      return;
    }
    await _runAction(() async {
      final items = await _api.getRecycleFiles(settings.apiKey);
      if (!mounted) {
        return;
      }
      setState(() {
        _recycleItems = items;
      });
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) {
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.75,
              child: Column(
                children: [
                  ListTile(
                    title: const Text('回收站'),
                    subtitle: Text('共 ${_recycleItems.length} 项'),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: _recycleItems.isEmpty
                        ? const Center(child: Text('回收站为空'))
                        : ListView.separated(
                            itemCount: _recycleItems.length,
                            separatorBuilder: (_, _) => const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final entry = _recycleItems[index];
                              return ListTile(
                                leading: Icon(
                                  entry.isFolder
                                      ? Icons.folder_open_outlined
                                      : Icons.insert_drive_file_outlined,
                                ),
                                title: Text(entry.name),
                                subtitle: Text(
                                  entry.isFolder
                                      ? '文件夹'
                                      : _formatSize(entry.size),
                                ),
                                trailing: Wrap(
                                  spacing: 8,
                                  children: [
                                    TextButton(
                                      onPressed: () async {
                                        await _recoverEntry(entry);
                                        if (context.mounted) {
                                          Navigator.of(context).pop();
                                        }
                                      },
                                      child: const Text('恢复'),
                                    ),
                                    TextButton(
                                      onPressed: () async {
                                        await _purgeEntry(entry);
                                        if (context.mounted) {
                                          Navigator.of(context).pop();
                                        }
                                      },
                                      child: const Text('彻底删除'),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    });
  }

  Future<void> _recoverEntry(DriveEntry entry) async {
    final settings = _requireSettings();
    if (settings == null) {
      return;
    }
    await _runAction(() async {
      await _api.recoverItems(
        settings.apiKey,
        fileIds: entry.isFolder ? const [] : [entry.id],
        folderIds: entry.isFolder ? [entry.id] : const [],
      );
      _showSnackBar('已恢复 ${entry.name}');
      await _refresh();
    });
  }

  Future<void> _purgeEntry(DriveEntry entry) async {
    final settings = _requireSettings();
    if (settings == null) {
      return;
    }
    final confirmed = await _confirm(
      title: '彻底删除确认',
      content: '彻底删除后无法恢复，确定继续吗？',
    );
    if (!confirmed) {
      return;
    }
    await _runAction(() async {
      await _api.permanentDeleteItems(
        settings.apiKey,
        fileIds: entry.isFolder ? const [] : [entry.id],
        folderIds: entry.isFolder ? [entry.id] : const [],
      );
      _showSnackBar('已彻底删除 ${entry.name}');
      await _refresh();
    });
  }

  AppSettings? _requireSettings() {
    final settings = _settings;
    if (settings == null || settings.apiKey.isEmpty) {
      _showSnackBar('请先在连接设置里填写 API Key。');
      unawaited(_showSettingsDialog());
      return null;
    }
    return settings;
  }

  Future<void> _runAction(Future<void> Function() action) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<bool> _confirm({
    required String title,
    required String content,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(title),
          content: Text(content),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  void _showSnackBar(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    return Scaffold(
      key: _scaffoldKey,
      endDrawer: _DetailsDrawer(
        settings: settings,
        loading: _loading,
        error: _error,
        itemCount: _items.length,
        currentFolderLabel: _breadcrumbs.last.name,
        hasApiKey: settings?.apiKey.isNotEmpty == true,
        onRecycleBin: _showRecycleBin,
        onCreateRoot: _createRootDirectory,
        onSettings: _showSettingsDialog,
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFE8F7F4),
              Color(0xFFF8FBFA),
              Color(0xFFEFF4FF),
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _HeaderBar(
                  onRefresh: _refresh,
                  onCreateFolder: _createFolder,
                  onUpload: _uploadFile,
                  onOpenSidebar: () => _scaffoldKey.currentState?.openEndDrawer(),
                  hasApiKey: settings?.apiKey.isNotEmpty == true,
                  loading: _loading,
                ),
                const SizedBox(height: 16),
                Expanded(child: _buildFilePanel()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilePanel() {
    if (_initializing) {
      return const Card(
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if ((_settings?.apiKey.isEmpty ?? true)) {
      return Card(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.key_outlined, size: 48),
                const SizedBox(height: 12),
                const Text('先配置 API Key，客户端就能开始连接观星云盘。'),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
                  icon: const Icon(Icons.tune_outlined),
                  label: const Text('打开侧边栏'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < _breadcrumbs.length; i++)
                        ActionChip(
                          label: Text(_breadcrumbs[i].name),
                          onPressed: _loading ? null : () => _jumpToCrumb(i),
                        ),
                    ],
                  ),
                ),
                if (_loading) const CircularProgressIndicator(),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFE9E7),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Color(0xFFB42318)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(_error!)),
                  ],
                ),
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child: _items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.cloud_outlined, size: 52),
                          const SizedBox(height: 12),
                          const Text('当前目录还没有内容。'),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            alignment: WrapAlignment.center,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _createFolder,
                                icon: const Icon(Icons.create_new_folder_outlined),
                                label: const Text('新建文件夹'),
                              ),
                              FilledButton.icon(
                                onPressed: _uploadFile,
                                icon: const Icon(Icons.upload_file_outlined),
                                label: const Text('上传文件'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: _items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final entry = _items[index];
                      return _FileTile(
                        entry: entry,
                        onOpen: entry.isFolder ? () => _openFolder(entry) : null,
                        onDelete: () => _deleteEntry(entry),
                        onShare: entry.isFolder ? null : () => _showShareDialog(entry),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.onRefresh,
    required this.onCreateFolder,
    required this.onUpload,
    required this.onOpenSidebar,
    required this.hasApiKey,
    required this.loading,
  });

  final Future<void> Function() onRefresh;
  final Future<void> Function() onCreateFolder;
  final Future<void> Function() onUpload;
  final VoidCallback onOpenSidebar;
  final bool hasApiKey;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '观星云盘',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Flutter 全平台客户端，覆盖 Web / Android / iOS / macOS / Windows / Linux',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.black54,
                ),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: [
            OutlinedButton.icon(
              onPressed: loading ? null : onRefresh,
              icon: const Icon(Icons.refresh),
              label: const Text('刷新'),
            ),
            FilledButton.icon(
              onPressed: hasApiKey && !loading ? onCreateFolder : null,
              icon: const Icon(Icons.create_new_folder_outlined),
              label: const Text('新建文件夹'),
            ),
            FilledButton.tonalIcon(
              onPressed: hasApiKey && !loading ? onUpload : null,
              icon: const Icon(Icons.upload_file_outlined),
              label: const Text('上传文件'),
            ),
            IconButton.filledTonal(
              onPressed: loading ? null : onOpenSidebar,
              icon: const Icon(Icons.tune_outlined),
              tooltip: '打开侧边栏',
            ),
          ],
        ),
      ],
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.settings,
    required this.loading,
    required this.error,
    required this.itemCount,
    required this.currentFolderLabel,
  });

  final AppSettings? settings;
  final bool loading;
  final String? error;
  final int itemCount;
  final String currentFolderLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF115E59), Color(0xFF0F766E), Color(0xFF1D4ED8)],
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.cloud_done_outlined, color: Colors.white, size: 36),
                  const SizedBox(height: 20),
                  Text(
                    settings?.apiKey.isNotEmpty == true ? '已连接 API Key' : '等待连接',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    settings?.apiKey.isNotEmpty == true
                        ? '所有请求会自动带上 X-API-KEY。'
                        : '填写 API Key 后即可浏览和管理云盘内容。',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.86),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _MetricTile(label: '当前目录', value: currentFolderLabel),
            const SizedBox(height: 12),
            _MetricTile(label: '项目数量', value: '$itemCount'),
            const SizedBox(height: 12),
            _MetricTile(
              label: '目录前缀',
              value: settings?.folderPrefix.isNotEmpty == true
                  ? settings!.folderPrefix
                  : '未设置',
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: error == null
                    ? const Color(0xFFE8F7F0)
                    : const Color(0xFFFFE9E7),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    error == null
                        ? (loading ? Icons.sync_outlined : Icons.check_circle_outline)
                        : Icons.error_outline,
                    color: error == null ? const Color(0xFF0F766E) : const Color(0xFFB42318),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      error ?? (loading ? '正在与观星云盘同步数据…' : '状态正常，可以继续操作。'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailsDrawer extends StatelessWidget {
  const _DetailsDrawer({
    required this.settings,
    required this.loading,
    required this.error,
    required this.itemCount,
    required this.currentFolderLabel,
    required this.hasApiKey,
    required this.onRecycleBin,
    required this.onCreateRoot,
    required this.onSettings,
  });

  final AppSettings? settings;
  final bool loading;
  final String? error;
  final int itemCount;
  final String currentFolderLabel;
  final bool hasApiKey;
  final Future<void> Function() onRecycleBin;
  final Future<void> Function() onCreateRoot;
  final Future<void> Function() onSettings;

  @override
  Widget build(BuildContext context) {
    return Drawer(
      width: 360,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '侧边栏',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close),
                    tooltip: '关闭侧边栏',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  children: [
                    _OverviewCard(
                      settings: settings,
                      loading: loading,
                      error: error,
                      itemCount: itemCount,
                      currentFolderLabel: currentFolderLabel,
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '更多操作',
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: hasApiKey && !loading ? onRecycleBin : null,
                                icon: const Icon(Icons.delete_sweep_outlined),
                                label: const Text('回收站'),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: hasApiKey && !loading ? onCreateRoot : null,
                                icon: const Icon(Icons.home_work_outlined),
                                label: const Text('创建根目录'),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: loading ? null : onSettings,
                                icon: const Icon(Icons.settings_outlined),
                                label: const Text('连接设置'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F9F8),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.black54,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FileTile extends StatelessWidget {
  const _FileTile({
    required this.entry,
    required this.onDelete,
    this.onOpen,
    this.onShare,
  });

  final DriveEntry entry;
  final VoidCallback onDelete;
  final VoidCallback? onOpen;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(20),
      child: Ink(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE6ECEA)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: entry.isFolder ? const Color(0xFFE0F2FE) : const Color(0xFFE8F7F0),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  entry.isFolder ? Icons.folder_outlined : Icons.insert_drive_file_outlined,
                  color: entry.isFolder ? const Color(0xFF0369A1) : const Color(0xFF0F766E),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.name,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.isFolder ? '文件夹' : _formatSize(entry.size),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  if (onOpen != null)
                    IconButton.outlined(
                      onPressed: onOpen,
                      icon: const Icon(Icons.arrow_forward_outlined),
                      tooltip: '进入',
                    ),
                  if (onShare != null)
                    IconButton.outlined(
                      onPressed: onShare,
                      icon: const Icon(Icons.share_outlined),
                      tooltip: '分享',
                    ),
                  IconButton.outlined(
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline),
                    tooltip: '删除',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatSize(int? size) {
  if (size == null || size <= 0) {
    return '未知大小';
  }
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = size.toDouble();
  var unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  return '${NumberFormat('0.##').format(value)} ${units[unitIndex]}';
}
