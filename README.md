# 观星云盘 Flutter 客户端

一个基于 Flutter 的全平台云盘客户端，适用于：

- Web
- Android
- iOS
- macOS
- Windows
- Linux

已接入的核心能力：

- API Key 鉴权
- 创建用户根目录
- 浏览目录和文件
- 创建文件夹
- 选择本地文件并上传
- 删除到回收站
- 查看回收站、恢复、彻底删除
- 生成分享链接

## 运行方式

```bash
flutter pub get
flutter run
```

可指定平台，例如：

```bash
flutter run -d chrome
flutter run -d macos
flutter run -d windows
```

## 首次使用

1. 启动应用。
2. 打开右上角“连接设置”。
3. 填入你的 `API Key`。
4. 如有需要，设置根目录前缀。
5. 保存后即可开始拉取文件列表。

## 接口约定

- 接口基地址：
  `https://www.guanxingyun.com/addons?_plugin=gxyun_pan&_controller=index&_action=`
- 除上传接口外，统一使用 `POST + application/json`
- 上传接口使用 `multipart/form-data`
- 所有请求默认通过 `X-API-KEY` 传递鉴权

## 代码结构

```text
lib/
  main.dart
  src/
    app.dart              # 主界面与交互
    guanxingyun_api.dart  # API 客户端
    models.dart           # 数据模型与异常
    settings_store.dart   # 本地设置存储
```

## 验证

```bash
flutter analyze
flutter test
```
