# v5.2 发布包（分发给朋友用）

2026-11-29 00:4x 构建。相比 v5.1 修复了 **release 包无法联网** 的问题，并新增 **API key 粘贴/显隐按钮**、**课程默认提前 30 分钟**。可直接发给朋友全新安装。

## 安装包

`todo-v5.2-release.apk`

| 项 | 值 |
|---|---|
| 版本 | `5.2.0+7`（versionName / versionCode） |
| 包名 | `com.anlu.todo_app` |
| 架构 | **仅 arm64-v8a**（2017 年后的手机基本都支持；极老的 32 位机装不了） |
| 大小 | 20,224,624 字节（约 19.3 MB） |
| MD5 | `e9c5394bf7f9f3653536f84583255f36` |
| 签名 | 自建 key `CN=AnLu Todo`，APK Signature Scheme v2 |
| 编译 | AOT（`lib/arm64-v8a/libapp.so`，无 `kernel_blob.bin`） |

> ⚠️ v5.1 及更早的 release 包**都不能联网**（主 Manifest 漏了 `INTERNET` 权限，
> AI 对话/课表识别报 `Failed host lookup`）。v5.2 已修复，**只发这一版**。

## 发给朋友时要说清楚的三件事

1. **安装**：微信/QQ 传 APK 后，安卓会拦「未知来源应用」，需要手动点「允许」。
   versionCode 从 6 升到 7，装过 v5.1 的朋友可以直接覆盖；签名不同的版本得先卸载。
2. **AI 功能要自己配 key**：DeepSeek 的 key 在「我的」页填，各用各的，
   **不要把你的 key 发给他**。包里没有硬编码 key。密码框长按粘贴不了，
   key 输入框右侧有专门的「粘贴」按钮和「显示」按钮（核对用）。
   不配 key 也能用：手动录入、课表、提醒、备份都正常，只有 AI 对话/课表导入用不了。
3. **通知权限要手动给**：首次打开会弹权限请求，别拒绝；另外把 App 加进
   系统的**电池优化白名单**，否则后台待机时提醒可能被系统推迟或不响。

建议朋友装完后建一条 2 分钟后的待办，确认到点真的会响，再开始正式用。

## v5.2 新增/修复（相对 v5.1）

- **修复 release 无法联网**：主 Manifest 补 `INTERNET` 权限（debug 由模板自动加，
  release 只看主 Manifest，之前漏了，报 `Failed host lookup` 极易误判成 DNS 故障）
- **API key 粘贴/显隐按钮**：密码框在部分 Android 输入法下长按不弹粘贴菜单，
  右侧加粘贴按钮直接读剪贴板，加眼睛按钮核对填入内容
- **课程默认提前 30 分钟**：从 10 改到 30（新建课程生效；老课程保留各自已存的值）
- 测试 306 全过，`flutter analyze` 0 问题

## 原有功能

- 日程 / 课表双视图，左右滑动翻周，同一门课两页同色
- 日程三段分区（正常 / 已过期 / 已完成）、勾选粉尘动画、课程过点判完成
- 课表左栏可切换：整点 ↔ 节次；课程块与象牙白背景融合、列间只有横线
- 课表导入：`.xls` 文件 / 截图识图 / 粘贴文字，本机换算节次
- AI 对话录入：文字 / 从相册选群通知截图抽待办
- 事件 / 任务 / 课程三类都能设提前提醒（0–60 分钟），课程按 8 周展开闹钟
- 震动默认、响铃可选；优先级标签；本地备份导出导入

## 重新构建

```bash
cd E:/todo-app/app/android
./gradlew assembleRelease --console=plain -Ptarget-platform=android-arm64
```

⚠️ 四个必须：
- **不加 `--offline`**（release 引擎包是手工拷进本地仓库的，离线模式索引查不到）
- **必须带 `-Ptarget-platform=android-arm64`**（本地仓库只有 arm64 release 包）
- 改版本号要同时改 `app/pubspec.yaml` 和 **`app/android/local.properties`**：
  `local.properties` 里的值会**盖掉** pubspec 的值。
- **主 Manifest 必须有 `INTERNET` 权限**（`app/android/app/src/main/AndroidManifest.xml`）：
  release 只看主 Manifest，缺这条整个包不能联网。
  `test/android_manifest_test.dart` 已加回归钉住。

构建偶尔 SIGTERM（内存压力），原样重跑一次即可；分析/测试卡在 pub 阶段时加 `--no-pub`。
