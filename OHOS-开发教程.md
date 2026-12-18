# Lazarus 开发 OpenHarmony 应用完全指南

> 适用环境（本机实测，2026-12）：Windows 10/11 64 位 · FPC 3.3.1（交叉编译 aarch64/x86_64-ohos）·
> Lazarus 4.8 · DevEco Studio 26.0.1（OpenHarmony SDK API 12）· 开发板 Purple Pi OH（1920×1080）。
>
> 文中所有路径、参数、命令都来自实际可运行的工程，可照抄，只需按注释替换盘符。
> 截图全部来自真机运行（`snapshot_display`），不是设计稿。

---

## 0. 这份文档怎么用

### 0.1 你将得到什么

读完并跟着做完，你能在自己机器上完成这条链路：

```
写 Pascal 界面  →  交叉编译成 .so  →  塞进 HAP 壳  →  签名  →  装到鸿蒙设备上运行
```

最终跑起来的样子（细节见 §14 全部截图）：

| | |
|---|---|
| ![主界面](images/01-main.png) | ![控件画廊](images/06-wall-p1.png) |
| 主界面：SQLite 增删改查 | 控件画廊：9 页覆盖常用 LCL 控件 |

### 0.2 先理解两层结构（最关键的一件事）

Lazarus **不能**直接产出 HAP。能落地的架构是两层：

```
HAP（ArkTS 外壳）                          ← hvigor 打包、签名、hdc 安装
 ├─ entry/src/main/ets/…          ArkTS 页面与 EntryAbility
 ├─ entry/src/main/cpp/napi_init.cpp        NAPI 桥：dlopen liblclapp.so，转发触摸/键盘/尺寸
 ├─ entry/src/main/cpp/CMakeLists.txt       → liblclbridge.so
 └─ entry/libs/arm64-v8a/
     ├─ liblclapp.so               ← FPC 交叉编译产出（本文重点）
     └─ libsqlite3.so              预编译第三方库（可选）
```

- **Pascal 侧**：一个 `library lclapp;` 工程，用 LCL 控件写界面，导出 8 个 C ABI 函数给 NAPI 桥；
- **ArkTS 侧**：`Index.ets` 的 `XComponent` 提供绘制面，调用 `liblclbridge` → `liblclapp.so`；
- **渲染**：走 LCL 的 `customdrawn`（OHOS widgetset），把整个界面画成内存位图，再送进
  `OHNativeWindow` 的 BufferQueue。**外观是 LCL 风格，不是 ArkUI 原生风格**。

> 所以「界面不像鸿蒙原生」是设计选择，不是缺陷。要原生外观只能用 ArkTS 重写页面。

### 0.3 三条路线，按需要选

| 你的目标 | 走哪些章节 |
|---|---|
| 只想把 demo 跑起来看效果 | §3 → §6 → §8 → §12（一键流程） |
| 想从零写自己的界面 | 全部，重点 §8、§9、§13 |
| 要装到 HarmonyOS NEXT 手机 | 额外读 §7.4 / §7.5（AGC 证书） |
| 只在模拟器上试 | §5 替代 §6，编译改用 `build-x64.sh` |

---

## 1. 环境总览与组件清单

| 组件 | 本机路径 | 版本 | 作用 | 必需 |
|---|---|---|---|---|
| FPC 宿主编译器 | `C:\111\fpc\bin\x86_64-win64` | 3.3.1 | 提供 `fpcres.exe` 等辅助工具；本身不参与交叉编译 | 是 |
| FPC 交叉编译器 | `C:\111\fpcsrc-ohos\compiler\ppcrossa64.exe`<br>`ppcrossx64.exe` | 3.3.1 | 分别产出 arm64（真机）/ x86_64（模拟器）的 `.so` | 是 |
| FPC 交叉 RTL 单元 | `C:\111\fpc-ohos\units\{aarch64-ohos,x86_64-ohos}` | 3.3.1 | 交叉编译用的 `.ppu/.o` | 是 |
| Lazarus | `C:\111\lazarus` | 4.8 | IDE、LCL、OHOS widgetset（`lcl/interfaces/ohos`） | 是 |
| DevEco 自带 SDK（含 native） | `<DevEco Studio>\sdk\default\openharmony`（native 子目录） | API 12 | ArkTS/hvigor 打包；`native\llvm\bin` + `native\sysroot` 供 FPC 交叉编译 | 是 |
| DevEco Studio | `C:\Program Files\Huawei\DevEco Studio` | 26.0.1 | hvigor 打包、node、JBR、hdc、`hap-sign-tool.jar`、`OpenHarmony.p12` | 是 |
| Git for Windows | `C:\Program Files\Git` | — | 提供 `bash.exe` 与 `dirname/grep/sed/cp/tr`，构建脚本全靠它 | 是 |
| Python 3 | PATH 中 | 3.x | `clear-textrel.py` 清理 TEXTREL（缺失不致命） | 否 |

**只用 DevEco 自带这一套 SDK**：`…\DevEco Studio\sdk\default\openharmony` 已包含 native 组件
（`native\llvm\bin`、`native\sysroot`），不需要另外下载或安装第二套 native SDK。

- FPC 交叉编译使用其中的 `native` 目录：配置文件 `OhosNativeDir` 指向它；
- ArkTS 编译与 HAP 打包使用同一 SDK 的 `toolchains` 等目录，由 hvigor 调用。

DevEco 的 cross 工具名与 FPC 的 `-XP` 前缀不同，插件在 `scripts/ohos-tools/` 提供轻量转发程序
（转发到该 SDK 的 `clang.exe` / `ld.lld.exe`），不复制 SDK 二进制、不改 SDK 安装目录。
`native\sysroot\usr\lib\aarch64-linux-ohos` 必须存在，否则链接不到 `libc`、`libsqlite3`。

---

## 2. 准备工作

### 2.1 Git for Windows（唯一强依赖）

构建脚本是 bash 脚本，工具链通过 `bash.exe` 调起。要求：

1. 用 **64 位 Standalone Installer**，装到默认的 `C:\Program Files\Git`；
2. 确认这三个文件存在：`bin\bash.exe`、`usr\bin\dirname.exe`、`usr\bin\grep.exe`；
3. 不需要手工加 PATH，助手会自动探测。

**选错 bash 的三种典型报错**（本机实测）：

| 现象 | 原因 |
|---|---|
| 点按钮弹 `Failed to execute : 2.`（标题是工程名） | 找不到 bash，`CreateProcessW` 返回 `ERROR_FILE_NOT_FOUND` |
| `line 5: dirname: command not found`，紧接着 `/config.sh: No such file or directory` | 用了 `usr\bin\bash.exe`。它是真解释器但不设置 `MSYSTEM` 与 `/usr/bin` 搜索路径 |
| `Skipping command-line … usr\bin\bash.exe not found` | 用了根目录那个 43 KB 的启动壳，它会去 exec `..\usr\bin\bash.exe` |

**结论**：必须用 `C:\Program Files\Git\bin\bash.exe`（包装器）。探测顺序应为 `bin` → `usr\bin` → 根目录，每个候选都要跑一次 `command -v dirname grep sed` 校验。

### 2.2 Python 3（可选）

只有 `clear-textrel.py` 用它，脚本写的是 `python … || python3 … || true`，缺失时该步静默跳过。若要产物 `TEXTREL=none`，把 Python 加进 PATH。

