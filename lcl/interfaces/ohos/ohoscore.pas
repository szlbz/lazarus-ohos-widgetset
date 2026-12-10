{
  LCL OHOS Widgetset
  Author: 秋风(QQ:315795176)
  HarmonyOS-only LCL widgetset derived from Lazarus CustomDrawn.
  Android / Cocoa / Win32 / X11 platform code has been removed.
}
{ ohoscore.pas - OpenHarmony native API bindings for the LCL OHOS widgetset.

  Scope
  -----
  * OH_NativeWindow / OHNativeWindowBuffer (libnative_window.so)
  * OH_NativeXComponent callbacks (declared here; provided by libace_napi.z.so
    and the ArkTS shell)
  * BufferHandle geometry (fd / stride / size) for CPU-side painting

  This unit depends only on the RTL so it can be compiled before LCL units.
  Function names were verified against the SDK's llvm-nm output.
}
unit ohoscore;

{$mode objfpc}{$H+}
{$packrecords c}

interface

uses
  ctypes, Classes, SysUtils;

const
  { Buffer geometry operations for OH_NativeWindow_NativeWindowHandleOpt }
  BUFFER_GEOMETRY          = 1;
  BUFFER_FORMAT            = 2;
  GET_BUFFER_GEOMETRY      = 5;
  GET_BUFFER_FORMAT        = 6;

  { OH_NativeBuffer_Format (subset) }
  PIXEL_FMT_RGBA_8888 = 12;
  PIXEL_FMT_BGRA_8888 = 13;

  { XComponent surface lifecycle event codes (our own dispatch convention) }
  OHOS_SURFACE_CREATED   = 0;
  OHOS_SURFACE_CHANGED   = 1;
  OHOS_SURFACE_DESTROYED = 2;

  { Touch/mouse action codes from OH_NativeXComponent_MouseEvent }
  OHOS_MOUSE_ACTION_DOWN   = 0;
  OHOS_MOUSE_ACTION_MOVE   = 1;
  OHOS_MOUSE_ACTION_UP     = 2;
  OHOS_MOUSE_ACTION_CANCEL = 3;

type
  { Opaque handles - never dereference directly }
  OHNativeWindow = Pointer;
  OHNativeWindowBuffer = Pointer;
  OH_NativeXComponent = Pointer;
  napi_env = Pointer;
  napi_value = Pointer;

  POHNativeWindow = ^OHNativeWindow;
  POHNativeWindowBuffer = ^OHNativeWindowBuffer;

  { BufferHandle layout as returned by OH_NativeWindow_GetBufferHandleFromNative
    on this SDK.  Verified by dumping the raw memory of a live handle from a
    running XComponent (1153x1684 surface):

        [0] fd = 42        [1] width  = 1153   [2] stride = 4612 (=1153*4)
        [3] height = 1684  [4] size   = 7766608 (=4612*1684)
        [5] format = 12    (PIXEL_FMT_RGBA_8888)

    i.e. fd is the FIRST member here (the newer native_buffer header puts it
    after phyAddr instead), so never hardcode an offset - always use the fields.
    Earlier this record only declared `fd` as member #0 of a *packed* record,
    which was accidentally right for fd but left stride/size unknown. }
  PBufferHandle = ^TBufferHandle;
  TBufferHandle = record
    fd: cint32;
    width: cint32;    { pixels }
    stride: cint32;   { bytes per row }
    height: cint32;   { pixels }
    size: cint32;     { total bytes }
    format: cint32;
    usage: cuint64;
    virAddr: Pointer;
    phyAddr: cuint64;
  end;

  { Region passed by value to FlushBuffer; rectNumber=0 means full buffer. }
  POHOSRegionRect = ^TOHOSRegionRect;
  TOHOSRegionRect = record
    x, y: cint32;
    w, h: cuint32;
  end;
  POHOSRegion = ^TOHOSRegion;
  TOHOSRegion = record
    rects: POHOSRegionRect;
    rectNumber: cint32;
  end;

  { NAPI module registration (subset of js_native_api.h) }
  napi_callback = function(env: napi_env; info: Pointer): napi_value; cdecl;
  napi_property_descriptor = packed record
    utf8name: PChar;
    name: napi_value;
    method: napi_callback;
    getter: napi_callback;
    setter: napi_callback;
    value: napi_value;
    attributes: cuint;
    data: Pointer;
  end;
  Pnapi_property_descriptor = ^napi_property_descriptor;

  napi_module = packed record
    nm_version: cint;
    nm_flags: cuint;
    nm_filename: PChar;
    nm_register_func: function(env: napi_env; AExports: napi_value): napi_value; cdecl;
    nm_modname: PChar;
    nm_priv: Pointer;
    reserved: array[0..3] of Pointer;
  end;
  Pnapi_module = ^napi_module;

  { XComponent callback record. C ABI: cdecl, fields are procedure variables,
    matching OH_NativeXComponent_Callback in native_interface_xcomponent.h. }
  TOHOSXComponentSurfaceCallback = procedure(component: OH_NativeXComponent;
    window: Pointer); cdecl;
  TOHOSXComponentCallback = packed record
    OnSurfaceCreated: TOHOSXComponentSurfaceCallback;
    OnSurfaceChanged: TOHOSXComponentSurfaceCallback;
    OnSurfaceDestroyed: TOHOSXComponentSurfaceCallback;
  end;
  POHOSXComponentCallback = ^TOHOSXComponentCallback;

  { Pointer event parsed by the ArkTS/NAPI shell before it reaches Pascal. }
  TOHOSPointerEvent = packed record
    Action: cint;
    X, Y: cfloat;
    PointerId: cint;
    TimeStamp: cint64;
  end;

