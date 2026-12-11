# OHOS IDE 扩展（ohoside）

给 `C:\111\lazarus` 增加两项 IDE 能力：

1. **文件 → 新建 → 项目 → 项目**：两个入口——**OHOS 应用（空白）**（最小可编译
   打包安装的骨架）与 **OHOS 示例应用**（完整参考示例）；
2. **项目 → OHOS 助手...**：选择真机（aarch64）或虚拟机（x86_64），一键编译、
   打包、签名、安装、启动，并抓取 `hilog` 日志。

实现参考了 `C:\lazarusWeb\src\design`（`lwdsgnregister.pas` 的新建工程向导与
`TLWProjectFinalizer` 保存钩子、`lwdsgntplgen.pas` 的菜单回调单例写法），
在此树上独立实现，不依赖 lazarusWeb 的 lwcore/lwserver。

## 文件

| 文件 | 职责 |
|---|---|
| `ohoside.lpk` | 设计期包定义（BuildIntf / IDEIntf / LCL / LazUtils / FCL） |
| `ohosideregister.pas` | `Register`：项目描述符、菜单命令、保存钩子、菜单单例 |
| `ohosproject.pas` | `TOHOSAppDescriptorBase` 及两个描述符：`TOHOSBlankDescriptor`（空白）/ `TOHOSAppDescriptor`（示例） |
| `ohosfinalizer.pas` | 保存钩子：工程落盘后补写 HAP / scripts / config |
| `ohoshelperform.pas` | 「OHOS 助手」窗体（代码创建控件，无 .lfm） |
| `ohosideutils.pas` | 模板复制、占位符替换、TProcess 执行、配置读写 |
| `templates/` | HAP 骨架、Pascal 应用库（`pascal/` 示例、`minimal/` 空白）、构建/打包/部署/日志脚本 |

## 安装

用本机 Lazarus 安装到当前配置并重建 IDE：

```bash
"C:/111/lazarus/lazbuild.exe" --pcp="C:/111/config_lazarus" \
  --add-package --build-ide= \
  "C:/111/ccr/ohoside/ohoside.lpk"
```

只编译包（不重建 IDE）：

```bash
"C:/111/lazarus/lazbuild.exe" "C:/111/ccr/ohoside/ohoside.lpk" -B
```

配置文件：`C:\111\lazarus\ohoside.ini`（按用户约定放在 IDE exe 目录）。
模板目录默认自动定位到 `C:\111\ccr\ohoside\templates`（包已移到 ccr 目录，
不再依赖 `lazarus\components\ohoside`）；如需覆盖，在 ini 的 `[Paths]` 中
设置 `TemplateDir=...`。

> 本机 IDE 配置里还装有 UniGUI，首次重建时报 `UniGUILaz.pas not found`。
> 本次已用下面的命令成功重建（只加源码搜索路径，不改动 UniGUI 配置）：
>
> ```bash
> "C:/111/lazarus/lazbuild.exe" --pcp="C:/111/config_lazarus" --build-ide= \
>   --opt="-FuC:/UniGUI_For_FPC_All_Features_Demo_v4/Framework/uniGUI/Source/Lazarus"
> ```

## 新建 OHOS 应用

「文件 → 新建 → 项目 → 项目」下有两个入口：

| 入口 | 生成内容 |
|---|---|
| **OHOS 应用（空白）** | 空白主单元（一个居中标签 + 完整 ABI/事件管线）＋ OHOS 必须项：`hap/`、`scripts/`、`fix-rodata-*.sh`、`clear-textrel.py`、`ohosnullprinter.pas`。最小可编译、可打包、可安装 |
| **OHOS 示例应用** | 空白入口的全部内容 ＋ `controlwall.pas`、`sqlite3min.pas`、`lazreport/`、`sqlite-build/`、`vtfix/`，主单元是 SQLite CRUD + 报表 + 窗口管理示例 |

1. 选择入口，输入应用名与 BundleName（默认沿用 `ohoside.ini` 里的包名）；
2. 生成的是**共享库工程**（`library lclapp;` → `liblclapp.so`），不是普通
   exe：编译选项里 `ExecutableType=cetLibrary`、`TargetOS=ohos`、
   `TargetCPU=aarch64`、`RelocatableUnit=-fPIC`，与 `C:\111\ohos-demo`
   的 `pascal/lclapp.pas` 一致。描述符**不带** `pfUseDefaultCompilerOptions`
   （否则 IDE 会用默认工程选项把库类型覆盖回普通程序），并在
   `CreateStartFiles` 最后一步再次强制；
