{******************************************************************
  fr246laz - FastReport 2.46 (fr246 定制分支) -> Lazarus/LCL 移植
  统一条件定义文件

  本文件替代原 Delphi 版的 FR.inc。原 FR.inc 只做 Delphi/BCB 版本识别
  (VER90..VER330) 并打开 BDE / ADO / IBX / TeeChart / RX 等 Windows 专有开关；
  在 LCL 下这些开关必须按目标平台重新裁定，故统一收拢到此处。

  用法：在每个移植单元的 interface 之前用 I 指令引用 fr246_defines.inc

  重要：不要把 MODE 编译指令放进本文件。各单元沿用自身声明的模式
  (objfpc / delphi)，混用会破坏 record/object 与字符串语义。
 ******************************************************************}

{$IFNDEF FR246_DEFINES_INCLUDED}
{$DEFINE FR246_DEFINES_INCLUDED}

{------------------------------------------------------------------------------
  1. 编译器 / 组件框架
 ------------------------------------------------------------------------------}
{$IFDEF FPC}
  {$DEFINE FR_FPC}
  {$DEFINE FR_LAZARUS}
  {$DEFINE FR_LCL}
  {$DEFINE FR_UNICODE_RTL}   { FPC 3.2+ RTL 以 UTF-8 为默认 AnsiString 编码基础 }
{$ELSE}
  {$DEFINE FR_DELPHI}
  {$DEFINE FR_VCL}
{$ENDIF}

{------------------------------------------------------------------------------
  2. 操作系统
     FPC 定义：MSWindows / Windows、UNIX、Linux、darwin、CPUX86_64 / CPUi386 ...
 ------------------------------------------------------------------------------}
{$IFDEF MSWINDOWS}
  {$DEFINE FR_WINDOWS}
  {$DEFINE FR_HAS_NATIVE_GDI}
{$ENDIF}
{$IFDEF WINDOWS}
  {$DEFINE FR_WINDOWS}
  {$DEFINE FR_HAS_NATIVE_GDI}
{$ENDIF}
{$IFDEF UNIX}
  {$DEFINE FR_UNIX}
{$ENDIF}
{$IFDEF LINUX}
  {$DEFINE FR_LINUX}
  {$DEFINE FR_UNIX}
{$ENDIF}
{$IFDEF DARWIN}
  {$DEFINE FR_MACOS}
  {$DEFINE FR_UNIX}
{$ENDIF}

{$IFDEF CPUX86_64}  {$DEFINE FR_CPU64} {$ENDIF}
{$IFDEF CPUAARCH64} {$DEFINE FR_CPU64} {$ENDIF}
{$IFDEF CPUI386}    {$DEFINE FR_CPU32} {$ENDIF}

{------------------------------------------------------------------------------
  3. LCL WidgetSet 归一化
     Lazarus 在编译 LCL 时会定义 LCLWin32 / LCLGTK2 / LCLGTK3 / LCLQt5 /
     LCLQt6 / LCLNoGUI。这里再收敛成一套 FR_WS_* 供业务代码使用，
     避免业务单元直接依赖 LCL 内部宏名。

     注意：GTK3 与 Qt6 在 Lazarus 4.x 中仍属较新接口，个别控件行为与
     GTK2/Qt5 有差异；fr_lclplat.pas 对差异点做了集中封装。
 ------------------------------------------------------------------------------}
{$IFDEF LCLWin32}  {$DEFINE FR_WS_WIN32} {$ENDIF}
{$IFDEF LCLGTK2}   {$DEFINE FR_WS_GTK2}  {$DEFINE FR_WS_ANY_GTK} {$ENDIF}
{$IFDEF LCLGTK3}   {$DEFINE FR_WS_GTK3}  {$DEFINE FR_WS_ANY_GTK} {$ENDIF}
{$IFDEF LCLGTK}    {$DEFINE FR_WS_GTK1}  {$DEFINE FR_WS_ANY_GTK} {$ENDIF}
{$IFDEF LCLQt5}    {$DEFINE FR_WS_QT5}   {$DEFINE FR_WS_ANY_QT}  {$ENDIF}
{$IFDEF LCLQt6}    {$DEFINE FR_WS_QT6}   {$DEFINE FR_WS_ANY_QT}  {$ENDIF}
{$IFDEF LCLNoGUI}  {$DEFINE FR_WS_NOGUI} {$ENDIF}