var
  { Set by the ArkTS/NAPI shell before the widgetset starts }
  OHOSNativeWindow: OHNativeWindow = nil;
  OHOSWindowWidth: cuint32 = 0;
  OHOSWindowHeight: cuint32 = 0;

  { 屏幕密度：一个 dp 对应多少物理像素。ArkTS 侧用 OHOS_LCL_SetDensity 报上来
    （应用壳把它转发到 OHOSSetUIDensity）。1.0 表示 96dpi 的桌面假设。

    CustomDrawn 里所有"按像素写死"的布局都隐含 96dpi：控件内部度量
    （customdrawncontrols）、颜色/字体/文件对话框的坐标与字号。密度不为 1 时
    这些数值必须乘上它，否则在手机上就是一小块挤在角落、字小到看不清。 }
  OHOSUIDensity: Double = 1.0;

  { Event-pump hook: the Pascal app shell assigns a drain procedure here.
    LCL calls it from TCDWidgetSet.AppProcessMessages on the LCL thread so
    NAPI callbacks only enqueue events and never touch LCL directly. }
  OHOSProcessExternalEvents: procedure = nil;

{ 记录 UI 密度（物理像素/dp）。应用壳在 SetDensity 入口里调用。 }
procedure OHOSSetUIDensity(ADensity: Double);

{ ---- libhilog_ndk.z.so ---- }
procedure OH_LOG_PrintMsg(atype: LongInt; level: LongInt; domain: LongWord;
  tag: PChar; msg: PChar); cdecl; external 'hilog_ndk.z' name 'OH_LOG_PrintMsg';

{ Convenience wrapper so that every OHOS backend unit logs through the same
  domain/tag without re-declaring the external.  level 4 = LOG_INFO,
  atype 0 = LOG_APP. }
procedure OHOSLogMsg(const ATag, AMsg: string);

{ Park the calling thread for AMSec milliseconds.
  Sleep() from the RTL returns immediately on this target, which turns every
  idle loop into a 100% CPU spin, so go straight to the syscall. }
procedure OHOSDelayMS(AMSec: LongInt);

{ ---- libnative_window.so ---- }
function OH_NativeWindow_CreateNativeWindow(pSurface: Pointer): OHNativeWindow;
  cdecl; external 'native_window' name 'OH_NativeWindow_CreateNativeWindow';
procedure OH_NativeWindow_DestroyNativeWindow(window: OHNativeWindow);
  cdecl; external 'native_window' name 'OH_NativeWindow_DestroyNativeWindow';
function OH_NativeWindow_NativeWindowHandleOpt(window: OHNativeWindow;
  code: cint; const argv: array of const): cint; cdecl; varargs;
  external 'native_window' name 'OH_NativeWindow_NativeWindowHandleOpt';
function OH_NativeWindow_NativeWindowRequestBuffer(window: OHNativeWindow;
  out buffer: OHNativeWindowBuffer; out fenceFd: cint): cint; cdecl;
  external 'native_window' name 'OH_NativeWindow_NativeWindowRequestBuffer';
function OH_NativeWindow_NativeWindowFlushBuffer(window: OHNativeWindow;
  buffer: OHNativeWindowBuffer; fenceFd: cint; region: TOHOSRegion): cint; cdecl;
  external 'native_window' name 'OH_NativeWindow_NativeWindowFlushBuffer';
function OH_NativeWindow_NativeWindowAbortBuffer(window: OHNativeWindow;
  buffer: OHNativeWindowBuffer): cint; cdecl;
  external 'native_window' name 'OH_NativeWindow_NativeWindowAbortBuffer';
function OH_NativeWindow_GetBufferHandleFromNative(
  buffer: OHNativeWindowBuffer): PBufferHandle; cdecl;
  external 'native_window' name 'OH_NativeWindow_GetBufferHandleFromNative';
function OH_NativeXComponent_GetXComponentSize(component: OH_NativeXComponent;
  window: Pointer; out width, height: cuint64): cint; cdecl;
  external 'ace_ndk.z' name 'OH_NativeXComponent_GetXComponentSize';
function OH_NativeXComponent_RegisterCallback(component: OH_NativeXComponent;
  callback: POHOSXComponentCallback): cint; cdecl;
  external 'ace_ndk.z' name 'OH_NativeXComponent_RegisterCallback';

{ ---- libace_napi.z.so ---- }
function napi_module_register(AModule: Pnapi_module): cint; cdecl;
  external 'ace_napi.z' name 'napi_module_register';

implementation

uses
  BaseUnix;

procedure OHOSLogMsg(const ATag, AMsg: string);
begin
  OH_LOG_PrintMsg(0, 4, $3200, PChar(ATag), PChar(AMsg));
end;

procedure OHOSDelayMS(AMSec: LongInt);
var
  tv: TTimeVal;
begin
  if AMSec <= 0 then Exit;
  tv.tv_sec := AMSec div 1000;
  tv.tv_usec := (AMSec mod 1000) * 1000;
  { nfds = 0 with empty sets is a portable "sleep" on POSIX; it does not touch
    the fd table and is interrupted by signals, which is fine here. }
  fpSelect(0, nil, nil, nil, @tv);
end;

procedure OHOSSetUIDensity(ADensity: Double);
begin
  if ADensity < 1 then ADensity := 1
  else if ADensity > 8 then ADensity := 8;
  OHOSUIDensity := ADensity;
end;

end.