3. 工程保持“虚拟”状态，IDE 里只有内存单元：空白工程仅 `lclapp.pas`，
   示例工程另加 `controlwall.pas`、`sqlite3min.pas`；
4. 保存工程（Ctrl+S）后，保存钩子按类型补写 `hap/`、`scripts/`、
   `scripts/config.sh` 与其余模板文件，并弹窗告知目录；工程根写下
   `.ohos-kind`（`blank` / `demo`）记录类型。

> 为什么保存后才补文件：与 lazarusWeb 向导一样，只有 `.lpi` 落盘后才知道
> 最终工程目录；在保存事务里直接写文件会被 IDE 末尾的 `.lpi` 重写冲掉。

## OHOS 助手

打开生成的工程后，项目菜单 → **OHOS 助手...**：

- 目标下拉：**真机（aarch64）** / **虚拟机（x86_64）**；
- **一键编译打包并安装**：依次执行
  `build-arm64.sh`（或 `build-x64.sh`）→ `build-hap.sh` → `sign.sh` →
  `deploy.sh` → `logs.sh`；
- **仅编译打包**：不安装；
- **启动应用**：只执行安装+启动；
- **刷新日志**：`hdc shell hilog -t LclBridge -d`；
- **配置工具路径 / 包名 / 签名**：DevEco、Lazarus、FPC 源码/units、
  BundleName、签名材料。

日志直接显示在助手窗口的 Memo 中；命令通过 Git Bash 执行，脚本路径自动
转为 Unix 风格。

**运行依赖：Git for Windows。** 构建脚本是 bash 脚本，助手需要 `bash.exe`
以及 `grep`/`cp`/`tr` 等 coreutils。助手的查找顺序是：

1. `ohoside.ini` 的 `[Paths] BashPath`（手工指定，最高优先级）；
2. `%ProgramFiles%\Git`、`%ProgramFiles(x86)%\Git`、`%ProgramW6432%\Git`、
   `%LOCALAPPDATA%\Programs\Git`、`C:\Git`、`D:\Git`；
3. 遍历 `PATH`，识别 `...\Git\cmd`、`...\Git\bin`、`...\Git\usr\bin`
   这类目录并回溯到 Git 根目录。

找不到时助手会在日志里输出 `无法启动 bash：...` 与处理办法，不再抛出
IDE 异常对话框（此前表现为标题为工程名的 `Failed to execute : 2.` 弹窗，
`2` 即 ERROR_FILE_NOT_FOUND）。

每个候选都要真实启动一次，并检查 `dirname`/`grep`/`sed` 是否在其 PATH 中，
因此两类无效候选会被跳过：

- `C:\Program Files\Git\bash.exe` 这种几十 KB 的启动壳（内部去 exec
  `..\usr\bin\bash.exe`）；
- 直接启动的 `usr\bin\bash.exe`。它是真正的解释器，但不设置 `MSYSTEM`
  和 `/usr/bin` 搜索路径，脚本里第一行 `dirname` 就会 `command not found`。

Git 根目录内优先取 `bin\bash.exe`（包装器，会建好 coreutils 路径），
其次 `usr\bin\bash.exe`，最后才是根目录的 `bash.exe`。

如果打开的是旧版本生成的工程、缺少 `scripts/build-hap.sh`，助手会在点按钮时
自动从模板补齐 HAP 骨架、构建脚本和根目录的 Pascal 单元，不会覆盖已有的
`lclapp.pas`。工程根目录的布局为：`lclapp.pas`、`controlwall.pas`、
`sqlite3min.pas`、`hap/`、`scripts/`；构建脚本在项目根目录编译。

## 默认路径与签名

首次使用时 `ohoside.ini` 的默认值：

| 项 | 默认值 |
|---|---|
| DevEco | `C:\Program Files\Huawei\DevEco Studio` |
| Lazarus | `C:\111\lazarus` |
| FPC 源码 | `C:\111\fpcsrc-ohos` |
| FPC units | `C:\111\fpc-ohos\units` |
| DevEco 自带 SDK 的 native 目录 | `C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\native` |
| BashPath | 留空 = 自动探测 Git Bash |

签名材料留空时 `sign.sh` 不生成 signed 文件，并列出缺项（Profile / CertChain /
KeyStore / KeyPwd / KeyStorePwd）。此时 `deploy.sh` 会回退到未签名 HAP 并打 WARN，
真机安装会被拒：`code:9568320 error: no signature file`。模拟器可直接用未签名 HAP。

### 签名材料示例（OpenHarmony 开源默认证书，可本机验证签名链路）