### 2.3 目录约定

```
C:\111\
├─ lazarus\             Lazarus 4.8（含 lcl\interfaces\ohos 后端）
├─ fpc\                 FPC 3.3.1 宿主编译器
├─ fpcsrc-ohos\         FPC 源码 + ppcrossa64/ppcrossx64
├─ fpc-ohos\units\      交叉编译 RTL 单元
├─ ccr\ohoside\         Lazarus 的 OHOS 助手包（本文模板来源）
└─ ohos-demo\           实际工程（模板展开后的样子）
   ├─ pascal\           主单元、画廊、编译脚本
   ├─ hap\              ArkTS 外壳工程
   ├─ scripts\          build/deploy/logs
   └─ signing\          证书与已签名 HAP
```

**规矩**：路径不要有中文；DevEco 默认装在 `C:\Program Files\…`（含空格）没问题，脚本里都加了引号。

---

## 3. DevEco Studio：下载、安装、配置

即使你只用命令行打包，DevEco 也**必须装**——它提供 hvigor、node、JBR、hdc、`hap-sign-tool.jar` 和 `OpenHarmony.p12`。

### 3.1 下载

1. 打开华为开发者联盟下载中心：<https://developer.huawei.com/consumer/cn/download/>，
   或 DevEco Studio 产品页 <https://developer.huawei.com/consumer/cn/deveco-studio/>；
2. **登录华为账号**（下载必须登录）；
3. 选 **Windows 64 位** 版本，下载 `deveco-studio-xxx.exe`；
4. 按页面提示做完整性校验（比对 SHA256）。

**版本选择建议**：

| 情况 | 建议 |
|---|---|
| 开发板（OpenHarmony 发行版，如 Purple Pi OH） | 任意较新版本均可，重点是能下到对应 API 的 **OpenHarmony SDK** |
| HarmonyOS NEXT 手机 | 用与手机系统匹配的版本，SDK 选 HarmonyOS（不是 OpenHarmony） |
| 只想跟着本文做 | 26.0.x（本机版本），API 12 |

> 版本不必与本文一致。判断标准只有一个：`build-profile.json5` 里写的
> `compatibleSdkVersion`（本机 `5.0.0(12)`）能在你装的 SDK 列表里找到。

### 3.2 安装（Windows）

1. 双击 `deveco-studio-xxx.exe`，进入安装向导；
2. **安装路径**：默认 `C:\Program Files\Huawei\DevEco Studio`。保持默认最省事（脚本里按这个路径写），
   也可以换盘，但**必须全英文、无空格更稳**；
3. 安装选项：勾选 `Create Desktop Shortcut`（其余默认可）；
4. `Install` → 等待 5~10 分钟 → `Finish`。

**环境要求**（官方）：Windows 10/11 64 位、内存 16 GB 以上、硬盘 100 GB 以上、分辨率 1280×800 以上。
硬盘空间主要被 SDK 和模拟器镜像吃掉。

### 3.3 首次启动

1. 若弹出 `Import DevEco Studio Settings`，选 **Do not import settings** → OK；
2. 选主题（Light/Dark），同意用户协议；
3. 进入 SDK 配置向导（见下一节）；
4. 完成后到欢迎页。

> **必须登录华为账号**：下载 SDK、创建模拟器都需要。离线环境只能用手工方式铺 SDK 目录。

### 3.4 确认 DevEco 自带 SDK（含 native）

DevEco 安装后，`sdk\default\openharmony` 下已包含编译与打包所需的全部组件，**不需要再单独下载
一套 native SDK**。首次启动时在 SDK 向导中确认 OpenHarmony SDK 位置即可：

```
File → Settings → OpenHarmony SDK → Edit（选择 SDK 存放目录，全英文路径）→ Next
```

核对这些组件是否齐全：

| 组件 | 作用 | 是否必需 |
|---|---|---|
| **ArkTS / JS SDK** | ArkTS 编译（打包 `entry` 模块用） | 是 |
| **Toolchains** | `hdc`、`hap-sign-tool.jar`、`OpenHarmony.p12`、`app_check_tool` | 是 |
| **Native** | `native\llvm\bin`、`native\sysroot` | **是**（FPC 交叉编译要） |
| **Previewer** | 预览器 | 否 |
| **Emulator** | 模拟器镜像 | 视需要 |

记下 SDK 根目录：`ohoside.ini` 的 `OhosNativeDir` 指向其 `native` 子目录；打包由 hvigor 使用同一 SDK，无需第二套。

### 3.5 装完核对（6 个文件）

```bash
ls "C:/Program Files/Huawei/DevEco Studio/jbr/bin/java.exe"
ls "C:/Program Files/Huawei/DevEco Studio/tools/node/node.exe"
ls "C:/Program Files/Huawei/DevEco Studio/tools/hvigor/bin/hvigorw.bat"
ls "C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe"
ls "C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/lib/hap-sign-tool.jar"
ls "C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/lib/OpenHarmony.p12"
```

六个都在，DevEco 侧就齐了。

### 3.6 环境诊断

欢迎页 → `Help → Diagnose Development Environment`，能查网络代理、SDK 完整性、Node/ohpm 版本。

`hdc.exe` 版本应**不低于**设备侧：

```bash
hdc -v        # 本机 Ver: 3.2.0f
```

版本低于设备时的典型表现：`hdc list targets` 一直 `[Empty]`，或连上后 `install` 报协议错误。

### 3.7 安装阶段常见问题

| 现象 | 处理 |
|---|---|
| 首次打包卡在下载 hvigor 依赖 | 需要网络；国内可配镜像。`hap/oh-package-lock.json5` 生成后即缓存 |
| `hvigor BUILD FAILED` 无任何细节 | 看 `hapbuild.log`；先确认 `jbr`、`tools\node` 存在 |
| 杀毒软件拦截 node 子进程 | 表现为打包卡住，临时白名单可排除 |
| 启动报缺少 Visual C++ 运行库 | 装 VC++ 2015-2022 x64 运行库 |
| 模拟器启动失败 | BIOS 里没开 Intel VT-x / AMD-V，见 §5.1 |

---

## 4. 三套"运行目标"：真机 / 模拟器 / 预览器

### 4.1 对比

| | 真机（开发板 / 手机） | 模拟器 | 预览器（Previewer） |
|---|---|---|---|
| 能否跑 LCL 应用 | **能** | 能（x86_64 镜像） | **不能** |
| 需要的 ABI | `arm64-v8a` | `x86_64` | — |
| 需要的签名 | 必须（`install` 校验） | 可绕过（部分版本允许未签名） | — |
| 用途 | 最终验证、性能实测 | 快速看界面 | **只能预览 ArkTS 页面** |

> **预览器跑不了 LCL 应用**：它只渲染 ArkUI，不会加载 `liblclapp.so`。想省事用模拟器，不要用预览器。

### 4.2 ABI 决定一切

`liblclapp.so` 是原生库，架构必须与设备一致：

| 目标 | 编译脚本 | 产物目录 |
|---|---|---|
| 真机 / 手机（ARM64） | `build-arm64.sh` | `hap/entry/libs/arm64-v8a/` |
| 模拟器（x86_64） | `build-x64.sh` | `hap/entry/libs/x86_64/` |

