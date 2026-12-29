# 芒种草稿 · Sprout

一个原生 macOS 纯文本草稿本。随手记下一段文字，停笔后自动保存。按 ⌘P 可以跨草稿搜索，切回最近编辑过的草稿时会保留光标、滚动位置和撤销记录。

[下载 1.1.0 · Apple Silicon](https://github.com/RayLiu2015/Sprout/releases/download/v1.1.0/Sprout-1.1.0-macos-arm64.zip) · [更新说明与 SHA-256 校验值](https://github.com/RayLiu2015/Sprout/releases/tag/v1.1.0)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Docs/Interface/plain-dark.png">
  <img src="Docs/Interface/field-light.png" alt="芒种草稿编辑器。左边按日期分组，右边正在编辑一篇阳台花园观察记录。">
</picture>

[芒种浅色](Docs/Interface/field-light.png) · [素纸深色](Docs/Interface/plain-dark.png) · [主题与设置](Docs/Interface/settings.png)

## 安装

下载包适用于 macOS 14 及以上的 Apple Silicon Mac。解压后把「芒种草稿」拖入「应用程序」，再启动应用。更新前先正常退出旧版，然后替换应用。公开版会沿用 1.0 的数据目录。

下载包使用本地临时签名，未经 Apple 公证。macOS 可能会拦截首次打开。也可以在自己的 Mac 上从源码构建。

## 写作和检索

- 光标高度跟随字号，按汉字的视觉中心对齐。当前行有淡色底纹，底栏显示字数、行数、光标位置和保存状态。
- 输入多个词时用空格隔开。标题和正文可以分别匹配不同的词。用 ↑ ↓ 预览，回车打开，Esc 清空搜索。
- 可以置顶常用草稿。归档保留正文，按 ⇧⌘T 依次找回最近归档的内容。旧版未记录归档时间时，依次参考编辑时间、创建时间。
- 六个主题都有深浅两种外观。侧栏里的田野、鲸鱼等场景随当天写作量变化。喜欢干净界面可以选择「素纸」。

| 快捷键 | 操作 |
| --- | --- |
| ⌘N / ⇧⌘N | 新建普通草稿 / 私人草稿 |
| ⌘P 或 ⇧⌘F | 搜索所有草稿，包括归档 |
| ⌘F / ⌥⌘F | 在当前草稿查找 / 替换 |
| ⌘W / ⇧⌘T | 归档当前草稿 / 恢复最近归档 |
| ⌘O / ⇧⌘S | 复制文本文件为草稿 / 导出为文件 |
| ⌃⌘J | 格式化 JSON，保留数字原文和键顺序 |
| ⌃⌘S / ⌥⌘Z | 收放侧栏 / 切换自动换行 |
| ⌘+ / ⌘− / ⌘0 | 放大 / 缩小 / 恢复 17 pt |
| ⌘, | 选择字体、主题、动画和标题生成方式 |

## 数据和隐私

正文以明文保存在 `~/Library/Application Support/Sprout-Public/Drafts/`，每篇对应一个 TXT 文件和一个 JSON 信息文件。选「文件 → 从 Sublime 搬过来」时才会读取 Sublime Text 会话，原文件保持不变。

普通草稿默认「AI 可读」，允许本机的只读命令行读取。私人草稿不出现在命令行结果中。改为私人时会清除该篇的每日快照，清理失败会提示。私人标记不能加密文件或阻止有文件权限的程序直接读取正文。敏感字段检测可能漏判，请先用 ⇧⌘N 新建私人草稿再输入敏感内容。

自动标题默认使用可用的系统端侧模型，模型未就绪时采用本地规则。也可以选择「只用规则」。只有主动选用 Claude 并安装相应命令后，才会通过该命令向外部服务发送符合条件的草稿节选。私人草稿和检测出疑似密钥的草稿会跳过这一外部服务。

## 只读命令行

启动过一次应用后，即可读取 JSON。以下命令适用于「应用程序」内的安装包。按日快照以北京时间为准，保留最后编辑日及之前 34 天内的记录。

```sh
sprout_bin="/Applications/芒种草稿.app/Contents/MacOS/Sprout"
"$sprout_bin" cli list --days 7
"$sprout_bin" cli search 薄荷 浇水
"$sprout_bin" cli --help
```

## 源码构建与测试

使用 Swift、AppKit 和 SwiftUI。需要 macOS 14 或以上、Xcode 和可用的 Swift 编译器。图标和场景由源码绘制，构建无需第三方依赖。

```sh
./build.sh
open ".build/芒种草稿.app"
./sprout list
./test.sh
```

构建脚本在 `.build/` 中生成当前架构的应用。测试需在已登录的 macOS 图形桌面运行，使用临时资料库和后台窗口，截图保存在 `.build/shots/`。可以设置 `SPROUT_PUBLIC_HOME` 指向另一个测试目录。
