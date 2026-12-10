# LCL OHOS 后端

在 **CustomDrawn** 基线上接入鸿蒙原生 API 的 LCL Widgetset。
只借鉴 `lcl/interfaces/wayland` 的"后端方式"（宏分支、平台 inc、注册点、状态对象架构），
代码本身来自 CustomDrawn。应用代码不需要改动。

```
lazbuild --widgetset=ohos   # 或在 lpi 中把 LCLWidgetType 设为 ohos
```

## 文档

完整文档在 [`docs/`](docs/README.md)（结构参考 wayland 后端）：

- [`01-技术路径.md`](docs/01-技术路径.md) — 架构、事件循环、呈现管线、弹窗、能力边界
- [`02-关键问题与修复.md`](docs/02-关键问题与修复.md) — 踩坑记录与修复位置
- [`03-能力对齐审计.md`](docs/03-能力对齐审计.md) — 与 wayland / qt5 的逐项能力比对
- [`03-文档与代码来源说明.md`](docs/03-文档与代码来源说明.md) — 来源、版权与核验方法
- [`04-源码文件逐项说明.md`](docs/04-源码文件逐项说明.md) — 本目录每个文件的职责、关键入口与关系

本 README 保留快速上手与关键实现要点；深入分析请直接看 `docs/`。

## 架构

```
LCL 控件树
  │  RenderForm / UpdateControlLazImageAndCanvas        (customdrawnproc.pas)
  ▼
TOHOSWindowInfo.Image   (clfRGBA32 离屏位图，尺寸 = Surface 尺寸)
  │  TOHOSWindowInfo.Present：mmap(BufferHandle.fd) → 逐行拷贝 → FlushBuffer
  ▼
OHNativeWindow BufferQueue   (PIXEL_FMT_RGBA_8888)
  ▼
ArkUI XComponent → 屏幕

ArkTS / NAPI 回调 ──► OHOS_LCL_Pointer ──► TCDWidgetSet.OHOSHandlePointer
                                          ──► CallbackMouseDown/Move/Up
```

`TOHOSWindowInfo` 就是 LCL 眼里的 HWND（`TWinControl.Handle` 直接存该对象指针）。

## 继承链为什么必须是 `TCDNonNativeForm`

```
TObject → TCDBaseControl → TCDForm → TCDNonNativeForm → TOHOSWindowInfo
```

三个约束同时成立才能跑通，换任何一层都会崩：

1. `TCDWidgetSet.SetProp` 把它当 `TCDBaseControl` 用，写 `Props[]`（offset 16）。
2. `TCDWidgetSet.GetDC` 把它当 `TCDForm` 用，读 `.Canvas`；否则落到 `ScreenDC` 兜底，
   报 `EOutOfResources: Error creating device context`。
3. 它必须出现在 `NonNativeForms` 里，`GetCurrentForm()` 才能返回它 —— 这是
   `CallbackMouseDown` 等所有输入辅助函数找控件的唯一入口。

对应地：`DoCreateHandle` 里 `AddFormWithCDHandle(WI)`，`DoShowHide` 里 `ShowForm(WI)`。

## 关键实现要点（都是踩过的坑）

| 现象 | 原因 | 处理 |
|---|---|---|
| `mmap` 失败、`fd=0` | `BufferHandle` 字段错位 | 按实测布局声明：`fd,width,stride,height,size,format`（见 `ohoscore.pas`，`PIXEL_FMT_RGBA_8888 = 12`） |
| 颜色 R/B 互换 | 离屏位图用 `clfBGRA32`，Surface 是 RGBA_8888 | 全部改 `clfRGBA32` |
| `SIGSEGV` in `TFreeTypeFont.LoadFace` | `BackendGetFontPath` 返回 `''` | 返回 `/system/fonts/HarmonyOS_Sans_SC.ttf`（`OHOSPickFontFile` 逐个探测） |
| `EOutOfResources` 建 DC | `ScreenDC` 从未初始化 | `BackendCreate` 建 100×100 `A8R8G8B8` dummy，`BackendDestroy` 释放 |
| 首帧之后再无重绘 | `OHOSFindWindowInfo` 拿 `WI.WinControl` 与 HWND 比较，永不相等 | 直接比较 `Pointer(FOHOSWindowList[I]) = AWinControl` |
| 按钮只有 75px 宽 | CD 镜像控件停在默认尺寸 | `InjectCDControl` 里补 `SetBounds` + 每帧 `OHOSSyncInjectedControls` |
| 点击命中失败 | CD 镜像与 LCL 控件尺寸不同步 | 同上；另外纯代码建窗体不要依赖 `Align`，用 `OnResize` 显式布局 |
| `so` 被拒载 | `.rodata.n_*` 段触发 `DT_TEXTREL` | 构建脚本 `fix-rodata-x64.sh` + `clear-textrel.py` |
| `EOutOfResources: No timers available`，窗体全白 | `CreateTimer` 恒返回 0，而 `TCDEdit`/`TCDMemo` 的插入符闪烁用 `TTimer` | 真实实现 `TOHOSTimer` + `OHOSDispatchTimers` 轮询 |
| 按钮点了没反应（画面却正常） | `DrainEvents` 里只转发了 DOWN | DOWN/MOVE/UP 三种都要投给 `OHOSHandlePointer` |
| 空转占满一个核 | `AppWaitMessage` 是空实现，`Idle(true)` 立刻返回 | `AppWaitMessage` 里 `OHOSDelayMS(5)`（`fpSelect`）。**`Sleep()` 在这个 RTL 上立刻返回，不能用** |
| 停在 `AppRun` 的循环体里 | `ALoop` 就是 `TApplication.RunLoop`，永不返回 | `AppRun` 只 `ALoop()`，别在它后面写循环体 |
| `TStringGrid` 点行无反应 | `TCustomGrid.MouseDown` 要求 `Focused`，纯 LCL 控件拿不到 | 应用层用 `OnMouseDown` + `MouseToCell` 自己选行 |
| `TMemo.Text :=` 画面不变 | 该后端 Text setter 没生效 | 用 `Lines.Clear` + `Lines.Add` |
| ComboBox 赋 `ItemIndex` 画面不变 | 值相同时 setter 直接返回 | 先设 `-1` 再设目标值，再 `Invalidate` |
| `TListBox` 一显示就 `SIGSEGV` | `TCustomListBox.InitializeWnd` 空指针 | 别用，改成按钮列或自绘 |