| 配置项 | 示例值 |
|---|---|
| BundleName | `com.example.lclohos`（**必须**等于 profile 里的 `bundle-name`） |
| Sign Profile | `C:\111\ohos-demo\signing\profile-release.p7b` |
| Cert Chain | `C:\111\ohos-demo\signing\app-cert-chain.cer` |
| KeyStore | `C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\lib\OpenHarmony.p12` |
| KeyAlias | `openharmony application release` |
| KeyPwd | `123456` |
| KeyStorePwd | `123456` |

`sign.sh` 实际执行的命令等价于：

```
java -jar <DevEco>\sdk\default\openharmony\toolchains\lib\hap-sign-tool.jar sign-app \
  -mode localSign -signAlg SHA256withECDSA -signCode 1 \
  -keyAlias "openharmony application release" \
  -appCertFile <cert chain.cer> -profileFile <profile.p7b> \
  -inFile entry-default-unsigned.hap -outFile entry-default-signed.hap \
  -keystoreFile <OpenHarmony.p12> -keyPwd 123456 -keystorePwd 123456
```

注意三点：

- 这套证书是 OpenHarmony 开源默认证书，只能装到信任 OpenHarmony 根 CA 的
  设备（开发板、OHOS 模拟器）；HarmonyOS NEXT 手机不认，正式发布需在
  AppGallery Connect 申请自己的 profile、证书链和 keystore（口令自设）。
- profile 里的 `bundle-name` 与工程 BundleName 不一致时，签名会成功但
  安装报 profile 校验失败。`ohos-demo` 用的是 `com.example.lclohos`。
- 改 BundleName 后需重新申请/生成 profile，二者必须同源。

上述材料已实测：对 `2026-12-06` 产出的 `entry-default-unsigned.hap` 执行
同一组参数，`hap-sign-tool` 返回 `sign-app success`，得到 24.3 MB 签名 HAP。

## 已知限制

- 生成的 Pascal 库沿用 `ohos-demo` 的 `lclapp.pas`（library lclapp + C ABI），
  所以产物固定为 `liblclapp.so`；桥接侧按此名字加载。
- 调试能力是“部署 + 启动 + hilog 日志”，不含 gdb/lldb 断点调试。
- 模板自带编译所需的全部依赖：`lazreport/`（LazReport 定制源码）、
  `sqlite-build/{arm64,x64}/libsqlite3.so`、`vtfix/`（`laz.virtualtrees.pas`
  的 FPC 兼容副本）。保存工程补写骨架或助手发现旧工程缺骨架时，这些目录会
  一并补齐，且只补缺失文件，不覆盖用户改过的内容。
- `vtfix/` 是必需的：本机 FPC 3.3.1 不支持 `{$define CompilerVersion := 19}`，
  VirtualTreeView 的 Delphi VCL 条件分支会让 x86_64 编译失败。副本里把这些
  条件改为 `{$if false}`，仅关闭 VCL 专用分支，不影响 LCL 功能。
- `build-bridge.sh` 模板面向 aarch64；模拟器侧由 hvigor/CMake 链路构建桥接。
- OHOS 无打印子系统：`ohosnullprinter.pas` 装的是空实现，LazReport 走虚拟打印机，
  预览/设计正常但不能真打印。**升级提示**：已有工程打开助手时会自动补上
  `ohosnullprinter.pas` 文件，但不会覆盖你改过的 `lclapp.pas`，需手工在 `uses`
  里加一行 `ohosnullprinter,`（放在 `LR_Class` 之前），否则仍会闪退。

## 验证记录（2026-12-06）

对全新工程目录走通完整链路：模板复制 → `build-arm64.sh` → `build-x64.sh`
→ `build-hap.sh`，两平台 `liblclapp.so` 均生成，hvigor 输出
`BUILD SUCCESSFUL`，产物为 `hap/entry/build/default/outputs/default/entry-default-unsigned.hap`。
签名材料留空时跳过签名；真机安装需在配置中填入签名材料。

## 修复记录（2026-12-09）

- 现象：在助手里点「仅编译打包」，弹出标题为工程名的
  `Failed to execute : 2.`，日志只显示到 `=== build-arm64.sh ===` 就中断。
- 根因：`FindBash` 只认 `%ProgramFiles%\Git\bin\bash.exe` 和
  `%ProgramFiles(x86)%\Git\bin\bash.exe`，本机没有 Git for Windows，
  于是回退成裸 `bash.exe`，`TProcess.Execute` 报 ERROR_FILE_NOT_FOUND(2)。
  `EProcess` 在 IDE 主线程未捕获，被 IDE 的异常处理器显示为该对话框。
- 修复：多路径 + PATH 回溯探测；新增 `[Paths] BashPath` 手工配置；
  `RunShellScript` 捕获启动异常并转成日志提示，不再弹 IDE 错误框。