打 HAP 时 `build-profile.json5` 的 `abiFilters` 必须与实际存在的目录一致，否则 hvigor 报
`ninja: error: '.../libs/x86_64/liblclapp.so' missing`。模板里的 `build-hap.sh` 会自动按实际目录重写这一项（见 §10.2）。

---

## 5. 模拟器

### 5.1 前置条件：CPU 虚拟化

模拟器基于 QEMU，**必须开硬件虚拟化**：

1. 重启进 BIOS/UEFI，开启 `Intel VT-x`（Intel）或 `SVM/AMD-V`（AMD）；
2. Windows 里确认：任务管理器 → 性能 → CPU → "虚拟化：已启用"；
3. 若开了 Hyper-V/WSL2，部分模拟器版本会冲突，需在"启用或关闭 Windows 功能"里取舍。

### 5.2 创建实例

```
DevEco Studio → Tools → Device Manager → Local Emulator → New Emulator
```

参数建议：

| 项 | 建议值 | 说明 |
|---|---|---|
| 设备模板 | Phone | 与 `deviceTypes: ["phone"]` 对应 |
| API 版本 | 与 `compatibleSdkVersion` 一致（本机 12） | 低了装不上，高了可能不兼容 |
| 分辨率 | 1080×1920 或 1920×1080 | 竖屏应用选前者 |
| 内存 | 2 GB 以上 | 1 GB 容易在加载大 so 时被 OOM 杀掉 |

创建后 `Start`，等系统起来：`hdc list targets` 会出现 `127.0.0.1:<端口>`。

### 5.3 编译并安装到模拟器

```bash
cd <你的工程>
bash scripts/build-x64.sh        # 产出 entry/libs/x86_64/liblclapp.so
bash scripts/build-hap.sh
bash scripts/deploy.sh emulator  # 内部给 hdc 指定 -t 127.0.0.1:<端口>
```

`ohoside.ini` 的 `HdcTarget` 填 `127.0.0.1:<端口>` 可让助手自动选中模拟器。

### 5.4 模拟器上的注意事项

1. **性能不代表真机**：模拟器是软件渲染 + 翻译执行，帧耗时通常是真机的数倍，不要拿它评估性能；
2. **触摸语义相同**：单指点击=鼠标左键，长按=右键（部分镜像）；
3. **so 加载慢**：首次 `dlopen` 20 MB 的 `liblclapp.so` 可能 3~5 秒，白屏属正常；
4. **镜像架构必须 x86_64**：ARM 镜像在 x86 主机上跑不起来（或极慢），且需要编译 `x86_64-ohos`。

---

## 6. 真机调试

以开发板 **Purple Pi OH**（Rockchip，`VID_2207&PID_5000`）为例，手机流程一致。

### 6.1 打开开发者模式与 USB 调试

**开发板**：多数出厂即开启 `hdc`，插上就能连。若不行，进设置找"开发者选项"。

**手机（HarmonyOS/OpenHarmony）**：

1. 设置 → 关于本机 → 连续点击"版本号"7 次，提示"已进入开发者模式"；
2. 设置 → 系统和更新 → 开发人员选项 → 打开 **USB 调试**；
3. 同一页面打开 **"仅充电"模式下允许 ADB/hdc 调试**（不同版本措辞不同）。

### 6.2 连接与驱动（Windows）

```
USB 线 → 设备管理器应出现 "HDC Interface"（WINUSB 驱动）
```

没有设备时按顺序排查：

1. 换一根**确认能传数据**的线（很多线只能充电）；
2. 直连机身 USB 口，去掉扩展坞/转换头；
3. 扩展坞外接电源，或板子用独立 DC 供电（USB 只走数据）；
4. 设备管理器里若显示未知设备，装 DevEco 自带的 WinUSB 驱动。

**真实案例（本机踩过）**：`hdc list targets` 一直 `[Empty]`，事件日志显示
`LastArrivalDate=10:41:16`、`LastRemovalDate=10:41:17` —— **枚举成功 1 秒后立刻掉线**，
20 秒采样 0 次出现。这是**供电不足**的典型特征（上电瞬间拉电流，扩展坞供不上，设备复位重枚举）。
换成机身直连后稳定。

> 判断技巧：同一扩展坞上的键盘一直在位、而板子完全没枚举 → 问题在板子那一路（线/口/供电），不是驱动。

### 6.3 hdc 常用命令

```bash
HDC="C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe"

"$HDC" list targets                       # 列出设备（序列号）
"$HDC" -t <序列号> shell ...              # 多设备时指定
"$HDC" install -r app.hap                 # 覆盖安装
"$HDC" uninstall com.example.lclohos      # 卸载
"$HDC" shell "aa start -a EntryAbility -b com.example.lclohos"
"$HDC" shell "aa force-stop com.example.lclohos"
"$HDC" shell "bm dump -n com.example.lclohos | head -40"   # 查应用信息
"$HDC" shell "hilog -r"                   # 清日志
"$HDC" shell "hilog -T LclBridge -x"      # 按 tag 抓
"$HDC" file send local.txt /data/local/tmp/
"$HDC" file recv /data/local/tmp/a.jpeg ./a.jpeg
```

> Windows 下用 Git Bash 时，`file recv` 的**绝对 Windows 路径会被 MSYS 改写**。
> 稳妥做法：`cd` 到目标目录 + 只写文件名，或加 `MSYS_NO_PATHCONV=1`。

### 6.4 首次连接授权

部分设备首次连接会在屏幕上弹"是否允许调试"，必须点允许。误点拒绝后：

```bash
"$HDC" kill      # 或 hdc kill -r
"$HDC" start
```

再插一次线重新授权。

### 6.5 日志

```bash
bash scripts/logs.sh device          # 只抓 NAPI 桥 tag：hilog -t LclBridge
"$HDC" shell "hilog -x | tail -300"  # 全量
```

Pascal 侧 `WriteLn` 走 stdout，**不一定进 hilog**。界面问题优先看 hilog 里的 fault/crash 段，
以及 `hdc shell ls /data/log/faultlog`。

后端自带的诊断 tag（默认关闭，应用里 `OHOSPerfLog := True` 才输出）：

| tag | 内容 |
|---|---|
| `LclPerf` | 每帧耗时分解：total / render（formpaint+child）/ present（req+copy+flush）/ 脏矩形尺寸 |
| `LclCtl`、`LclCtl2` | 逐控件耗时（img/bg/paint/blit 四段） |
| `LclBuf` | buffer 维度（请求耗时、fd） |

### 6.6 抓图与注入（自动化调试必备）

```bash
"$HDC" shell "snapshot_display -f /data/local/tmp/a.jpeg"   # 截屏
"$HDC" file recv /data/local/tmp/a.jpeg ./a.jpeg

# 触摸注入：屏幕坐标
"$HDC" shell "uinput -T -c 320 480"                    # 点击
"$HDC" shell "uinput -M -g 300 220 500 320 600"        # 拖拽 600ms
"$HDC" shell "uinput -K -d 2 -u 2"                     # 返回键（可收起软键盘）
```

**坐标换算（最容易卡住的地方）**：

```
uinput 用「屏幕坐标」（含状态栏）
应用回调收到「surface 坐标」= 屏幕坐标 - 状态栏高度（本机 108）
```