## 定时器 / 主循环

`CreateTimer` 必须真的返回一个句柄：`TCDEdit` 构造时会建 `FCaretTimer`，
`CreateTimer` 返回 0 会抛 `EOutOfResources(SNoTimers)`，控件根本没机会显示。
实现是 `TOHOSTimer` 链表 + `OHOSDispatchTimers`（在 `AppProcessMessages` 里用
`GetTickCount64` 轮询，遍历用快照，回调里可以增删定时器）。

`AppRun` 拿到的 `ALoop` 是 `TApplication.RunLoop`（`repeat HandleMessage until Terminated`），
**永不返回**；`HandleMessage` 内部已经调用 `AppProcessMessages`。所以 `AppRun` 只需要
`if Assigned(ALoop) then ALoop;`。空闲时 `Idle(true)` → `AppWaitMessage`，
这里必须真睡（`OHOSDelayMS`），否则整个循环 100% 占满一个核。

## 键盘 / IME

`OH_InputMethodController_Attach` 需要 `UIContext`，纯 NAPI 模块里恒返回
`IME_ERR_NULL_POINTER (12802000)`；`showSoftKeyboard()` 要 system_basic 权限。
可行方案是 ArkTS 覆盖层：控件 `OnEnter` 时通过键盘钩子把矩形/字号/文本交给 ArkTS，
由对齐的 `TextInput`/`TextArea` 承接输入，`onChange` 再回写控件。详见
`C://111//ohos-demo//README.md` 第 4 条。

## 触摸坐标

XComponent 的 `event.x/event.y` 单位就是 **Surface 像素**，与 `OH_NativeXComponent_GetXComponentSize`
返回的宽高一致，也正是离屏位图与 CD 控件的坐标空间，因此不需要任何缩放。

> 模拟器/PC 模式下应用窗口可能被系统按 `scale ≈ 0.5889` 缩略显示，
> 此时用 `uinput -T` 注入的屏幕坐标要先换算回窗口像素再点，否则会点到控件旁边的空白。

## 文件构成

| 文件 | 角色（对应 wayland） |
|---|---|
| `ohoscore.pas` | `waylandcore/waylandwire` — 鸿蒙 NDK API 绑定（NativeWindow / BufferHandle / hilog） |
| `customdrawn_ohosproc.pas` | `customdrawn_waylandproc` — `TOHOSWindowInfo` 状态对象、`Render`/`Present` |
| `customdrawnobject_ohos.inc` | `customdrawnobject_wayland.inc` — `TCDWidgetSet` 的 OHOS 部分、指针分发 |
| `customdrawnwinapi_ohos.inc` | `customdrawnwinapi_wayland.inc` — 平台 LCLIntf、字体、invalidate |
| `customdrawnlclintf_ohos.inc` | `customdrawnlclintf_wayland.inc` |
| `customdrawnwsforms_ohos.inc` | `customdrawnwsforms_wayland.inc` — 窗体句柄、显示/隐藏、SetBounds |
| `customdrawndefines.inc` | 定义 `CD_OHOS`，等价于 `-dCD_Wayland` |
| `customdrawncontrols.pas` | wayland 的控件实现层（24 个 `TCD*` 控件），原样复用 |
| `customdrawndrawers.pas` | 绘制原语 / 主题抽屉，含 `CDWLTextOutProc` 回调声明 |
| `customdrawn_common.pas` | drawer 基类与通用绘制 |
| `customdrawnprivate.pas` | 事件分发、滚动条辅助 |
| `customdrawnws*.pas` | 各控件的 WS 桥接（buttons/stdctrls/comctrls/extctrls/spin/menus/dialogs/checklst/factory） |
| `customdrawnproc.pas` | 渲染管线（wayland 版 + OHOS 局部 damage 重绘） |

