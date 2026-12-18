ohos使用极度大佬的fpc补丁（https://github.com/axcom/fpc4ohos)  
lazarus原有的widgetset只适合windows、linux和Macos，虽然鸿蒙可以通过Qt5Pas使用Qt，但对Qt版本有要求，且Qt还存在许可授权的风险，特创建了一个鸿蒙系统专用的widgetset  

---
**开发环境：**  
本仓库提供的fpc ohos补丁没用极度大佬提供的基线版，使用比较新的FPC（这个提交时间：2026-12-02 23:43:15 +01:00版本）   
- ohos fpc补丁的基线版本：c334a68d71957b5c263eb9765dc1b49f0a4c11c3  
https://gitlab.com/freepascal.org/fpc/source/-/tree/c334a68d71957b5c263eb9765dc1b49f0a4c11c3
```
patch.exe -p1 -d C:\xxx\fpcsrc < ohos-all.patch
```

- lazarus 4.8  
https://gitlab.com/freepascal.org/lazarus/lazarus/-/archive/lazarus_4_8/lazarus-lazarus_4_8.zip?ref_type=tags  

---

**ohos widgetset安装：**
- 首先给fpcsrc打补丁  
- 将lcl拷贝到lazarus目录，然后重构lazarus

---


## 鸿蒙开发准备工作

### 1. Git for Windows（唯一强依赖）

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

**规矩**：路径不要有中文；DevEco 默认装在 `C:\Program Files\…`（含空格）没问题，脚本里都加了引号。

---

## 2. DevEco Studio：下载、安装、配置

即使你只用命令行打包，DevEco 也**必须装**——它提供 hvigor、node、JBR、hdc、`hap-sign-tool.jar` 和 `OpenHarmony.p12`。

### 2.1 下载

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

### 2.2 安装（Windows）

1. 双击 `deveco-studio-xxx.exe`，进入安装向导；
2. **安装路径**：默认 `C:\Program Files\Huawei\DevEco Studio`。保持默认最省事（脚本里按这个路径写），
   也可以换盘，但**必须全英文、无空格更稳**；
3. 安装选项：勾选 `Create Desktop Shortcut`（其余默认可）；
4. `Install` → 等待 5~10 分钟 → `Finish`。

**环境要求**（官方）：Windows 10/11 64 位、内存 16 GB 以上、硬盘 100 GB 以上、分辨率 1280×800 以上。
硬盘空间主要被 SDK 和模拟器镜像吃掉。

### 2.3 首次启动

1. 若弹出 `Import DevEco Studio Settings`，选 **Do not import settings** → OK；
2. 选主题（Light/Dark），同意用户协议；
3. 进入 SDK 配置向导（见下一节）；
4. 完成后到欢迎页。

> **必须登录华为账号**：下载 SDK、创建模拟器都需要。离线环境只能用手工方式铺 SDK 目录。

### 2.4 确认 DevEco 自带 SDK（含 native）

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



这是在鸿蒙开发板（Purple Pi OH）截图：  
<img width="1920" height="1080" alt="00-启动页-SQLite增删改查" src="https://github.com/user-attachments/assets/203c4082-5321-46eb-b06a-ec829d47ee73" />
<img width="1920" height="1080" alt="01-第1页-标签与输入控件" src="https://github.com/user-attachments/assets/adb2c573-5310-4ed9-a8e9-2a5d14dd68a6" />
<img width="1920" height="1080" alt="02-第2页-按钮与选择控件" src="https://github.com/user-attachments/assets/2c7a7858-a020-497a-a7d3-757bdae7e210" />
<img width="1920" height="1080" alt="03-第3页-选择与调节控件" src="https://github.com/user-attachments/assets/e47e902b-00ed-45bf-bb0b-23687699571e" />
<img width="1920" height="1080" alt="04-第4页-列表框与树形控件" src="https://github.com/user-attachments/assets/29f218ce-c103-4346-ad4b-60f4f3756389" />
<img width="1920" height="1080" alt="05-第5页-面板工具栏与图形" src="https://github.com/user-attachments/assets/d628fccc-4b5e-4959-b8a6-6a704f6d7e87" /><img width="1920" height="1080" alt="06-第6页-编辑与掩码输入" src="https://github.com/user-attachments/assets/30bbd632-9472-4d60-8725-53f31423c3ae" />
<img width="1920" height="1080" alt="07-第7页-日历分组框与对话框" src="https://github.com/user-attachments/assets/502f2dfc-6038-4b74-93ba-d94acc068166" />
<img width="1920" height="1080" alt="08-第8页-页面容器PageControl" src="https://github.com/user-attachments/assets/9bfbb2d6-b79b-4543-ab75-9d8c3c2f27f2" />
<img width="1920" height="1080" alt="09-第9页-VirtualTreeView树" src="https://github.com/user-attachments/assets/a2bc35bc-8140-4a69-bb2e-24828f0ad033" />
<img width="1920" height="1080" alt="10-第10页-滚动容器" src="https://github.com/user-attachments/assets/34a6c64c-0b77-4c12-8424-58c313992d25" />
<img width="1960" height="1538" alt="拼版总览" src="https://github.com/user-attachments/assets/688e99b5-7930-4f7c-8d8f-f5344831698d" />