{$IFDEF FR_WS_ANY_GTK} {$DEFINE FR_WS_UNIX_GUI} {$ENDIF}
{$IFDEF FR_WS_ANY_QT}  {$DEFINE FR_WS_UNIX_GUI} {$ENDIF}

{ 未显式定义 widgetset 时（例如只用 fpc 直接编译无 GUI 单元），
  由 fr246_version.pas 在运行时通过 LCLPlatformDef 判定，不在此硬猜。 }
{$IFNDEF FR_WS_WIN32}
{$IFNDEF FR_WS_UNIX_GUI}
{$IFNDEF FR_WS_NOGUI}
  {$DEFINE FR_WS_UNKNOWN}
{$ENDIF}
{$ENDIF}
{$ENDIF}

{------------------------------------------------------------------------------
  4. Delphi 专有依赖开关
     原 FR.inc 默认打开 ADO 开关 + TeeChart55，fr246 主包 FR2007.dpk
     还 requires BDERTL / ADORTL / IBXPRESS / dbexpress / TEE / llPDFLibD11。
     这些在 Linux 上既无实现也无意义，必须按平台裁剪。

     规则：
       - FR_NO_* 表示"该特性在本构建中不可用"
       - Windows 下仍可通过在单元/工程里预定义 FR_WANT_* 打开原生分支，
         但 Lazarus 环境通常不含这些 Delphi 包，默认保持关闭。
 ------------------------------------------------------------------------------}
{$IFNDEF FR_WINDOWS}
  {$DEFINE FR_NO_BDE}
  {$DEFINE FR_NO_ADO}
  {$DEFINE FR_NO_IBX}
  {$DEFINE FR_NO_DBX}
  {$DEFINE FR_NO_OLE}
  {$DEFINE FR_NO_ACTIVEX}
  {$DEFINE FR_NO_METAFILE_WIN}
  {$DEFINE FR_NO_TEECHART}
  {$DEFINE FR_NO_RXRICHEDIT}
  {$DEFINE FR_NO_THIRDPARTY_GRID}   { EhLib / wwDBGrid / DCSSGrid / PowerGrid }
{$ELSE}
  { Lazarus for Windows 默认同样不链接 VCL 专有包，保持可移植性 }
  {$DEFINE FR_NO_BDE}
  {$DEFINE FR_NO_ADO}
  {$DEFINE FR_NO_IBX}
  {$DEFINE FR_NO_DBX}
  {$DEFINE FR_NO_TEECHART}
  {$DEFINE FR_NO_RXRICHEDIT}
  {$DEFINE FR_NO_THIRDPARTY_GRID}
  {$IFNDEF FR_WANT_OLE}
    {$DEFINE FR_NO_OLE}
    {$DEFINE FR_NO_ACTIVEX}
  {$ENDIF}
  {$IFNDEF FR_WANT_METAFILE}
    {$DEFINE FR_NO_METAFILE_WIN}
  {$ENDIF}
{$ENDIF}

{------------------------------------------------------------------------------
  5. 跨平台能力（LCL 常备）
 ------------------------------------------------------------------------------}
{$DEFINE FR_HAS_JPEG}        { FPImage / fpreadjpeg  }
{$DEFINE FR_HAS_PNG}         { FPImage / fpreadpng   }
{$DEFINE FR_HAS_QRCODE}      { LazReport LrBarcodesEx 已含 DelphiZXingQRCode }
{$DEFINE FR_HAS_DATAMATRIX}  { 本次移植：ECC200 + ReedSolomon }
{$DEFINE FR_HAS_BARCODE}     { LazReport lr_barc }
{$DEFINE FR_HAS_CROSSTAB}    { LazReport lr_crosstab }
{$DEFINE FR_HAS_UTF8}        { LazUTF8 / LConvEncoding }

{ Delphi 版遗留开关，保留名字以便旧条件代码无需大改 }
{$DEFINE Delphi4}
{$DEFINE Delphi5}
{$DEFINE Delphi6}
{$DEFINE Delphi7}
{$UNDEF  IBO}
{$UNDEF  BDE}
{$UNDEF  IBX}
{$UNDEF  ADO}
{$UNDEF  DATAMANAGER}
{$UNDEF  MWEDIT}
{$UNDEF  QBUILDER}
{$UNDEF  1CScript}
{$UNDEF  RX}

{$ENDIF}