也就是说：要点击应用里图像坐标 `(x, y)` 的位置，注入 **屏幕** `(x, y + 108)`。
`snapshot_display` 截出来的图也是屏幕坐标，所以量图得到的坐标要减 108 才是应用内部坐标。

---

## 7. 证书与签名（最容易劝退的一节）

### 7.1 三个文件的关系

```
私钥（.p12）  ──签──▶  证书（.cer 证书链）  ──绑定──▶  profile（.p7b）
   你的身份              你的公钥被 CA 背书            "允许装哪个包、装到哪些设备"
```

| 文件 | 内容 | 从哪来 |
|---|---|---|
| `*.p12`（KeyStore） | 私钥 + 证书，别名 + 口令保护 | DevEco 自带 `OpenHarmony.p12`；或 AGC 导出 |
| `*.cer`（Cert Chain） | 证书链：叶子证书 → 中间 CA → 根 CA（**顺序不能反**） | SDK 自带，或 AGC 申请后下载 |
| `*.p7b`（Profile） | 签名后的描述文件，内含 `bundle-name`、有效期、允许的 ACL | SDK 自带，或 AGC 创建后下载 |

`hap-sign-tool` 做两件事：用私钥签 HAP 内容；把 profile 一起封进去。设备安装时校验：
**证书链是否可信** + **profile 的 bundle-name 是否等于 HAP 的 bundleName** + **profile 是否有效期内**。

### 7.2 两条互不相通的证书体系

| | OpenHarmony 开源体系 | HarmonyOS（华为 AGC）体系 |
|---|---|---|
| 谁是根 CA | OpenHarmony Root CA（公开，随 SDK 分发） | 华为根 CA |
| 设备是否信任 | **开源发行版 / 开发板 / OHOS 模拟器** 信任 | **HarmonyOS NEXT 手机** 信任 |
| 怎么拿 | SDK 里就有，零申请 | 必须华为开发者账号，在 AGC 申请 |
| 能否互装 | 开源证书装不上 HarmonyOS NEXT 手机 | AGC 证书装不上多数纯开源板 |

**先确认你的设备属于哪一类，再决定走 §7.3 还是 §7.4/§7.5。** 走错体系，签名一定成功但安装一定失败。

### 7.3 方案 A：用 SDK 自带的 OpenHarmony 证书（本机在用）

#### ① 材料清单

| 项 | 本机路径 / 值 |
|---|---|
| Profile | `C:\111\ohos-demo\signing\profile-release.p7b`（或 `signed-profile.p7b`） |
| 证书链 | `C:\111\ohos-demo\signing\app-cert-chain.cer` |
| KeyStore | `C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\lib\OpenHarmony.p12` |
| KeyAlias | `openharmony application release` |
| KeyPwd / KeyStorePwd | `123456`（SDK 自带，公开值） |

#### ② profile 里必须核对的字段

```json
{
  "type": "release",
  "bundle-info": {
    "bundle-name": "com.example.lclohos",     ← 必须等于你的 app.json5 里的 bundleName
    "developer-id": "OpenHarmony",
    "distribution-certificate": "-----BEGIN CERTIFICATE-----…"
  },
  "validity": { "not-before": 1735689600, "not-after": 2398262400 },
  "app-distribution-type": "os_integration"
}
```

用 `p7b` 直接看不了，可以先用 `app_check_tool` 或 DevEco 的 profile 查看功能解开；
本机 `signing/profile-release.json` 就是解出来的明文，方便核对。

> **这是最容易误判的坑**：BundleName 与 profile 不一致时，**签名会成功**，
> `install` 才报错（`code:9568329 verify signature failed` 或 "profile 校验失败"）。
> 换包名必须同时换 profile，两者同源。

#### ③ 完整签名命令

```bash
DEVECO="/c/Program Files/Huawei/DevEco Studio"
LIB="C:\\Program Files\\Huawei\\DevEco Studio\\sdk\\default\\openharmony\\toolchains\\lib"

JAVA_HOME="$DEVECO/jbr" "$DEVECO/jbr/bin/java" -jar "$LIB\\hap-sign-tool.jar" sign-app \
  -mode localSign \
  -keyAlias "openharmony application release" \
  -signAlg SHA256withECDSA \
  -appCertFile "C:\\111\\ohos-demo\\signing\\app-cert-chain.cer" \
  -profileFile "C:\\111\\ohos-demo\\signing\\signed-profile.p7b" \
  -inFile  "C:\\111\\ohos-demo\\hap\\entry\\build\\default\\outputs\\default\\entry-default-unsigned.hap" \
  -outFile "C:\\111\\ohos-demo\\signing\\entry-default-signed.hap" \
  -keystoreFile "$LIB\\OpenHarmony.p12" \
  -keyPwd 123456 -keystorePwd 123456 \
  -signCode 1
```

要点：

- `-appCertFile` 必须是**链**（叶子→CA→根），只给叶子会报 `verify certificate chain failed`；
- 路径在 Windows 下用双反斜杠或正斜杠；在 Git Bash 里建议写成 `C:\\...` 形式避免被改写；
- `-signCode 1` 表示同时对 HAP 内的 `.so` 做代码签名（缺了会在加载时被拒）；
- 成功输出 `sign-app success`。

#### ④ 验证

```bash
"$DEVECO/jbr/bin/java" -jar "$LIB\\hap-sign-tool.jar" verify-app \
  -inFile entry-default-signed.hap \
  -outCertChain out.cer -outProfile out.p7b
```

### 7.4 方案 B：DevEco 自动签名（HarmonyOS 手机，最省事）

前提：已登录华为账号，手机已连接。

```
File → Project Structure → Project → Signing Configs
  ☑ Automatically generate signature
  → Sign In（华为账号）
  → 自动生成 debug 证书 + debug profile，并写入 build-profile.json5
```

生成的 `signingConfigs` 长这样：

```json5
"signingConfigs": [{
  "name": "default",
  "type": "HarmonyOS",
  "material": {
    "certpath": "C:/Users/<你>/.ohos/config/default_xxx.cer",
    "storePassword": "…", "keyAlias": "debugKey", "keyPassword": "…",
    "profile": "C:/Users/<你>/.ohos/config/default_xxx.p7b",
    "signAlg": "SHA256withECDSA", "storeFile": "C:/Users/<你>/.ohos/config/default_xxx.p12"
  }
}]
```

**debug profile 的关键限制**：

1. **设备绑定**：debug profile 里列了允许安装的设备 UDID。换手机、刷机、或模拟器端口变了，
   都要重新生成一次（或把新 UDID 加进 AGC 的设备列表）；
2. **有效期短**：通常 90 天，过期需重新生成；
3. 只适合调试，上架必须用 release 证书。

获取设备 UDID：

```bash
"$HDC" shell "bm get --udid"
```

### 7.5 方案 C：AGC 手动申请（正式发布）

#### ① 生成密钥对与 CSR

```bash
keytool -genkeypair -alias "myapp" -keyalg EC -groupname secp256r1 \
  -dname "CN=MyApp, OU=Dev, O=MyCompany, L=Shenzhen, ST=Guangdong, C=CN" \
  -keystore myapp.p12 -storetype PKCS12 -validity 3650 \
  -storepass <你的口令> -keypass <你的口令>

keytool -certreq -alias "myapp" -keystore myapp.p12 -storetype PKCS12 \
  -file myapp.csr -storepass <你的口令>
```

#### ② 在 AGC 申请证书