- 环境要求：安装 Git for Windows（`https://git-scm.com/download/win`），
  安装后无需配置，助手会自动探测。

### 第二轮（同一天，构建打通后）

- 现象：日志停在 `=== patch .rodata sections to writable ===`。实际是
  `fix-rodata-arm64.sh` 对 400+ 个 `.o` 逐个跑 `llvm-readelf` + `llvm-objcopy`，
  需要近两分钟，并非卡死。
- 缺口：`fix-rodata-arm64.sh` / `fix-rodata-x64.sh` / `clear-textrel.py`
  原先只存在于模板的 `pascal/` 子目录。新建向导把模板展开到工程根目录后，
  `bash ./fix-rodata-arm64.sh` 因文件不存在而失败；由于脚本是 `set -u` 没有
  `-e`，失败被吞掉，pass 2 直接链接未打补丁的目标文件，产物在真机上
  dlopen 时才会报 EACCES。现已在这三个文件放一份到模板根目录。
- 改进：两个 fix-rodata 脚本改为从 `scripts/config.sh` 取 Lazarus / FPC units /
  native 路径（原先硬编码 `/c/111/...` 与 `/d/QFLazarus4.8/...`），并增加
  `.rodata-patched.stamp` 做增量处理——实测首次 1 分 32 秒处理 262 个目标文件，
  再次运行 1.1 秒、0 个，删除 stamp 可强制全量重打。
- 实测：工程根 `liblclapp.so` 10:21:45 生成，10:21:46 拷入
  `hap/entry/libs/arm64-v8a/`（14,299,768 字节），sqlite3 随后拷入。

### 第三轮（设备连通后：签名与运行时闪退）

- 现象一：`hdc install` 报 `code:9568320 error: no signature file`。
  根因是签名材料为空时 `sign.sh` 把未签名 HAP **复制**成 `entry-default-signed.hap`，
  文件名带 signed 但没有签名块，`deploy.sh` 优先取它。
  修复：缺材料时不再复制，列出缺项并让 deploy 回退到未签名 HAP。
- 现象二：应用启动或点「报表预览」时闪退，faultlog 为
  `SIGSEGV(SEGV_MAPERR)@0x30`，栈为
  `TForm.Create → BuildDemoReport → TfrPages.Add → TfrPageReport.CreatePage →
  Prn → TfrPrinter.SetPrinter → TPrinter.GetPrinters`。
- 根因：`lcl/printers.pas` 的全局变量 `Printer: TPrinter = nil`，只有具体打印实现
  单元才会赋值；OHOS 端口没有这样的单元，LazReport 却在 25 处直接访问
  `Printer.Printers` / `PrinterIndex` / `Prn.Printer.PaperSize`，nil 解引用即崩。
  （此前删掉陈旧的 `printers.ppu` 后重新编译，这条路径才真正被走到。）
- 修复：新增 `ohosnullprinter.pas`，在 initialization 里给 `Printer` 装一个
  `TNullPrinter`（继承 `TPrinter`，只把 DPI 改成 300）。`TPrinter` 的默认实现会
  懒建空 `TStringList`，所以打印机列表为空，LazReport 自动走 `UseVirtualPrinter`
  分支——预览与设计正常，只是不真打印。`lclapp.pas` 的 `uses` 增加该单元。
  另给 `lr_prntr.pas` 的三处 `FPrinter.Printers` 补了 `Assigned` 判空做双保险。
- 实测：`build-arm64.sh` → `build-hap.sh` → `sign.sh` → `deploy.sh` 全过，
  启动后 PID 稳定存活 70 秒以上无 cppcrash；截图确认主窗体（编辑框 / Memo /
  DBGrid 三行数据 / 全部按钮）与「报表预览」页面（Page 1/1）都正常渲染。
- 附带修复：`logs.sh` 原先把 tag 传给 `-t`，而 hilog 的 `-t` 是日志类型（app/core/
  init/kmsg），报 `Invalid log type ... [CODE: -3]`。tag 过滤要用 `-T`；另外
  `-x` 与 `-z` 不能同时用，改为只用 `-x` 再本地 `tail`。



## 文档

- [`docs/OHOS-开发教程.md`](docs/OHOS-开发教程.md) —— 面向新手的主线文档：
  DevEco Studio 下载/安装/SDK 配置、模拟器与真机调试、证书与签名三方案、
  项目创建（名称/包名/设备类型）、编译、HAP 打包、安装调试，附 14 张真机截图。
- 后端架构与踩坑：`C:\111\lazarus\lcl\interfaces\ohos\docs\`