这些文件是从 `lcl/interfaces/wayland/` 复制的**平台无关**副本。单元搜索顺序里
`interfaces/ohos` 排在 `lcl/` 之前，所以它们覆盖了 `lcl/customdrawncontrols.pas`
等上游原版，又不会影响 customdrawn 与 wayland 两个后端本身。

## 控件覆盖

`customdrawnwsfactory.pas` 的注册清单与 wayland 完全一致：`TButton`/`TBitBtn`/
`TSpeedButton`/`TToggleBox`、`TEdit`/`TMemo`/`TLabel`/`TStaticText`、
`TCheckBox`/`TRadioButton`/`TRadioGroup`/`TCheckGroup`/`TCheckListBox`/`TListBox`/
`TComboBox`、`TSpinEdit`/`TFloatSpinEdit`/`TTrackBar`/`TScrollBar`/`TProgressBar`、
`TPanel`/`TGroupBox`/`TPageControl`/`TTabControl`、`TListView`/`TStringGrid`/
`TStatusBar`/`TToolBar`、`TCalendar`/`TColorBox`/`TImage`/`TShape`/`TBevel`/
`TSplitter`、`TMainMenu`/`TPopupMenu`，以及 5 个标准对话框。

两处必须补的平台胶水：

1. **drawer 文本回调**：`CDTextOutSafe` 走 `CDWLTextOutProc`，而 `TLazCanvas`
   自身不能栅格化文字。`customdrawnwinapi_ohos.inc` 里的 `CDOhosTextOut`
   用 EasyLazFreeType 实现，并在 `customdrawnint.pas` 的 `initialization` 安装。
   缺了它，所有自绘标题（按钮、复选框、分组框、标签页）都是空白。
2. **GroupBox 标题**：`TCDDrawerCommon.DrawGroupBox` 只在画布是 `TCanvas` 时
   才画标题，这里传的是 `TLazCanvas`，改由 `RenderWinControl` 贴图后单独绘制。

## 注册点（目录外，已修改）

- `lcl/lclplatformdef.pas`：`lpOHOS` + 目录名 + 显示名
- `lcl/interfaces/lcl.lpk`：`LCLWidgetType` 宏值增加 `ohos`
- `lcl/interfaces/Makefile.fpc`：`dirs` 增加 `ohos`
- `lcl/Makefile.fpc`：`cleanall` 增加 `interfaces/ohos clean`

## 工具链

需要打过 ohos patch 的 FPC 3.3.1（fpc4ohos 的 `fpc331`），目标 `aarch64-ohos` 与 `x86_64-ohos`
（后者用于模拟器）。

```
NATIVE_OHOS_SDK = D:\QFLazarus4.8\ohos_sdk\sdk-win64-x86_64\default\openharmony\native
```

构建期要点：

- `-dCD_OHOS`、`-Px86_64 -Tohos`、`-fPIC -Cg`
- `-FU C:/111/lazarus/lcl/units/x86_64-ohos`
- 必须先编译 `interfaces.pas`
- `ppcrossx64` 偶发 `Compilation raised exception internally`（非确定性），构建脚本带重试

## 状态

已在 **x86_64 模拟器**（DevEco Studio 自带）端到端跑通：
LCL 窗体渲染到 XComponent，中英文文字、`TPaintBox` 自绘、`TButton` 点击回调并正确刷新。

- [x] 目录骨架、宏分支、注册点
- [x] ohos 交叉编译（x86_64 + aarch64）
- [x] 完整 LCL 编译（`x86_64-ohos` 246 个 ppu）
- [x] 原生层加载、NAPI 注册、XComponent 桥接
- [x] 渲染链路（Surface + BufferQueue + mmap）
- [x] 字体、颜色、缩放、窗体尺寸
- [x] 触摸 → LCL 鼠标消息 → 点击回调 → 重绘
- [x] HAP 打包与模拟器安装运行
- [ ] aarch64 真机验证（产物已就绪，未签名 HAP 装不上真机）
- [x] 键盘 / IME（ArkTS 覆盖层方案）
- [x] 局部 damage 重绘（空闲 CPU 96% → 5.8%）
- [x] 定时器（插入符闪烁）
- [x] `TStringGrid` 数据绑定与选行
- [x] SQLite（自带 `libsqlite3.so`）
- [x] 控件层对齐 wayland（40+ 可视控件；待逐控件回归）

## 已知限制

1. 键盘/IME 由 ArkTS 覆盖层处理，Pascal 侧只提供键盘钩子入口。
2. 光标闪烁期间 CPU 约 12%：`TCDEdit.HandleCaretTimer` 失效的是整个控件，
   局部裁剪只能压住其它控件，压不住光标所在控件自身。
3. `TTreeView`、`TDateTimePicker` 与 wayland 一样没有专门的 WS 类，走
   通用 `TCDWSWinControl` 渲染；显示通常正常，滚动/下拉等细节行为未验证。