```
AppGallery Connect → 证书、APP ID 和 Profile
  → 证书 → 新增证书 → 上传 myapp.csr → 下载 .cer（这是"叶子证书"）
```

#### ③ 创建 Profile

```
→ Profile → 新增 → 选类型（调试 / 发布）
   - 绑定 bundleName（必须与 app.json5 一致）
   - 绑定上一步的证书
   - 调试型：勾选允许调试的设备（填 UDID）
   → 下载 .p7b
```

#### ④ 组装证书链

AGC 给的 `.cer` 是叶子，`hap-sign-tool` 需要**链**。把叶子 + 中间 CA + 根 CA 按顺序拼：

```bash
cat leaf.cer intermediate-ca.cer root-ca.cer > app-cert-chain.cer
```

（中间 CA / 根 CA 在 AGC 的"证书"页或官方文档里下载。）

#### ⑤ 签名

命令同 §7.3 ③，把 `-keystoreFile` 换成 `myapp.p12`，`-keyAlias` 换成 `myapp`，
口令换成你自己的。

### 7.6 签名错误对照表

| 报错 | 根因 | 处理 |
|---|---|---|
| `sign-app failed: verify certificate chain failed` | 证书链顺序错，或只给了叶子 | 按 叶子→中间→根 拼接 |
| `install … code:9568329 verify signature failed` | 包名与 profile 不匹配（改了包名没换 profile） | 二者改成同一个；或重新申请 profile |
| `install … profile is not valid` / `profile verified failed` | 证书体系不匹配（开源证书装 HarmonyOS 手机），或 profile 过期 | 换对应体系的证书 |
| `device not in the profile` / `udid not allowed` | debug profile 没绑定这台设备 | AGC 里加 UDID 后重新下载 profile |
| `install … signature verify failed`（HAP 完全没签） | 材料留空，脚本跳过了签名 | 填 `ohoside.ini` 的 `[Sign]` 段 |
| 安装成功但启动白屏 | `.so` 没打进 HAP，签名没问题 | 查 `entry/libs/<abi>/` 与 `abiFilters` |
| `error: failed to install bundle. code:9568289` | 版本号降级 | `versionCode` 必须大于已装版本 |
| `install` 卡住不动 | 设备存储满 / 应用正在运行 | `aa force-stop` 后重试；`bm dump` 看空间 |

### 7.7 一句话记忆

> **包名对 profile，证书对设备，链要全，别过期。**

---

## 8. Lazarus 侧：创建项目

### 8.1 安装 OHOS 助手包

```bash
"C:/111/lazarus/lazbuild.exe" --pcp="C:/111/config_lazarus" \
  --add-package --build-ide= "C:/111/ccr/ohoside/ohoside.lpk"
```

若 IDE 里装了 UniGUI，重建时要补它的源码路径，否则报 `UniGUILaz.pas not found`：

```bash
"C:/111/lazarus/lazbuild.exe" --pcp="C:/111/config_lazarus" --build-ide= \
  --opt="-FuC:/UniGUI_For_FPC_All_Features_Demo_v4/Framework/uniGUI/Source/Lazarus"
```

只编译包（不重建 IDE）：`lazbuild "C:/111/ccr/ohoside/ohoside.lpk" -B`。

### 8.2 配置文件 `ohoside.ini`

放在 IDE exe 同级目录（`C:\111\lazarus\ohoside.ini`）：

```ini
[Paths]
DevEcoDir=C:\Program Files\Huawei\DevEco Studio
LazarusDir=C:\111\lazarus
FpcDir=C:\111\fpc\bin\x86_64-win64
FpcSrcDir=C:\111\fpcsrc-ohos
FpcUnitsDir=C:\111\fpc-ohos\units
OhosNativeDir=C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\native
BashPath=

[Project]
BundleName=com.example.lclohos

[Device]
HdcTarget=

[Sign]
Profile=C:\111\ohos-demo\signing\profile-release.p7b
CertChain=C:\111\ohos-demo\signing\app-cert-chain.cer
KeyStore=C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\lib\OpenHarmony.p12
KeyAlias=openharmony application release
KeyPwd=123456
KeyStorePwd=123456
```

| 字段 | 说明 |
|---|---|
| `BashPath` | 留空自动探测。**必须填 `bash.exe` 的完整文件路径**，填目录会被忽略 |
| `OhosNativeDir` | 指向 DevEco 自带 SDK 下的 `native` 目录（不是 `sdk` 根）；编译与打包共用这一套 SDK |
| `HdcTarget` | 模拟器填 `127.0.0.1:<端口>`；真机留空自动选唯一在线设备 |
| `BundleName` | **必须与 profile 内 `bundle-name` 一致** |
| `Profile/CertChain/KeyStore` | 任一项为空则签名跳过（`SIGN_SKIPPED_NO_MATERIAL`），产物为未签名 HAP |

### 8.3 新建项目：两个入口

`文件 → 新建 → 项目 → 项目`，列表里会出现两项：

| 入口 | 包含内容 | 适用场景 |
|---|---|---|
| **OHOS 应用（空白）** | 只带 OHOS 必须项：空白 `lclapp.pas`（居中一个标签 + 完整 ABI/事件管线）、`hap/`、`scripts/`、`fix-rodata-*.sh`、`clear-textrel.py`、`ohosnullprinter.pas` | 从零写自己的界面，**最小可编译、可打包、可安装** |
| **OHOS 示例应用** | 必须项 + 示例：`lclapp.pas`（SQLite CRUD + 报表 + 窗口管理）、`controlwall.pas`、`sqlite3min.pas`、`lazreport/`、`sqlite-build/`、`vtfix/` | 先跑通全流程，再照着改 |

空白工程跑起来是一个居中的 `Hello, OpenHarmony!` 标签（字号随 `GDensity` 换算），
用来确认「交叉编译 → 打包 → 签名 → 安装 → 启动」整条链路通了。它不含 SQLite、
报表、虚拟树等任何示例依赖，是最小可信起点。

工程根会写一个 `.ohos-kind`（`blank` / `demo`），保存钩子据此补齐缺失的骨架文件，**不覆盖已存在的主单元**。

### 8.4 项目名称、包名、Ability 名（三个不要混）

这三个名字作用域完全不同，新手最常搞混：

| 名称 | 出现在哪 | 作用 | 能不能随便改 |
|---|---|---|---|
| **项目名**（Project） | `.lpi` 文件名、`ProjectName`、编译产物名 | 只影响 Lazarus 工程本身 | 随便改 |
| **BundleName**（包名） | `hap/AppScope/app.json5` 的 `bundleName` | 设备上应用的唯一 ID；**必须与 profile 一致** | 改要连 profile 一起换 |
| **主单元名** `lclapp` | `library lclapp;` + `entry/libs/*/liblclapp.so` | 必须与 `napi_init.cpp` 里 `dlopen("liblclapp.so")` 对应 | 改了要同步 NAPI 桥 |
| **Ability 名** `EntryAbility` | `module.json5` 的 `abilities[].name` + `ets/entryability/EntryAbility.ets` | 启动入口；`aa start -a EntryAbility` | 改要同步 `mainElement` 与 ets |

**BundleName 命名规则**（鸿蒙强制）：

```
反向域名，至少两段，只允许 字母/数字/下划线/点，不能以数字开头
✅ com.example.myapp   com.mycompany.demo1
❌ myapp               com.example.1app     com.example.my-app
```

