# File-First Layout And macOS Upload Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rework the home screen so the file list is the primary focus, move secondary controls into a sidebar, and fix macOS uploads in the sandboxed app.

**Architecture:** Keep the existing single-screen Flutter app, but rearrange the shell so `_buildFilePanel()` becomes the dominant experience and a new sidebar card stack holds connection and status details. Fix uploads at the macOS platform boundary with entitlements, while strengthening the multipart request test coverage in the API client.

**Tech Stack:** Flutter, Material 3, `flutter_test`, `http`, `file_selector`, macOS entitlements

---

## File Map

- Modify: `lib/src/app.dart`
- Modify: `lib/src/guanxingyun_api.dart`
- Modify: `macos/Runner/DebugProfile.entitlements`
- Modify: `macos/Runner/Release.entitlements`
- Modify: `test/widget_test.dart`
- Create: `test/guanxingyun_api_test.dart`

### Task 1: Add failing upload request coverage

**Files:**
- Create: `test/guanxingyun_api_test.dart`
- Modify: `lib/src/guanxingyun_api.dart`

- [ ] **Step 1: Write the failing test**

```dart
test('uploadUserFile sends multipart request with auth, folder id, and file', () async {
  final client = RecordingClient((request) async {
    expect(request.method, 'POST');
    expect(request.url.toString(), contains('_action=uploadUserFile'));
    expect(request.headers['X-API-KEY'], 'demo-key');
    expect(request.fields['folder_id'], '42');
    expect(request.files, hasLength(1));
    expect(request.files.single.field, 'file');
    expect(request.files.single.filename, 'demo.txt');
    return http.StreamedResponse(
      Stream.value(utf8.encode('{"code":0,"data":{"fileID":"1"}}')),
      200,
      headers: {'content-type': 'application/json'},
    );
  });

  final api = GuanxingyunApiClient(client: client);

  final tempDir = await Directory.systemTemp.createTemp('upload-test');
  final file = XFile.fromData(
    utf8.encode('hello'),
    name: 'demo.txt',
    mimeType: 'text/plain',
  );

  await api.uploadUserFile('demo-key', file: file, folderId: 42);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/guanxingyun_api_test.dart`
Expected: FAIL because the current client path is not yet easy to inspect or does not fully expose the multipart metadata we want to guarantee.

- [ ] **Step 3: Write minimal implementation**

```dart
final multipartFile = await http.MultipartFile.fromPath(
  'file',
  file.path,
  filename: file.name,
  contentType: _mediaTypeFromMime(file.mimeType),
);
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/guanxingyun_api_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add test/guanxingyun_api_test.dart lib/src/guanxingyun_api.dart
git commit -m "test: cover upload multipart request"
```

### Task 2: Add failing shell layout coverage

**Files:**
- Modify: `test/widget_test.dart`
- Modify: `lib/src/app.dart`

- [ ] **Step 1: Write the failing test**

```dart
testWidgets('shows file-first shell with sidebar entry point', (tester) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1440, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(const GuanxingyunPanApp());
  await tester.pumpAndSettle();

  expect(find.text('打开连接设置'), findsNothing);
  expect(find.text('上传文件'), findsNothing);
  expect(find.byIcon(Icons.tune_outlined), findsOneWidget);
  expect(find.text('先配置 API Key，客户端就能开始连接观星云盘。'), findsOneWidget);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/widget_test.dart`
Expected: FAIL because the current shell still renders the overview card before the file area and lacks the new sidebar entry point.

- [ ] **Step 3: Write minimal implementation**

```dart
final showSidebar = constraints.maxWidth >= 1100 && _detailsPanePinned;

return Row(
  children: [
    Expanded(child: _buildFilePanel()),
    if (showSidebar) ...[
      const SizedBox(width: 16),
      SizedBox(width: 320, child: _buildSidebar()),
    ],
  ],
);
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/widget_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add test/widget_test.dart lib/src/app.dart
git commit -m "test: cover file-first home shell"
```

### Task 3: Implement the sidebar-based home shell

**Files:**
- Modify: `lib/src/app.dart`
- Test: `test/widget_test.dart`

- [ ] **Step 1: Implement the layout changes**

```dart
IconButton.filledTonal(
  onPressed: _loading ? null : _openDetailsPanel,
  icon: const Icon(Icons.tune_outlined),
  tooltip: '打开侧边栏',
)
```

- [ ] **Step 2: Keep empty-state actions in the file panel**

```dart
Wrap(
  spacing: 12,
  runSpacing: 12,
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
)
```

- [ ] **Step 3: Run widget tests**

Run: `flutter test test/widget_test.dart`
Expected: PASS

- [ ] **Step 4: Commit**

```bash
git add lib/src/app.dart test/widget_test.dart
git commit -m "feat: move secondary drive details into sidebar"
```

### Task 4: Enable sandbox-safe macOS uploads

**Files:**
- Modify: `macos/Runner/DebugProfile.entitlements`
- Modify: `macos/Runner/Release.entitlements`
- Modify: `lib/src/guanxingyun_api.dart`
- Test: `test/guanxingyun_api_test.dart`

- [ ] **Step 1: Add user-selected file entitlement**

```xml
<key>com.apple.security.files.user-selected.read-write</key>
<true/>
```

- [ ] **Step 2: Ensure the upload code reads from a path-backed file when available**

```dart
if (file.path.isNotEmpty) {
  multipartFile = await http.MultipartFile.fromPath(
    'file',
    file.path,
    filename: file.name,
    contentType: _mediaTypeFromMime(file.mimeType),
  );
} else {
  multipartFile = http.MultipartFile.fromBytes(
    'file',
    await file.readAsBytes(),
    filename: file.name,
  );
}
```

- [ ] **Step 3: Run upload test**

Run: `flutter test test/guanxingyun_api_test.dart`
Expected: PASS

- [ ] **Step 4: Commit**

```bash
git add macos/Runner/DebugProfile.entitlements macos/Runner/Release.entitlements lib/src/guanxingyun_api.dart test/guanxingyun_api_test.dart
git commit -m "fix: restore macos file uploads"
```

### Task 5: Full verification

**Files:**
- Modify: `lib/src/app.dart`
- Modify: `lib/src/guanxingyun_api.dart`
- Modify: `test/widget_test.dart`
- Modify: `test/guanxingyun_api_test.dart`
- Modify: `macos/Runner/DebugProfile.entitlements`
- Modify: `macos/Runner/Release.entitlements`

- [ ] **Step 1: Run analyzer**

Run: `flutter analyze`
Expected: `No issues found!`

- [ ] **Step 2: Run full tests**

Run: `flutter test`
Expected: all tests pass

- [ ] **Step 3: Run a macOS build smoke check**

Run: `flutter build macos --debug`
Expected: build completes successfully

- [ ] **Step 4: Commit**

```bash
git add lib/src/app.dart lib/src/guanxingyun_api.dart macos/Runner/DebugProfile.entitlements macos/Runner/Release.entitlements test/widget_test.dart test/guanxingyun_api_test.dart
git commit -m "feat: ship file-first drive shell"
```
