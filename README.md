# 1counter 1.0.3

1counter 在原始数据丢失后，根据旧版 Android 应用的实机界面、模拟器交互和旧版导出的备份重建。应用使用 Flutter，计数器和日志保存在本机。

## 构建

需要 Flutter、Java 17 和 Android SDK。项目的 Android 最低版本为 Android 7.0（API 24）。

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64,android-x64
```

复刻版的应用 ID 是 `cn.leosdesk.onecounter.rebuild`，可以和旧版同时安装。项目当前使用调试签名生成可安装的测试包。

## 迁移数据

在旧版 **设置 → 导出本地备份** 取得 1counter v2 JSON。在复刻版 **设置 → 从本地备份恢复** 选择文件并确认覆盖。新版也使用 v2 JSON 格式导出，通过 Android 文件选择器选定保存位置。

复刻版离线运行。旧版的测试版远程状态检查和匿名统计服务未接入。