### 8.5 设备类型 `deviceTypes`

`hap/entry/src/main/module.json5`：

```json5
"deviceTypes": ["phone", "tablet"]
```

| 取值 | 含义 | 说明 |
|---|---|---|
| `phone` | 手机 | 最常见 |
| `tablet` | 平板 / 开发板 | **本机板子必须带上**，否则装不上 |
| `2in1` | PC/二合一 | 大屏桌面形态 |
| `tv` | 智慧屏 | |
| `wearable` | 手表 | |
| `car` | 车机 | |
| `default` | 通用 | 兜底，不推荐单独用 |

> 装不上并报 `device type not supported` 时，就是这个字段少了对应类型。
> 开发板通常上报 `tablet` 或 `phone`，两个都写上最保险。

### 8.6 生成的文件清单

```
<你的工程>/
├─ MyApp.lpi / MyApp.lpr         Lazarus 工程（ExecutableType=Library）
├─ lclapp.pas                    主单元（library lclapp;）
├─ ohosnullprinter.pas           Printer 空实现（避免链接 printer 单元失败）
├─ .ohos-kind                    blank | demo
├─ scripts/
│  ├─ config.sh                  路径汇总（由 ini 生成）
│  ├─ build-arm64.sh / build-x64.sh
│  ├─ build-hap.sh               打包 + 自动修 abiFilters
│  ├─ sign.sh                    有材料才签
│  ├─ deploy.sh                  安装 + 启动
│  └─ logs.sh                    拉 hilog
├─ fix-rodata-arm64.sh / fix-rodata-x64.sh
├─ clear-textrel.py
└─ hap/                          ArkTS 外壳
   ├─ AppScope/app.json5
   ├─ build-profile.json5
   ├─ entry/build-profile.json5
   ├─ entry/src/main/module.json5
   ├─ entry/src/main/ets/{pages/Index.ets, entryability/EntryAbility.ets}
   ├─ entry/src/main/cpp/{napi_init.cpp, CMakeLists.txt}
   └─ entry/src/main/resources/...
```

`.lpi` 的关键属性：

| 项 | 值 | 含义 |
|---|---|---|
| `TargetOS` / `TargetCPU` | `ohos` / `aarch64` | 交叉目标 |
| `ExecutableType` | `Library` | 产 `.so` 而非 exe |
| `UnitOutputDirectory` | `lib\$(TargetCPU)-$(TargetOS)` | 单元输出 |
| `CustomOptions` | `-dCD_OHOS` | 打开 OHOS 分支 |
| 主单元首行 | `library lclapp;` | 必须与 NAPI 桥的库名对应 |

### 8.7 入口里别漏掉 `Application.Scaled := True`

Lazarus 用 `.lpr` 建普通程序时，模板会自动写这几行：

```pascal
Application.Scaled := True;
Application.Initialize;
Application.CreateForm(TForm1, Form1);
Application.Run;
```

改成 `library` 手写入口后，很容易只留下 `Initialize/CreateForm/Run`。**漏掉第一行
不会报错，但所有从 LFM 加载的窗体都会按 192dpi 的设计值 1:1 显示**——工具条 60px
高、按钮 58px、字号翻倍，而代码里创建的控件却正常，界面比例全乱。

原因：`TApplication.Create` 不给 `Scaled` 赋初值（字段默认 False），LCL 的
`TCustomForm.AfterConstruction` 只有 `Application.Scaled = True` 时才会按
`Monitor.PixelsPerInch` 与 LFM 的 `DesignTimePPI` 做缩放。

```pascal
function LCLThreadMain(Parameter: Pointer): PtrInt;
begin
  Application.Scaled := True;   // ← 必须在 CreateForm 之前
  Application.Initialize;
  Application.CreateForm(TMainForm, GForm);
  Application.Run;
end;
```

本仓库的 `templates/` 已经把这一句放进去了，照模板建工程就不会踩。

---

## 9. 编译 `liblclapp.so`

### 9.1 命令

```bash
cd <你的工程>
bash scripts/build-arm64.sh     # 真机 → hap/entry/libs/arm64-v8a/liblclapp.so
bash scripts/build-x64.sh       # 模拟器 → hap/entry/libs/x86_64/liblclapp.so
```

成功标志（脚本末尾）：

```
FPC_EXIT=0
patched liblclapp.so: DT_TEXTREL entries=1, DT_FLAGS cleared=1
COPIED to .../entry/libs/arm64-v8a
COPIED libsqlite3.so
```

> 脚本位置：由 OHOS 助手新建的工程在 `scripts/` 下；本机手工搭的参考工程
> （`C:\111\ohos-demo`）直接放在工程根目录，文件名相同。

### 9.2 关键编译参数

```
-Paarch64 -Tohos -Mobjfpc -Sh -Sm -Sc -Sg -S2 -O2 -fPIC
-XP"<工程>\scripts\ohos-tools\aarch64-ohos-"  # 转发到 DevEco SDK 的 clang/ld
-k-z -knotext                             # 链接选项
-FR"<fpc>\fpcres.exe"                     # 资源编译器（名字不是 frpc）
```

| 参数 | 作用 / 缺了会怎样 |
|---|---|
| `-fPIC` | 共享库必需；缺了链接报 relocation 错误 |
| `-XP` | 指向 `scripts/ohos-tools/` 的转发程序，实际调用 DevEco SDK 的 `clang.exe`/`ld.lld.exe`；缺了报找不到 `as`/`ld` |
| `-k--sysroot` | DevEco 路径含空格时值必须带引号，否则 `ld.lld` 把路径拆成多个参数 |
| `-FR` | 资源编译器；写错就是 `Failed to execute : 2.` |
| `-Fu<vtfix>` 在 `components/virtualtreeview` **之前** | 否则用到不兼容的上游源码，报 `COMPILERVERSION` 未定义 |

### 9.3 rodata 修补（必做，否则真机 dlopen 失败）

`fix-rodata-arm64.sh` 用 `llvm-readelf` 找出每个 `.o` 的 `.rodata.*` 段，再用 `llvm-objcopy`
改成可写。原因：OHOS 加载器不允许只读段里带重定位，否则 `.so` 以 `EACCES` 打开失败。

- 首次约 **1 分 30 秒**（262 个 `.o`）；
- 之后靠 `scripts/.rodata-patched.stamp` 增量，约 1 秒；
- 删 stamp 可强制全量重打。

### 9.4 编译错误对照

| 报错 | 原因 | 处理 |
|---|---|---|
| `Failed to execute : 2.` | `-FR` 写成 `frpc.exe`，或找不到 bash | 改成 `fpcres.exe`；检查 §2.1 |
| `TFilePrinterCanvas not found` | 预编译 `.ppu` 陈旧 | 删 `lcl/units/<target>-ohos/printers.ppu` 与 `.o` 重编 |
| `laz.VirtualTrees` / `LR_Class` 找不到 | 缺搜索路径 | 模板已带 `lazreport/`、`virtualtreeview` 路径 |
| `COMPILERVERSION` 未定义 | 工具链不支持赋值宏 `{$define X := 19}` | 用 `vtfix/` 副本 |
| `cannot find -lsqlite3` | 缺预编译库 | 放 `sqlite-build/{arm64,x64}/libsqlite3.so` |
| `unbound variable: FPC_SRC_DIR_UNIX` | `config.sh` 没被正确 source（`dirname` 失败） | 见 §2.1 |
| 编译通过但设备上 `dlopen` 失败 | 没跑 rodata 修补 | 重跑 `fix-rodata-*.sh` |

---

## 10. 打包 HAP

### 10.1 实质

`build-hap.sh` 就是设环境变量后调 hvigor：

```bash
export DEVECO_SDK_HOME="$DEVECO_DIR\\sdk"
export JAVA_HOME="$DEVECO_DIR\\jbr"
export PATH="$DEVECO_DIR_UNIX/jbr/bin:$DEVECO_DIR_UNIX/tools/node:$PATH"
hvigorw.bat --mode module -p module=entry@default assembleHap
```

产物：`hap/entry/build/default/outputs/default/entry-default-unsigned.hap`。
成功标志 `BUILD SUCCESSFUL`；失败细节在 `hapbuild.log`。

### 10.2 单 ABI / 双 ABI（必踩的坑）

`entry/build-profile.json5` 里：

```json5
"targets": [{ "name": "default", "applyToProducts": ["default"] }],
"buildOption": {
  "nativeLib": { "filter": { "abiFilters": ["arm64-v8a"] } }
}
```

**只在 `libs/arm64-v8a/` 放了 so、却在 abiFilters 里写了两个 ABI**，hvigor 会报：

```
ninja: error: '.../entry/libs/x86_64/liblclapp.so' missing
```

命令行 `-p abiFilters=` 覆盖**实测无效**（hvigor 读的是文件）。模板的 `build-hap.sh` 做法是：
按 `libs/` 下实际存在的目录重写 `abiFilters`，打包后再用备份还原。

```bash
ABIS=""
for a in arm64-v8a x86_64; do
  [ -f "$PROJECT_DIR_UNIX/hap/entry/libs/$a/liblclapp.so" ] && ABIS="$ABIS\"$a\", "
done
[ -z "$ABIS" ] && { echo "NO_LCLAPP_SO ..."; exit 2; }
ABIS="[${ABIS%, }]"
sed -i "s/\"abiFilters\"[^]]*]/\"abiFilters\": $ABIS/" "$BP"
```

### 10.3 打包前通常要改的四处

| 文件 | 改什么 |
|---|---|
| `hap/AppScope/app.json5` | `bundleName`、`versionName`、`versionCode`、应用名 |
| `hap/entry/src/main/module.json5` | `deviceTypes`、`requestPermissions`、图标与标签 |
| `hap/entry/build-profile.json5` | `abiFilters`（打哪些 ABI） |
| `hap/entry/src/main/resources/base/media/app_icon.png` | 应用图标（512×512 建议） |

`liblclbridge.so` 由 CMake 在 hvigor 构建期编译（`entry/src/main/cpp/CMakeLists.txt`），不需要单独跑。

### 10.4 体积参考

| 内容 | 大小 |
|---|---|
| `liblclapp.so`（arm64，含 LCL + LazReport + VT） | ≈ 18 MB |
| `liblclbridge.so` | ≈ 100 KB |
| `libsqlite3.so` | ≈ 1 MB |
| 签名后 HAP（单 ABI） | ≈ 21 MB |

---

## 11. 安装、启动、调试

```bash
"$HDC" list targets                  # 有序列号才继续
bash scripts/deploy.sh device        # 自动选 signed→unsigned，install -r，force-stop，aa start
bash scripts/logs.sh device          # 拉 hilog（tag LclBridge）
```

`deploy.sh` 检测不到设备时直接输出 `NO_DEVICE` 和排查步骤，不会只丢两行 hdc 报错。

手动等价命令：

```bash
"$HDC" install -r signing/entry-default-signed.hap
"$HDC" shell "aa force-stop com.example.lclohos"
"$HDC" shell "aa start -a EntryAbility -b com.example.lclohos"
```

### 启动白屏怎么查

1. `hilog -x | grep -i "dlopen\|lclapp"` —— 是不是 so 没找到；
2. `"$HDC" shell "ls -l /data/app/el1/bundle/public/com.example.lclohos"` —— HAP 解开后有没有 `libs`；
3. 解开 HAP 自己看：`unzip -l entry-default-signed.hap | grep liblclapp`。

---

## 12. 一键流程

IDE 菜单 **`项目 → OHOS 助手`** → 选「真机 / 虚拟机」→「一键编译打包并安装」：

```
build-arm64|build-x64  →  build-hap  →  sign  →  deploy  →  logs
```

每步日志实时显示在助手窗口。新手建议第一次走这条路径，确认环境没问题后再用命令行细化。

---

## 13. 性能与字号（两个必读的坑）

这两条不是"配置问题"，是会实际影响观感和体验的后端行为，摘要如下，详解见
`lcl/interfaces/ohos/docs/02-关键问题与修复.md`。

### 13.1 字号：`Font.Size` 是磅（pt），不是像素

LCL 的 `Font.Size` 单位是 point，96 dpi 下 `1pt = 4/3 px`。把 dp 换算公式直接写进它是错的：

```pascal
// ❌ 错：等于放了两次（density 一次 + pt→px 一次），字大 33%
Label1.Font.Size := 13 * GDensity div 100;

// ✅ 对：显式 dp → pt
function FontPt(ADp: Integer): Integer;
begin
  Result := (ADp * GDensity * 3) div 400;   // GDensity 是 px/dp × 100
  if Result < 6 then Result := 6;
end;
Label1.Font.Size := FontPt(13);
```

实测（1920×1080，density 1.5）：改前标签 30 px、标题 48 px；改后 23 px、36 px，
与系统状态栏"没有 SIM 卡"（22 px）齐平。

> 别指望后端替你换算：后端若把 pt 当 dp，同一份界面在 Windows 与 OHOS 上字号就不一样了。

### 13.2 拖窗口卡顿：四个真实根因（已修）

| 阶段 | 拖动帧耗时 | 根因 |
|---|---|---|
| 优化前 | 146 ms | 像素格式不一致（`clfARGB32` vs `clfRGBA32`），`CanvasCopyRect` 逐像素转换 |
| ① 统一 RGBA32 | 45 ms | 走了快路径 Move |
| ② 拖动跳重画 | 33 ms | 主窗体 LMPaint 28 ms，改用背景快照贴回 |
| ③ 缩放缓路径 | 33 ms | 缩放时主窗体也跟着重画 |
| 剩余 | 33 ms | `RequestBuffer` 等 vsync，**不在我们代码里** |

结论：`rebuild` 后的剩余 33 ms ≈ 2×16.7 ms，即稳定 30 fps，是渲染管线的呈现节流。
要继续提升只能改呈现方式（降低 surface 分辨率），不属于代码优化。

---

## 14. Demo 全页面截图

以下全部为真机 `snapshot_display` 原图（1920×1080），未裁剪。

### 14.1 主界面：SQLite 增删改查

![主界面](images/01-main.png)

左侧表单（姓名/城市/备注）+ 四个操作按钮，右侧 `TDBGrid` 显示 3 行演示数据，
底部状态栏显示记录数。数据来自应用沙箱里的 SQLite 文件（`OHOS_LCL_SetFilesDir` 指定的目录）。

### 14.2 提示对话框：MessageDlg + InputBox

![提示对话框](images/02-dialog.png)

点「提示」先弹 `MessageDlg`（三按钮：是/否/取消，标题带 `?` 图标），
关闭后紧接着弹 `InputBox`，返回值写回"备注"框。用于验证模态框、焦点、IME 全套链路。

### 14.3 窗口演示：自绘标题栏、拖动、缩放

![浮动窗口](images/03-window.png)

`TForm` 以"受管窗口"形式浮在主界面上，标题栏、边框、关闭按钮都由后端自绘：

- 拖标题栏 = 移动（走背景快照快路径，33 ms/帧）
- 拖边框 = 八方向缩放
- 点 `×` = 关闭

### 14.4 报表预览：LazReport

![报表预览](images/04-report-preview.png)

`TfrReport` + 代码构报表对象，预览窗体带完整工具栏（打印、保存、缩放、翻页）。

### 14.5 报表设计器

![报表设计器](images/05-report-designer.png)

`TfrDesigner` 全屏打开：菜单（File/Edit/Tools/?）、双行工具栏、左侧对象调色板、
中间页面画布、右侧对象树。

> 已知现象：设计器是模态窗体，打开时应用会被系统切到后台，用
> `hdc shell "aa start -a EntryAbility -b com.example.lclohos"` 切回即可。

### 14.6 控件画廊（9 页）

顶栏 9 个分页按钮 + 「返回」，每页演示一类 LCL 控件。

| 页 | 内容 | 截图 |
|---|---|---|
| 1 | 输入类：TLabel、TStaticText、TEdit、TComboBox、TSpinEdit、TFloatSpinEdit、TMemo | ![p1](images/06-wall-p1.png) |
| 2 | 选择类：TCheckBox、TRadioButton、TToggleBox、TGroupBox | ![p2](images/07-wall-p2.png) |
| 3 | 按钮类：TButton、TBitBtn、TSpeedButton、TButtonPanel | ![p3](images/08-wall-p3.png) |
| 4 | 列表类：TListBox、TCheckListBox、TListView、TComboBox | ![p4](images/09-wall-p4.png) |
| 5 | 容器与图形：TPanel、TBevel、TShape、TScrollBox | ![p5](images/10-wall-p5.png) |
| 6 | 页签：TPageControl、TTabControl、TPage、TTabSheet | ![p6](images/11-wall-p6.png) |
| 7 | 日期时间：TCalendar、TDateTimePicker、TMonthCalendar | ![p7](images/12-wall-p7.png) |
| 8 | 链接与状态栏：TLinkLabel、TStatusBar、TStaticText | ![p8](images/13-wall-p8.png) |
| 9 | 虚拟树：TVirtualStringTree（多列、图标、复选框） | ![p9](images/14-wall-p9.png) |

---

## 15. 附录

### 15.1 命令速查

```bash
# 设备
HDC="C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe"
"$HDC" list targets
"$HDC" install -r app.hap
"$HDC" shell "aa start -a EntryAbility -b com.example.lclohos"
"$HDC" shell "hilog -T LclBridge -x | tail -100"
"$HDC" shell "snapshot_display -f /data/local/tmp/a.jpeg"

# 编译打包
bash scripts/build-arm64.sh
bash scripts/build-x64.sh
bash scripts/build-hap.sh
bash scripts/sign.sh
bash scripts/deploy.sh device

# 签名（手工）
"$DEVECO/jbr/bin/java" -jar hap-sign-tool.jar sign-app -mode localSign \
  -keyAlias "openharmony application release" -signAlg SHA256withECDSA \
  -appCertFile app-cert-chain.cer -profileFile signed-profile.p7b \
  -inFile entry-default-unsigned.hap -outFile entry-default-signed.hap \
  -keystoreFile OpenHarmony.p12 -keyPwd 123456 -keystorePwd 123456 -signCode 1
```

### 15.2 目录速查

```
C:\111\ccr\ohoside\                 助手包源码与模板
├─ ohoside.lpk / ohoshelperform.pas  助手窗口
├─ ohosideutils.pas                  bash 探测、模板复制、config.sh 生成
├─ ohosfinalizer.pas                 保存钩子（按 .ohos-kind 补骨架）
├─ ohosproject.pas                   两个新建向导入口（空白/示例）
├─ templates\
│  ├─ minimal\lclapp.pas             空白工程主单元
│  ├─ pascal\{lclapp,controlwall}.pas 示例工程
│  ├─ scripts\{build-arm64,build-x64,build-hap,sign,deploy,logs}.sh
│  ├─ hap\                           ArkTS 壳 + NAPI 桥 + hvigor 配置
│  ├─ lazreport\                     定制版 LazReport 源码
│  ├─ sqlite-build\{arm64,x64}\      预编译 libsqlite3.so
│  └─ vtfix\                         virtualtreeview FPC 兼容副本
└─ docs\                             本文档 + images\

C:\111\lazarus\lcl\interfaces\ohos\  OHOS widgetset 后端
├─ docs\                             架构、踩坑、能力审计、源码说明
└─ patch\ohos.patch                  可打回上游 Lazarus 的统一 diff

C:\111\ohos-demo\                    实际工程（模板展开后的样子）
C:\111\lazarus\ohoside.ini           助手配置
```

### 15.3 故障速查（汇总）

| 症状 | 定位 | 处理 |
|---|---|---|
| 点按钮弹 `Failed to execute : 2.` | bash 或 `fpcres` 找不到 | 装 Git for Windows；`-FR` 用 `fpcres.exe` |
| `dirname: command not found` | 选错 bash | 用 `Git\bin\bash.exe`；或 `BashPath` 指定 |
| `hdc list targets` 空 | 线/口/供电 | §6.2 的供电案例 |
| 安装报 `verify signature failed` | 未签名 / 包名与 profile 不符 | §7.6 |
| 安装报 `device type not supported` | `deviceTypes` 少了类型 | 加 `tablet` / `phone` |
| 启动白屏 | `.so` 没打进 HAP | 查 `entry/libs/<abi>/` 与 `abiFilters` |
| 点不准控件 / 注入无效 | 屏幕坐标 vs surface 坐标 | 注入时 y+108 |
| 拖动窗口卡顿 | 见 §13.2 | 后端已修；确认用的是新 `liblclapp.so` |
| 文字比系统大一圈 | `Font.Size` 当 dp 用了 | §13.1，改用 `FontPt()` |
| 打断点没用 | FPC 交叉调试受限 | 用 `hilog` + 自绘诊断日志（§6.5） |

### 15.4 与其它文档的关系

| 文档 | 内容 |
|---|---|
| 本文 | 从零到跑通的完整流程（新手主线） |
| `lcl/interfaces/ohos/docs/01-技术路径.md` | 后端架构：启动、事件循环、呈现管线、输入、文本渲染 |
| `lcl/interfaces/ohos/docs/02-关键问题与修复.md` | 踩坑记录：现象 → 根因 → 修复位置（含 D14 字号、D11b 性能） |
| `lcl/interfaces/ohos/docs/03-能力对齐审计.md` | 与 wayland / qt5 的能力比对 |
| `lcl/interfaces/ohos/docs/04-源码文件逐项说明.md` | 后端每个文件的职责与修改规则 |
| `lcl/interfaces/ohos/patch/README.md` | 如何把后端改动打包成可应用的 patch |
