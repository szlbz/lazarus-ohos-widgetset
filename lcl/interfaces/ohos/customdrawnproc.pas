{
  LCL OHOS Widgetset
  Author: 秋风(QQ:315795176)
  HarmonyOS-only LCL widgetset derived from Lazarus CustomDrawn.
  Android / Cocoa / Win32 / X11 platform code has been removed.
}
{ Local modifications by Qiufeng, Wayland Widgetset Maintainer (QQ: 315795176),
  2026-12-01. Upstream original copyright stays with its respective authors.
  See docs/04-Source-Provenance-and-Acknowledgment.md. }
unit customdrawnproc;

{$mode objfpc}{$H+}
{$include customdrawndefines.inc}

interface

uses
  // rtl+ftl
  Types, Classes, SysUtils,
  fpimage, fpcanvas, ftfont, Math,
  // LazUtils
  LazFileUtils, LazUTF8,
  {$ifndef CD_UseNativeText}
  // LazFreeType
  TTTypes, LazFreeTypeIntfDrawer, LazFreeType, EasyLazFreeType, IniFiles,
  {$endif}
  // Custom Drawn Canvas
  IntfGraphics, lazcanvas, lazregions, customdrawndrawers, customdrawncontrols,
  // LCL
  GraphType, Controls, LCLMessageGlue, WSControls, LCLType, LCLProc,
  StdCtrls, ExtCtrls, Forms, Graphics, ComCtrls, Grids, LMessages,
  InterfaceBase, LCLIntf
  {$ifdef CD_OHOS}
  , ohoscore
  {$endif}
  ;

type
  { TCDBaseControl }

  TCDBaseControl = class
  private
    FProps: TStringList;
    function GetProps(AnIndex: String): pointer;
    procedure SetProps(AnIndex: String; AValue: pointer);
  protected
    FWinControl: TWinControl;
  public
    Children: TFPList; // of TCDWinControl;
    // For scrolling a control
    // The initial values are x=0, y=0 After scrolling downwards (by dragging upwards)
    // it will be for example x=0, y=+27
    ScrollX, ScrollY: Integer;
    LastMousePos: TPoint;
    IsScrolling: Boolean;
    // Counter to keep track of when we requested Invalidate
    // Some systems like X11 and Win32 will keep sending unnecessary paint messages
    // so for them we just throw the previously painted image
    InvalidateCount: Integer;
    // painting objects
    ControlImage: TLazIntfImage;
    ControlCanvas: TLazCanvas;
    constructor Create; virtual;
    destructor Destroy; override;
    procedure IncInvalidateCount;
    function AdjustCoordinatesForScrolling(AX, AY: Integer): TPoint;
    procedure UpdateImageAndCanvas; virtual;
    function IsControlBackgroundVisible: Boolean; virtual;
    function GetWinControl: TWinControl; virtual;
    property Props[AnIndex:String]:pointer read GetProps write SetProps;
  end;

  { TCDWinControl }

  // WARNING: TCDWinControl and TCDForm are SIBLING classes under
  // TCDBaseControl, not parent-child. Never cast a TCDForm to a
  // TCDWinControl (or vice versa): the field layouts differ past
  // TCDBaseControl, so e.g. TCDWinControl(form.Handle).Region would
  // type-pun TCDForm.LCLForm into a region pointer, and writing through
  // .Region.Childs lands inside TComponent.FComponents of the form.
  // To branch on form-vs-non-form, test AWinControl.Parent against
  // TCustomForm at the LCL level (see TCDWSWinControl.CreateHandle for
  // the canonical pattern).
  TCDWinControl = class(TCDBaseControl)
  public
    Region: TLazRegionWithChilds;
    WinControl: TWinControl;
    CDControl: TCDControl;
    CDControlInjected: Boolean;
    procedure UpdateImageAndCanvas; override;
    function IsControlBackgroundVisible: Boolean; override;
    function GetWinControl: TWinControl; override;
  end;

  { TCDForm }

  // See WARNING on TCDWinControl: do not cross-cast.
  TCDForm = class(TCDBaseControl)
  public
    LCLForm: TCustomForm;
    NativeHandle: HWND;
    //
    LastMouseDownControl: TWinControl; // Stores the control which should receive the next MouseUp
    FocusedControl: TWinControl; // The control focused in the form
    FocusedIntfControl: TWinControl; // The intf control focused in the form
    LayoutAutoAdjusted: Boolean; // Indicates if the form layout was already auto-adjusted once
    { Form-level input gate. Toggled by TCDWidgetSet.EnableWindow. The
      LCL's TCustomForm.ShowModal calls Screen.DisableForms before the
      modal pump (when GetLCLCapability(lcModalWindow) = NO), which
      walks every form and EnableWindow(handle, False)s it. The
      mouse / keyboard callbacks check this flag and drop events that
      target a disabled form -- without that, modal dialogs are
      cosmetic only on customdrawn-Wayland (no compositor-side input
      blocking exists for same-process windows). }
    InputDisabled: Boolean;
    // For merging invalidate requests, currently utilized in X11
    InvalidateRequestedInAnyControl: Boolean;
    // painting objects which represent the composed form image, don't confuse with ControlImage/ControlCanvas
    Image: TLazIntfImage;
    Canvas: TLazCanvas;
    { Non-client menu strip.

      This backend has no window manager and no system menu bar: a form with
      a TMainMenu would simply show nothing where Windows would draw the bar.
      The strip is therefore part of the form image (the top MenuHeight rows),
      the client area starts below it, and the LCL is told about it through
      TCDWSCustomForm.GetClientRect. MenuRects are hit boxes in window
      coordinates, MenuHoverIndex is the highlighted entry (-1 for none). }
    MenuHeight: Integer;
    MenuRects: array of TRect;
    MenuHoverIndex: Integer;
    { TPopupMenu used to show the drop-down of an entry (Menus unit is only
      available in the implementation of this unit, hence TObject). }
    MenuPopup: TObject;
    MenuPopupFor: TObject;
    { TFont used to draw the menu strip (Menus/Graphics live in the
      implementation, hence TObject). Cached: TFont.Handle allocates a
      backend font object on every first use. }
    MenuFont: TObject;
    constructor Create; virtual;
    destructor Destroy; override;
    { Runs the original TMenuItem of a drop-down copy (its address is in Tag). }
    procedure MenuItemForwardClick(Sender: TObject);
    function GetFocusedControl: TWinControl;
    function GetFormVirtualHeight(AScreenHeight: Integer): Integer;
    procedure SanityCheckScrollPos();
    procedure UpdateImageAndCanvas; override;
    function IsControlBackgroundVisible: Boolean; override;
    function GetWinControl: TWinControl; override;
  end;

  TCDNonNativeForm = class(TCDForm)
  public
    Visible: Boolean;
    { ---- OHOS 窗口管理 ----

      这个后端只有一个 XComponent surface，没有系统窗口合成器：全部窗口各自
      渲染到离屏位图，再由 TCDWidgetSet.OHOSPaintAllPending 按 Z 序合成。
      窗口管理的所有状态也在这里维护：

      DrawLeft/DrawTop   窗口图像本轮合成时在 surface 上的落点。必须用合成
                         时刻的值而不是 LCLForm.Left/Top —— LCL 的坐标在帧与
                         帧之间会变（设计器最大化、布局重算），命中测试要与
                         用户看到的像素一致。DrawLeft/DrawTop 由此放在基类，
                         让 CDOhosDrawWindowFrame / OHOSWindowFrameInput 无需
                         向下转型就能拿到。
      Maximized          ShowWindow(SW_SHOWMAXIMIZED) 置位、SW_RESTORE 清除。
                         最大化窗口铺满 surface，不画标题栏、不可拖。
      CaptionCache       窗口标题。TWinControl.Caption 的读取链路会回到
                         widgetset 的 GetText（那边返回空串以免无限递归），
                         所以绘制标题栏只能靠缓存：DoCreateHandle 在句柄尚未
                         分配时读一次 Caption（走 TControl.RealGetText 拿
                         FText），之后由 TCDWSCustomForm.SetText 增量更新。 }
    FDrawLeft, FDrawTop: Integer;
    FMaximized: Boolean;
    { 关闭按钮悬停：指针在关闭按钮上时整块红底、× 变白（扁平风格，与
      drmkms / wayland 一致）。由 OHOSWindowFrameInput 在指针移动时更新，
      CDOhosDrawWindowFrame 读取。 }
    CloseBtnHover: Boolean;
    FCaptionCache: string;
    property DrawLeft: Integer read FDrawLeft write FDrawLeft;
    property DrawTop: Integer read FDrawTop write FDrawTop;
    property Maximized: Boolean read FMaximized write FMaximized;
    property CaptionCache: string read FCaptionCache write FCaptionCache;
  end;

  { TCDBitmap }

  TCDBitmap = class
  public
    Image: TLazIntfImage;
    destructor Destroy; override;
  end;

  TCDTimer = class
  public
    NativeHandle: PtrInt; // The X11 timer uses this to store the current time which is summed up to the next interval
    NativeGlobalReference: PtrInt; // Utilized in Android to store the global JNI reference
    Interval: integer;
    TimerFunc: TWSTimerProc;
  end;

  { TCDScrollBars -- bridges the LCLIntf scrollbar API (ShowScrollBar,
    SetScrollInfo, GetScrollInfo) for non-windowed clients (TCustomGrid
    etc.) to a pair of LCL TScrollBar children of the owning control.
    Customdrawn has no native non-client area, so the scrollbars live
    as children inside the owner; the owner is expected to track its
    own client-area shrinkage (TCustomGrid does this via its FGCache).

    Scrollbar children are only materialised when ShowScrollBar(*,True)
    is first called. Range / page / pos arrive earlier (TCustomGrid
    calls SetScrollInfo before ShowScrollBar in UpdateScrollBarRange);
    we cache them here and apply them on first creation. Creating the
    child in the middle of the owner's CreateWnd would re-enter the
    grid's own scrollbar bookkeeping, so deferral is the safer order.

    Stored on the owner's TCDBaseControl as Props['cdScrollBars']. }
  TCDScrollBars = class
  private
    FOwner: TWinControl;
    FHSB: TScrollBar;
    FVSB: TScrollBar;
    FHParams, FVParams: TScrollInfo; // pending values when the bar isn't yet created
    procedure HSBScroll(Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer);
    procedure VSBScroll(Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer);
    procedure DispatchScroll(LMMsg: Cardinal; ABar: TScrollBar;
      ScrollCode: TScrollCode; ScrollPos: Integer);
    function CreateBar(Kind: TScrollBarKind): TScrollBar;
    procedure ApplyParams(Bar: TScrollBar; const Info: TScrollInfo);
  public
    procedure Relayout;
    constructor Create(AOwner: TWinControl);
    destructor Destroy; override;
    function GetBar(SBStyle: Integer): TScrollBar;       // SB_HORZ / SB_VERT, may return nil
    procedure StoreParams(SBStyle: Integer; const Info: TScrollInfo); // updates pending + live
    procedure ReadParams(SBStyle: Integer; var Info: TScrollInfo);
    procedure SetVisibility(SBStyle: Integer; bShow: Boolean);  // SB_HORZ / VERT / BOTH
  end;

// Returns the TCDScrollBars helper attached to AHandle, creating it on first
// access. AHandle must be a TCDBaseControl whose WinControl is non-nil.
function GetOrCreateScrollBars(AHandle: HWND): TCDScrollBars;
// Returns the helper, or nil if none was ever created. Doesn't allocate.
function FindScrollBars(AHandle: HWND): TCDScrollBars;
// True when AControl is one of the scrollbars TCDScrollBars hosts inside
// AParent's client area (they are overlays, not content).
function IsHostScrollBarOf(AControl, AParent: TWinControl): Boolean;

{ True only while a runtime palette/style change is being propagated.
  IsControlBackgroundVisible skips a parent whose alClient child covers it;
  that leaves TPageControl/TTabSheet cached images on the old palette. }
var
  CDForceDrawAllControlBackgrounds: Boolean = False;

{ Marks every widgetset control image as needing a rebuild. The LCL-side
  TWinControl walk misses controls nested in page controls. }
procedure CDMarkControlTreeInvalid(ACDWinControl: TCDWinControl);
{ Start from GetCDWinControlList: a form handle is a TCDForm, a SIBLING of
  TCDWinControl, so it must never be cast to TCDWinControl. }
procedure CDMarkFormTreeInvalid(AForm: TCustomForm);
{ 非默认调色板下，把应用显式写的 clWhite 背景归一成当前主题的 Form 色。
  内嵌页面（控件画廊的 TPanel）在建好后才显示，句柄创建时颜色已写入，
  只在调色板切换时改不够；ShowHide 和刷新遍历都要走这一道。 }
procedure CDNormalizeControlPaletteColor(AControl: TControl);
{ TWinControl caches the erase brush; toggling through clNone refreshes it
  while keeping the symbolic colour, so later switches also work. }
{ TBrush 把"实现颜色"缓存起来：FPColor 以及交给 widgetset 的 GDI 画刷句柄，
  只在 TColor 本身变化时才重算（见 TBrush.SetColor 里的 if FColor=NewColor
  then Exit）。系统色 clForm/clWindow/clBtnFace 的 TColor 值是符号常量，切换
  调色板时**不会变**，缓存于是留在旧调色板上 —— 表现就是换到深色主题后，
  有的页面/表格仍然整块刷成上一套浅色主题的底色，而按钮、编辑框这些由
  drawer 自己按 FLAT_* 现算的控件却是对的。

  把符号色过一遍 clNone 再设回去，强制重算 FPColor 和画刷句柄，同时颜色仍
  保持符号值（下一次切换调色板仍然跟着走）。 }
procedure CDRefreshBrushCache(ABrush: TBrush);
procedure CDRefreshControlBrushes(AWinControl: TWinControl);
procedure CDRefreshControlEraseBrush(AWinControl: TWinControl);
{ Backend callback installed into customdrawn_common. }
procedure CDOHOSForceRepaint;

// Routines for form managing (both native and non-native)

procedure AddCDWinControlToForm(const AForm: TCustomForm; ACDWinControl: TCDWinControl);
function GetCDWinControlList(const AForm: TCustomForm): TFPList;

// Routines for non-native form managing
procedure InitNonNativeForms();
function GetCurrentForm(): TCDNonNativeForm;
function GetForm(AIndex: Integer): TCDNonNativeForm;
function GetFormCount(): Integer;
function AddNewForm(AForm: TCustomForm): TCDNonNativeForm;
procedure AddFormWithCDHandle(AHandle: TCDForm);
function FindFormWithNativeHandle(AHandle: HWND): TCDForm;
procedure ShowForm(ACDForm: TCDNonNativeForm);
procedure HideForm(ACDForm: TCDNonNativeForm);
procedure RemoveFormWithCDHandle(AHandle: TCDForm);
procedure BringFormToFront(ACDForm: TCDNonNativeForm);
procedure SendFormToBack(ACDForm: TCDNonNativeForm);
function FindTopMostVisibleForm: TCDNonNativeForm;

// Routines for non-native wincontrol

procedure UpdateControlLazImageAndCanvas(var AImage: TLazIntfImage;
  var ACanvas: TLazCanvas; AWidth, AHeight: Integer; AFormat: TLazCanvasImageFormat;
  AData: Pointer = nil; AForceUpdate: Boolean = False;
  AFreeImageOnUpdate: Boolean = True; ADataOwner: Boolean = True);
{ 回贴前的保险：源图可能还没建（nil）或尺寸落后于控件，直接按控件尺寸
  memcpy 会读到缓冲区外（SIGSEGV）。把矩形夹到源图范围内，夹空了就返回
  空矩形，调用方跳过这次回贴（下一帧重画时会重建图像）。 }
procedure ClampToControlImage(ACDWinControl: TCDWinControl; var ARect: TRect);
procedure DrawFormBackground(var AImage: TLazIntfImage; var ACanvas: TLazCanvas; AForm: TCustomForm);
procedure RenderChildWinControls(var AImage: TLazIntfImage;
  var ACanvas: TLazCanvas; ACDControlsList: TFPList; ACDForm: TCDForm;
  const AParentClip: TRect; AOnly: TWinControl = nil);
{$ifdef CD_OHOS}
{ Damage rectangle of the frame being rendered, published by
  TOHOSWindowInfo.Render.  Everything outside it may be left untouched: the
  surface still holds the previous frame there, and the backend only flushes
  that rectangle.  Controls that cannot touch it are skipped entirely. }
var
  CDOhosClipValid: Boolean = False;
  CDOhosClipRect: TRect;

  { 当前这一帧正在绘制的控件的底色。SetTextColor 拿它判断"写死的文字色
    在深色底上是不是根本看不见"，深色调色板下换成调色板的文字色。
    由 RenderWinControl / RenderForm 在绘制前设置、绘制后还原。 }
  CDOhosTextBgColor: TColor = clNone;

  { 诊断：RenderForm 两个阶段的累计耗时（毫秒），由 OHOSPaintAllPending 每帧
    清零并写 hilog。LMPaint 段 = 窗体自身的 WM_PAINT（含所有 TGraphicControl），
    子控件段 = RenderChildWinControls（有 CD 句柄的 TWinControl 树）。 }
  OHOSPerfFormPaintMS: LongInt = 0;
  OHOSPerfChildMS: LongInt = 0;
  { 逐控件计时日志开关（本单元不能引用 customdrawn_ohosproc 的 OHOSPerfLog，
    否则循环依赖）。由应用在启动时打开。 }
  OHOSPerfCtlLog: Boolean = False;

{ 32 bit direct pixel fill; fpimage's Rectangle() walks every pixel through
  the generic canvas API, which costs ~250ms on a full screen. }
procedure CDOhosFillImageRect32(AImage: TLazIntfImage; ARect: TRect; AColor: TColor);
{$endif}

function RenderWinControl(var AImage: TLazIntfImage;
  var ACanvas: TLazCanvas; ACDWinControl: TCDWinControl; ACDForm: TCDForm;
  const AParentClip: TRect): Boolean;
procedure RenderWinControlAndChildren(var AImage: TLazIntfImage;
  var ACanvas: TLazCanvas; ACDWinControl: TCDWinControl; ACDForm: TCDForm;
  const AParentClip: TRect);
{$ifdef CD_OHOS}
procedure CDOhosDrawControlFrame(ACDForm: TCDForm; const ARect: TRect;
  AWinControl: TWinControl);
{$endif}
procedure RenderForm(var AImage: TLazIntfImage;
  var ACanvas: TLazCanvas; AForm: TCustomForm);
function FindControlWhichReceivedEvent(AForm: TCustomForm;
  AControlsList: TFPList; AX, AY: Integer): TWinControl;
function FindControlPositionRelativeToTheForm(ALCLControl: TWinControl; AConsiderScrolling: Boolean = False): TPoint;
function FormPosToControlPos(ALCLControl: TWinControl; AX, AY: Integer): TPoint;

{ Non-client menu strip support (see TCDForm.MenuHeight).

  CDUpdateMenuGeometry measures the top-level captions of the form's
  TMainMenu and fills MenuHeight/MenuRects; it is cheap and idempotent, so it
  runs once per rendered frame. CDDrawMenuBar paints the strip into the form
  image, CDMenuBarItemAt/CDMenuBarMouseDown drive it from the input path. }
procedure CDUpdateMenuGeometry(ACDForm: TCDForm);
procedure CDDrawMenuBar(ACDForm: TCDForm; ACanvas: TLazCanvas);
function CDMenuBarItemAt(ACDForm: TCDForm; X, Y: Integer): Integer;
function CDMenuBarMouseDown(ACDForm: TCDForm; X, Y: Integer): Boolean;
function CDMenuBarMouseUp(ACDForm: TCDForm; X, Y: Integer): Boolean;
function CDMenuBarMouseMove(ACDForm: TCDForm; X, Y: Integer): Boolean;
{ Height of the menu strip of the form AControl lives in (0 when none). }
function CDMenuHeightOfControl(AControl: TWinControl): Integer;

{ Drop-down forms.

  TCDWSPopupMenu.Popup creates a plain TForm per drop-down (menu bar entries,
  combo boxes). They are registered here so the pointer dispatcher can answer
  one question: is this press landing outside an open drop-down?  Closing used
  to be left to "the press is outside the window it hit", which never fires for
  a small pop-up: hit testing returns the form *under* the pointer, so the test
  was always false and the drop-down stayed on screen until an entry was picked
  (or sometimes closed anyway, when the pointer happened to land on the pop-up
  window's surface). }
procedure CDRegisterPopupForm(AForm: TCustomForm);
function CDClosePopupFormsOutside(X, Y: Integer): Boolean;

{ OHOS window management.

  The backend owns exactly one surface and no system compositor, so every
  top-level window is software-composited by OHOSPaintAllPending. Window
  management is implemented on the same layer: managed windows (top-level
  forms that are not drop-downs/menus and have a border style) get a frame
  drawn around their image at composite time, and the pointer path routes
  title-bar drags, resize edges, the close button and click-to-front through
  TCDWidgetSet.OHOSWindowFrameInput.

  All zone geometry is expressed in *surface* coordinates using the
  DrawLeft/DrawTop recorded by the last composite - the same numbers the
  client hit test uses, so what the finger hits is what the user sees. }

const
  CDOhosFrameBorder   = 1;   // visible border thickness, px
  CDOhosTitleHeight   = 28;  // title bar height, px
  CDOhosCloseBtnSize  = 22;  // close button square, px
  CDOhosGrabWidth     = 8;   // resize grab band outside the border, px
  CDOhosMinWinWidth   = 120;
  CDOhosMinWinHeight  = 48;

{ Hit zones returned by CDOhosFrameZoneAt. }
const
  CDOhzNone = 0;
  CDOhzTitle = 1;
  CDOhzClose = 2;
  CDOhzLeft = 3;
  CDOhzRight = 4;
  CDOhzTop = 5;
  CDOhzBottom = 6;
  CDOhzTopLeft = 7;
  CDOhzTopRight = 8;
  CDOhzBottomLeft = 9;
  CDOhzBottomRight = 10;

{ True when AForm is one of the open drop-downs / popup menus. }
function CDOhosIsPopupForm(AForm: TCustomForm): Boolean;
{ A "managed window": a top-level form the window manager decorates and
  moves - not a drop-down, not borderless. }
function CDOhosIsManagedWindow(AForm: TCustomForm): Boolean;
{ Outer frame rectangle of a managed window (title bar + border + image). }
function CDOhosFrameRect(AWI: TCDNonNativeForm): TRect;
{ Which frame zone is at surface point (AX, AY). Checks managed/maximized
  itself and returns CDOhzNone for windows without a frame. }
function CDOhosFrameZoneAt(AWI: TCDNonNativeForm; AX, AY: Integer): Integer;
{ Clamp DrawLeft/DrawTop so the whole frame stays inside the surface. Only
  called for managed windows - drop-downs must keep their requested position. }
procedure CDOhosAdjustFramePos(AWI: TCDNonNativeForm; ASurfW, ASurfH: Integer);
{ Draw the frame of AWI into the base window's image, just before the window
  pixels are composited at DrawLeft/DrawTop. }
procedure CDOhosDrawWindowFrame(ABase: TCDForm; AWI: TCDNonNativeForm);
{ CDOhosFillImageRect32 is already declared above. }

// Other routines

function DateTimeToMilliseconds(aDateTime: TDateTime): Int64;
function IsValidDC(ADC: HDC): Boolean;
function IsValidGDIObject(AGDIObj: HGDIOBJ): Boolean;
function IsValidBitmap(ABitmap: HBITMAP): Boolean;
function RemoveAccelChars(AStr: string): string;

{ Diagnostic only: how many times a form's paint message has been sent. A
  label painted twice without a background fill in between comes out visibly
  bolder, and alternating bold/normal frames are exactly the "text flickers
  while typing" symptom. Comparing this counter before and after RenderForm
  separates "labels painted twice inside one render" from "the LCL repaints
  on its own somewhere else". }
var
  CDFormPaintCount: LongInt = 0;
  CDTextOutCount: LongInt = 0;

// Timers list management (for platforms that need it)

procedure InitTimersList();
procedure AddTimer(ATimer: TCDTimer);
function GetTimer(AIndex: Integer): TCDTimer;
function GetTimerCount(): Integer;
function GetSmallestTimerInterval(): Integer;
procedure RemoveTimer(ATimer: TCDTimer);
function FindTimerWithNativeHandle(ANativeHandle: PtrInt): TCDTimer;

// Font choosing routines

{$ifndef CD_UseNativeText}
procedure VerifyAndCleanUpFontDirectories(AFontDirectories: TStringList);
procedure FontsScanForTTF(APath: string; var AFontTable: THashedStringList);
procedure FontsScanDir(APath: string; var AFontPaths: TStringList; var AFontList: THashedStringList);
{$endif}

implementation

uses customdrawnint, Menus, customdrawn_common;

{$ifdef CD_OHOS}
function RectsOverlap(const A, B: TRect): Boolean;
begin
  Result := (A.Left < B.Right) and (B.Left < A.Right) and
            (A.Top < B.Bottom) and (B.Top < A.Bottom);
end;
procedure CDOhosFillImageRect32(AImage: TLazIntfImage; ARect: TRect; AColor: TColor);
var
  lFP: TFPColor;
  lVal: LongWord;
  lD: TRawImageDescription;
  lRow, lPix: PtrUInt;
  X, Y, lW, lH: Integer;
begin
  if (AImage = nil) or (AImage.PixelData = nil) then Exit;
  lD := AImage.DataDescription;
  if lD.BitsPerPixel <> 32 then Exit;

  lW := AImage.Width;
  lH := AImage.Height;
  if ARect.Left < 0 then ARect.Left := 0;
  if ARect.Top < 0 then ARect.Top := 0;
  if ARect.Right > lW then ARect.Right := lW;
  if ARect.Bottom > lH then ARect.Bottom := lH;
  if (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;

  lFP := TColorToFPColor(ColorToRGB(AColor));
  lVal := (LongWord(lFP.Red shr 8) shl lD.RedShift) or
          (LongWord(lFP.Green shr 8) shl lD.GreenShift) or
          (LongWord(lFP.Blue shr 8) shl lD.BlueShift) or
          (LongWord($FF) shl lD.AlphaShift);

  lRow := PtrUInt(AImage.PixelData) + PtrUInt(ARect.Top) * PtrUInt(lD.BytesPerLine);
  for Y := ARect.Top to ARect.Bottom - 1 do
  begin
    lPix := lRow + PtrUInt(ARect.Left) * 4;
    for X := ARect.Left to ARect.Right - 1 do
    begin
      PLongWord(lPix)^ := lVal;
      Inc(lPix, 4);
    end;
    Inc(lRow, PtrUInt(lD.BytesPerLine));
  end;
end;

{$endif}

var
  // List with the Z-order of non-native forms, index=0 is the bottom-most form
  NonNativeForms: TFPList = nil;
  lCurrentForm: TCDNonNativeForm = nil;

  // List of timers
  TimersList: TFPList = nil;

procedure AddCDWinControlToForm(const AForm: TCustomForm; ACDWinControl: TCDWinControl);
var
  lWindowInfo: TCDForm;
begin
  lWindowInfo := TCDForm(AForm.Handle);
  if lWindowInfo.Children = nil then lWindowInfo.Children := TFPList.Create;
  lWindowInfo.Children.Add(ACDWinControl);
end;

function GetCDWinControlList(const AForm: TCustomForm): TFPList;
var
  lWindowInfo: TCDForm;
begin
  lWindowInfo := TCDForm(AForm.Handle);
  if lWindowInfo.Children = nil then lWindowInfo.Children := TFPList.Create;
  Result := lWindowInfo.Children;
end;

procedure InitNonNativeForms();
begin
  if NonNativeForms <> nil then Exit;
  NonNativeForms := TFPList.Create;
end;

function GetCurrentForm(): TCDNonNativeForm;
begin
  {$IFDEF VerboseCDForms}
    DebugLn('GetCurrentForm');
  {$ENDIF}
  Result := lCurrentForm;
end;

function GetForm(AIndex: Integer): TCDNonNativeForm;
begin
  InitNonNativeForms();
  Result := TCDNonNativeForm(NonNativeForms.Items[AIndex]);
end;

function GetFormCount: Integer;
begin
  InitNonNativeForms();
  Result := NonNativeForms.Count;
end;

function AddNewForm(AForm: TCustomForm): TCDNonNativeForm;
var
  lFormInfo: TCDNonNativeForm;
begin
  {$IFDEF VerboseCDForms}
    DebugLn('AddNewForm');
  {$ENDIF}
  lFormInfo := TCDNonNativeForm.Create;
  lFormInfo.LCLForm := AForm;
  AddFormWithCDHandle(lFormInfo);
  Result := lFormInfo;
end;

procedure AddFormWithCDHandle(AHandle: TCDForm);
begin
  InitNonNativeForms();
  NonNativeForms.Insert(0, AHandle);
end;

function FindFormWithNativeHandle(AHandle: HWND): TCDForm;
var
  lCDForm: TCDForm;
  i: Integer;
begin
  Result := nil;
  InitNonNativeForms();
  for i := 0 to NonNativeForms.Count - 1 do
  begin
    lCDForm := TCDForm(NonNativeForms.Items[i]);
    if lCDForm.NativeHandle = AHandle then
    begin
      Result := lCDForm;
      Exit;
    end;
  end;
end;

procedure ShowForm(ACDForm: TCDNonNativeForm);
begin
  {$IFDEF VerboseCDForms}
    DebugLn(Format('ShowForm LCLForm=%s:%s', [ACDForm.LCLForm.Name, ACDForm.LCLForm.ClassName]));
  {$ENDIF}
  ACDForm.Visible := True;
  BringFormToFront(ACDForm);
  lCurrentForm := ACDForm;
end;

procedure HideForm(ACDForm: TCDNonNativeForm);
begin
  ACDForm.Visible := False;
  // update the Current Form if required, and invalidate too
  if lCurrentForm = ACDForm then
  begin
    lCurrentForm := FindTopMostVisibleForm();
    LCLIntf.InvalidateRect(HWND(lCurrentForm), nil, True);
  end;
  // Warn the LCL that the form was hidden
  LCLSendCloseQueryMsg(ACDForm.LCLForm);
end;

{ 窗体销毁时把它从 Z 序列表里摘掉。

  这个对象本身不释放（它可能还被别人引用），但留在列表里危害很大：
  FindTopMostVisibleForm 会把一个已经销毁的窗体重新选成 lCurrentForm，而它的
  Children 里全是已经释放的 TCDWinControl —— 下一次触摸做命中测试就会踩到野
  指针（SIGSEGV）。 }
procedure RemoveFormWithCDHandle(AHandle: TCDForm);
begin
  if NonNativeForms = nil then Exit;
  if lCurrentForm = TCDNonNativeForm(AHandle) then
    lCurrentForm := nil;
  NonNativeForms.Remove(AHandle);
end;

procedure BringFormToFront(ACDForm: TCDNonNativeForm);
var
  lCount, lCurIndex: Integer;
begin  InitNonNativeForms();
  lCount := NonNativeForms.Count;
  lCurIndex := NonNativeForms.IndexOf(ACDForm);
  {$IFDEF VerboseCDForms}
    DebugLn(Format('BringFormToFront lOldIndex=%d lNewIndex=%d', [lCurIndex, lCount-1]));
  {$ENDIF}
  NonNativeForms.Move(lCurIndex, lCount-1);
end;

procedure SendFormToBack(ACDForm: TCDNonNativeForm);
var
  lCurIndex: Integer;
begin
  // Hide the form
  ACDForm.Visible := False;

  InitNonNativeForms();
  lCurIndex := NonNativeForms.IndexOf(ACDForm);
  {$IFDEF VerboseCDForms}
    DebugLn(Format('SendFormToBack lOldIndex=%d lNewIndex=0', [lCurIndex]));
  {$ENDIF}
  NonNativeForms.Move(lCurIndex, 0);
end;

function FindTopMostVisibleForm: TCDNonNativeForm;
var
  lCount: Integer;
  lForm: TCDNonNativeForm;
  i: Integer;
begin
  Result := nil;
  InitNonNativeForms();
  // Iterate starting from Count to zero until we find a visible form
  lCount := NonNativeForms.Count;

  for i := lCount-1 downto 0 do
  begin
    lForm := TCDNonNativeForm(NonNativeForms.Items[i]);
    if lForm.Visible then
    begin
      Result := lForm;
      Break;
    end;
  end;
  {$IFDEF VerboseCDForms}
    DebugLn(Format('FindTopMostVisibleForm FoundIndex=%d FoundForm=%s:%s',
      [i, Result.LCLForm.Name, Result.LCLForm.ClassName]));
  {$ENDIF}
end;

// If AForceUpdate=True then it will update even if the width and height remain the same
procedure UpdateControlLazImageAndCanvas(var AImage: TLazIntfImage;
  var ACanvas: TLazCanvas; AWidth, AHeight: Integer; AFormat: TLazCanvasImageFormat;
  AData: Pointer = nil; AForceUpdate: Boolean = False;
  AFreeImageOnUpdate: Boolean = True; ADataOwner: Boolean = True);
var
  lRawImage: TRawImage;
  lPixelSize: Byte;
begin
  {$IFDEF VerboseCDLazCanvas}
    DebugLn(Format(':>[UpdateControlLazImageAndCanvas] Input Image: %x Canvas: %x',
      [PtrInt(AImage), PtrInt(ACanvas)]));
  {$ENDIF}
  // Check if the image needs update
  if (AImage = nil) or (AWidth <> AImage.Width) or (AHeight <> AImage.Height)
    or AForceUpdate then
  begin
    if (AImage <> nil) and AFreeImageOnUpdate then AImage.Free;
    // Free the canvas and create a new one if it is a dummy Canvas created for text metrics reading by GetDC(control)
    if (ACanvas <> nil) and ACanvas.HasNoImage then
    begin
      ACanvas.Free;
      ACanvas := nil;
    end;

    lRawImage.Init;
    case AFormat of
    clfRGB16_R5G6B5:  lRawImage.Description.Init_BPP16_R5G6B5(AWidth, AHeight);
    clfRGB24:  lRawImage.Description.Init_BPP24_R8G8B8_BIO_TTB(AWidth, AHeight);
    clfRGB24UpsideDown: lRawImage.Description.Init_BPP24_R8G8B8_BIO_TTB_UpsideDown(AWidth, AHeight);
    clfBGR24:  lRawImage.Description.Init_BPP24_B8G8R8_BIO_TTB(AWidth, AHeight);
    clfBGRA32: lRawImage.Description.Init_BPP32_B8G8R8A8_BIO_TTB(AWidth, AHeight);
    clfRGBA32: lRawImage.Description.Init_BPP32_R8G8B8A8_BIO_TTB(AWidth, AHeight);
    clfARGB32: lRawImage.Description.Init_BPP32_A8R8G8B8_BIO_TTB(AWidth, AHeight);
    end;

    // Now connect the pixel buffer or create one
    if AData = nil then lRawImage.CreateData(True)
    else
    begin
      case AFormat of
      clfRGB16_R5G6B5:
        lPixelSize := 2;
      clfRGB24, clfRGB24UpsideDown, clfBGR24:
        lPixelSize := 3;
      clfBGRA32, clfRGBA32, clfARGB32:
        lPixelSize := 4;
      end;

      lRawImage.Data := AData;
      lRawImage.DataSize := AWidth * lPixelSize * AHeight;
    end;

    AImage := TLazIntfImage.Create(AWidth, AHeight);
    AImage.SetRawImage(lRawImage, ADataOwner);

    if (ACanvas <> nil) then ACanvas.Free;
    ACanvas := TLazCanvas.Create(AImage);
    ACanvas.ImageFormat := AFormat;
  end;
  {$IFDEF VerboseCDLazCanvas}
    DebugLn(Format(':<[UpdateControlLazImageAndCanvas] Output Image: %x Canvas: %x',
      [PtrInt(AImage), PtrInt(ACanvas)]));
  {$ENDIF}
end;

procedure ClampToControlImage(ACDWinControl: TCDWinControl; var ARect: TRect);
begin
  if (ACDWinControl = nil) or (ACDWinControl.ControlImage = nil)
     or (ACDWinControl.ControlCanvas = nil) then
  begin
    ARect := Rect(0, 0, 0, 0);
    Exit;
  end;
  if ARect.Left < 0 then ARect.Left := 0;
  if ARect.Top < 0 then ARect.Top := 0;
  if ARect.Right > ACDWinControl.ControlImage.Width then
    ARect.Right := ACDWinControl.ControlImage.Width;
  if ARect.Bottom > ACDWinControl.ControlImage.Height then
    ARect.Bottom := ACDWinControl.ControlImage.Height;
  if (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then
    ARect := Rect(0, 0, 0, 0);
end;

procedure DrawFormBackground(var AImage: TLazIntfImage; var ACanvas: TLazCanvas; AForm: TCustomForm);
var
  lColor: TColor;
begin
  ACanvas.SaveState;
  ACanvas.ResetCanvasState;
  lColor := AForm.Color;
  { 内嵌窗体的白底应跟宿主主题：顶层窗体保留应用显式设的颜色，但作为
    子窗口承载一页内容的窗体，clWhite 只是“默认页面底”的写法。 }
  if (AForm.Parent <> nil) and (lColor = clWhite) then
    lColor := ColorToRGB(clForm)
  else if (lColor <> clForm) and (lColor <> clDefault) then
    lColor := ColorToRGB(lColor)
  else
    lColor := ColorToRGB(clForm);
  ACanvas.Brush.FPColor := TColorToFPColor(lColor);
  ACanvas.Pen.FPColor := TColorToFPColor(lColor);
  {$ifdef CD_OHOS}
  { Erase only the damaged part; the rest of the buffer still holds the last
    frame and is not flushed anyway. }
  if CDOhosClipValid
     and (CDOhosClipRect.Right > CDOhosClipRect.Left)
     and (CDOhosClipRect.Bottom > CDOhosClipRect.Top) then
    CDOhosFillImageRect32(AImage, CDOhosClipRect, lColor)
  else
    CDOhosFillImageRect32(AImage, Rect(0, 0, AImage.Width, AImage.Height), lColor);
  {$else}
  ACanvas.Rectangle(0, 0, AImage.Width, AImage.Height);
  {$endif}
  ACanvas.RestoreState(-1);
end;

// This does not render the win control itself, only it's children
// The WinControls themselves will render child TControls not descending from TWinControl
{$ifdef CD_OHOS}
{ TabControl 里放的 GraphicControl（TLabel / TImage / TShape…）要补画一次。

  注入的页签控件是个子窗口（TCDControl 是 TCustomControl），而渲染顺序是
  "父窗口自己先画、子窗口后画"。宿主 TTabControl 的 GraphicControl 就在父窗口
  自己那一步（LCL 的 PaintControls）画掉了，紧接着注入控件整块覆盖客户区，
  于是用户放在标签页里的标签、图片一个都看不见 —— 调 z 序没用，无论注入控件
  排在子窗口列表的哪一位，它都在父窗口的 PaintControls 之后。

  这里在它的子窗口都渲染完之后，把这些 GraphicControl 再画一遍。只对
  TTabControl / TPageControl 生效，别的容器没有这个问题。 }
procedure RenderTabGraphicChildren(var ACanvas: TLazCanvas;
  ACDWinControl: TCDWinControl; ACDForm: TCDForm);
var
  i: Integer;
  lChild: TControl;
  lBase: TPoint;
  lR: TRect;
begin
  if (ACDWinControl = nil) or (ACDWinControl.WinControl = nil) then Exit;
  if ACDWinControl.WinControl.ControlCount = 0 then Exit;
  lBase := FindControlPositionRelativeToTheForm(ACDWinControl.WinControl);
  lBase.Y := lBase.Y - ACDForm.ScrollY;
  for i := 0 to ACDWinControl.WinControl.ControlCount - 1 do
  begin
    lChild := ACDWinControl.WinControl.Controls[i];
    { 子窗口由 RenderChildWinControls 自己画，别重复。 }
    if (lChild is TWinControl) or (not lChild.Visible) then Continue;
    if (lChild.Width <= 0) or (lChild.Height <= 0) then Continue;
    lR := Bounds(lBase.X + lChild.Left, lBase.Y + lChild.Top,
      lChild.Width, lChild.Height);
    ACanvas.SaveState;
    try
      ACanvas.BaseWindowOrg := Point(lR.Left, lR.Top);
      ACanvas.WindowOrg := Point(0, 0);
      ACanvas.Clipping := True;
      ACanvas.ClipRect := lR;
      lChild.Perform(LM_PAINT, WParam(HDC(ACanvas)), 0);
    finally
      ACanvas.RestoreState(-1);
    end;
  end;
end;
{$endif}

procedure RenderChildWinControls(var AImage: TLazIntfImage;
  var ACanvas: TLazCanvas; ACDControlsList: TFPList; ACDForm: TCDForm;
  const AParentClip: TRect; AOnly: TWinControl);
var
  i, lChildrenCount: Integer;
  lCDWinControl: TCDWinControl;
  T0: QWord;
  lInv: Integer;
begin
  lChildrenCount := ACDControlsList.Count;
  {$ifdef VerboseCDWinControl}
  DebugLn(Format('[RenderChildWinControls] ACanvas=%x ACDControlsList=%x lChildrenCount=%d',
    [PtrInt(ACanvas), PtrInt(ACDControlsList), lChildrenCount]));
  {$endif}

  for i := 0 to lChildrenCount-1 do
  begin
    {$ifdef VerboseCDWinControl}
    DebugLn(Format('[RenderChildWinControls] i=%d', [i]));
    {$endif}

    lCDWinControl := TCDWinControl(ACDControlsList.Items[i]);

    { 只画指定的那个控件（窗体被它完整覆盖时，其它控件全在它下面，
      画了也看不见，纯粹浪费 CPU）。 }
    if (AOnly <> nil) and (lCDWinControl.WinControl <> AOnly) then
      Continue;

    {$ifdef CD_OHOS}
    { Region.Rect holds the control rectangle in form coordinates (filled by
      the previous pass).  If it cannot touch the damage rectangle there is no
      point in running its paint code at all - that is where the CPU went. }
    if CDOhosClipValid and (lCDWinControl.Region <> nil) and
       (lCDWinControl.Region.Rect.Right > lCDWinControl.Region.Rect.Left) and
       (lCDWinControl.Region.Rect.Bottom > lCDWinControl.Region.Rect.Top) and
       (not RectsOverlap(lCDWinControl.Region.Rect, CDOhosClipRect)) then
      Continue;
    {$endif}

    {$ifdef CD_OHOS}
    { 一个控件的绘制异常不能毁掉整帧。

      整个应用只有一个 Surface：这一帧只要有任何一个控件抛异常，缓冲区既不会
      画完也不会被提交，屏幕就停在上一帧 —— 表现出来是"点了没反应、画面卡住"，
      而且现场和出错的控件毫无关系（例如表格重绘时 TGroupBox 标题里的一次
      字体赋值）。这里把异常收敛成"这个控件这一帧不画"，并在 hilog 里留一条
      痕迹，好让真正的 bug 还能被找出来。

      出错时画布的状态栈里一定还压着这个控件自己那一层（RenderWinControl 开头
      SaveState，结尾才 RestoreState），补一次 RestoreState(-1) 把它弹掉，
      免得后面的控件带着错位的画布状态继续画。 }
    try
      lInv := lCDWinControl.InvalidateCount;
      T0 := GetTickCount64;
      RenderWinControlAndChildren(AImage, ACanvas, lCDWinControl, ACDForm, AParentClip);
      if OHOSPerfCtlLog and (lCDWinControl.WinControl <> nil) then
        OHOSLogMsg('LclCtl', Format('%s %dx%d inv=%d ms=%d',
          [lCDWinControl.WinControl.ClassName, lCDWinControl.WinControl.Width,
           lCDWinControl.WinControl.Height, lInv,
           LongInt(GetTickCount64 - T0)]));
    except
      on E: Exception do
      begin
        try
          ACanvas.RestoreState(-1);
        except
        end;
        OHOSLogMsg('LclRender', 'paint EXC ' + lCDWinControl.WinControl.ClassName
          + ': ' + E.ClassName + ': ' + E.Message);
      end;
    end;
    {$else}
    RenderWinControlAndChildren(AImage, ACanvas, lCDWinControl, ACDForm, AParentClip);
    {$endif}
    {$ifdef CD_OHOS}
    { TabControl 的 GraphicControl 子控件在父窗口那一趟就被注入控件盖掉了，
      子窗口画完之后补一次（见 RenderTabGraphicChildren）。 }
    if lCDWinControl.WinControl is TCustomTabControl then
      RenderTabGraphicChildren(ACanvas, lCDWinControl, ACDForm);
    {$endif}
  end;
end;

// Renders a WinControl, but not it's children
// Returns if the control is visible and therefore if its children should be rendered
{ Ascent and descent, in pixels, of a face at APoints. Control text is
  positioned from them instead of a fraction of the line height, so a
  machine that resolves 'default' to a different family still gets the
  same optical placement. }
procedure CDFontMetrics(const APath: string; APoints: Integer;
  out AAscent, ADescent: Integer);
{$ifndef CD_UseNativeText}
var
  Font: EasyLazFreeType.TFreeTypeFont;
{$endif}
begin
  {$ifndef CD_UseNativeText}
  Font := EasyLazFreeType.TFreeTypeFont.Create;
  try
    Font.Name := APath;
    Font.SizeInPoints := APoints;
    AAscent := Round(Font.Ascent);
    ADescent := Round(Font.Descent);
  finally
    Font.Free;
  end;
  if (AAscent <= 0) or (ADescent < 0) then
  begin
    AAscent := Round(APoints * 96 / 72 * 0.8);
    ADescent := Round(APoints * 96 / 72 * 0.2);
  end;
  {$else}
  AAscent := Round(APoints * 96 / 72 * 0.8);
  ADescent := Round(APoints * 96 / 72 * 0.2);
  {$endif}
end;

procedure CDNormalizeControlPaletteColor(AControl: TControl);
begin
  if AControl = nil then Exit;
  { light-blue 是默认外观，保留应用写的白色；其余预设都是“整窗换肤”，
    显式白底不归一就会在深色/森林等主题下留一块白页。 }
  if GetCDFlatPaletteKind = fpkLightBlue then Exit;
  if AControl.Color = clWhite then
    AControl.Color := clForm;
end;

{ 深色主题下，"应用自己写的浅色底"要不要跟着变暗？

  这类颜色（控件画廊第 10 页那块 clSkyBlue 内容面板就是）是显式 RGB，名义
  上和调色板无关，本不该被改写；可整窗换肤之后它会在深色界面里留一块刺眼的
  亮块，而且上面由调色板决定的浅色文字（clWindowText）正好和它撞成"浅字压
  浅底"，几乎看不见。

  折中做法是只在"铺底色"这一步适配：控件自己的 Color 一律不动（切回浅色主
  题颜色自然复原），填背景 / 擦背景时按色相把它压到当前调色板的亮度附近 ——
  保留 22% 的原色偏移，块与块、块与面板之间仍然分得出来。 }
{ 相对亮度（0..255），用来判断"文字和底色是不是撞在一起了"。 }
function CDLuminance(ARGB: TColorRef): Integer;
begin
  Result := ((ARGB and $FF) * 299 + ((ARGB shr 8) and $FF) * 587
    + ((ARGB shr 16) and $FF) * 114) div 1000;
end;

function CDPaletteIsDark: Boolean;
begin
  Result := CDLuminance(ColorToRGB(GetDefaultDrawer().FallbackPalette.Form)) < 128;
end;

function CDAdaptBackgroundColor(AColor: TColor): TColor;
const
  CKeepPercent = 22;
var
  lSrc, lFace: TColorRef;
  lR, lG, lB, lFR, lFG, lFB: Integer;
begin
  Result := AColor;
  { 系统色（clForm / clWindow / clBtnFace…）本来就按调色板解析，不必适配。 }
  if (AColor = clNone) or (PtrInt(AColor) < 0) then Exit;
  lSrc := ColorToRGB(AColor);

  if not CDPaletteIsDark then
  begin
    { 浅色主题下也有一种要救的情况：容器把背景写死成纯白。浅色蓝的 Form 是
      淡蓝(235,240,245)，整页纯白时露出的是白斑，"控件"页看着就不像浅蓝主题
      —— 其它配色的 Form 本来就接近白，所以只有它显眼。这里只换纯白，别的
      显式浅色一律不动：报表纸面那种白是绘制出来的，不是控件底色，不受影响；
      输入框的白底走 clWindow（系统色，上面已 Exit）。 }
    if lSrc = clWhite then
      Result := ColorToRGB(GetDefaultDrawer().FallbackPalette.Form);
    Exit;
  end;

  lR := lSrc and $FF;
  lG := (lSrc shr 8) and $FF;
  lB := (lSrc shr 16) and $FF;
  { 本来就偏暗的颜色在深色主题里并不刺眼，原样保留。 }
  if (lR * 299 + lG * 587 + lB * 114) div 1000 < 140 then Exit;
  lFace := ColorToRGB(GetDefaultDrawer().FallbackPalette.Form);
  lFR := lFace and $FF;
  lFG := (lFace shr 8) and $FF;
  lFB := (lFace shr 16) and $FF;
  lR := lFR + (lR - lFR) * CKeepPercent div 100;
  lG := lFG + (lG - lFG) * CKeepPercent div 100;
  lB := lFB + (lB - lFB) * CKeepPercent div 100;
  Result := TColor(lR or (lG shl 8) or (lB shl 16));
end;

procedure CDRefreshBrushCache(ABrush: TBrush);
var
  lColor: TColor;
begin
  if ABrush = nil then Exit;
  lColor := ABrush.Color;
  if PtrInt(lColor) >= 0 then Exit;   // 显式 RGB，与调色板无关
  ABrush.Color := clNone;
  ABrush.Color := lColor;
end;

procedure CDRefreshControlBrushes(AWinControl: TWinControl);
begin
  if AWinControl = nil then Exit;
  { 只刷 TWinControl 自己的擦除画刷。控件画布（Canvas.Brush）刻意不碰：
    没有句柄的控件（隐藏的页面、还没显示过的子控件）取 Canvas 会为"量文字"
    临时建一个 dummy DC，遍历整棵隐藏控件树时批量创建会把离屏图像的状态搞
    坏，之后在渲染里 memcpy 到野指针（SIGSEGV）。画布画刷交给 graphics 那边
    "系统色按真实 RGB 做缓存键"的修复 —— 主题一变键就变，句柄自然重建。 }
  CDRefreshBrushCache(AWinControl.Brush);
end;

procedure CDRefreshControlEraseBrush(AWinControl: TWinControl);
var
  lColor, lResolved: TColor;
begin
  if AWinControl = nil then Exit;
  CDNormalizeControlPaletteColor(AWinControl);
  CDRefreshControlBrushes(AWinControl);
  lColor := AWinControl.Color;
  if lColor = clNone then Exit;
  { SetColor only refreshes the cached brush when the value really changes;
    toggling through clNone keeps the symbolic colour and fixes repeated
    palette switches as well. }
  lResolved := AWinControl.GetRGBColorResolvingParent;
  AWinControl.Color := clNone;
  AWinControl.Color := lColor;
  { 擦背景的画刷也走同一个"深色适配"，否则 LCL 的 WMEraseBkgnd 会用原色
    把 RenderWinControl 里铺好的底色整块盖回去（面板/标签的底色就是擦
    出来的）。 }
  AWinControl.Brush.Color := CDAdaptBackgroundColor(lResolved);
end;

procedure CDMarkControlTreeInvalid(ACDWinControl: TCDWinControl);
var
  i: Integer;
  lInjected: TCDWinControl;
  lWinControl: TWinControl;
begin
  if ACDWinControl = nil then Exit;
  lWinControl := ACDWinControl.WinControl;
  { 隐藏的控件（已经关闭、但实例还留着的控件画廊就是这种）不参与这轮刷新：
    它们此刻没有有效的离屏图像，被标脏之后 `重新显示` 时会拿上一帧的图像
    去 CanvasCopyRect，源缓冲区已经释放 —— 表现就是切几次配色再打开页面
    直接 SIGSEGV（memcpy 到野指针）。显示的时候 LCL 自己会发 Invalidate，
    那时再按当前调色板重画。 }
  if ACDWinControl.InvalidateCount < 1 then ACDWinControl.InvalidateCount := 1;
  CDRefreshControlEraseBrush(lWinControl);
  if ACDWinControl.CDControlInjected and (ACDWinControl.CDControl <> nil) and
     (ACDWinControl.CDControl.Handle <> 0) then
  begin
    lInjected := TCDWinControl(ACDWinControl.CDControl.Handle);
    if (lInjected <> nil) and (lInjected <> ACDWinControl) then
    begin
      if lInjected.InvalidateCount < 1 then lInjected.InvalidateCount := 1;
      CDRefreshControlEraseBrush(lInjected.WinControl);
    end;
  end;
  if ACDWinControl.Children <> nil then
    for i := 0 to ACDWinControl.Children.Count - 1 do
      CDMarkControlTreeInvalid(TCDWinControl(ACDWinControl.Children.Items[i]));
end;

procedure CDMarkFormTreeInvalid(AForm: TCustomForm);
var
  lList: TFPList;
  lNode: TCDWinControl;
  i: Integer;
begin
  if (AForm = nil) or (not AForm.HandleAllocated) then Exit;
  lList := GetCDWinControlList(AForm);
  if lList = nil then Exit;
  for i := 0 to lList.Count - 1 do
  begin
    lNode := TCDWinControl(lList.Items[i]);
    if lNode = nil then Continue;
    CDMarkControlTreeInvalid(lNode);
  end;
end;

procedure CDOHOSForceRepaint;
var
  i: Integer;
begin
  CDForceDrawAllControlBackgrounds := True;
  for i := 0 to Screen.CustomFormCount - 1 do
    if Screen.CustomForms[i] <> nil then
      CDMarkFormTreeInvalid(Screen.CustomForms[i]);
end;

function RenderWinControl(var AImage: TLazIntfImage; var ACanvas: TLazCanvas;
  ACDWinControl: TCDWinControl; ACDForm: TCDForm;
  const AParentClip: TRect): Boolean;
var
  lWinControl, lParentControl: TWinControl;
  struct : TPaintStruct;
  lCanvas: TCanvas;
  lControlCanvas: TLazCanvas;
  lBaseWindowOrg: TPoint;
  lControlStateEx: TCDControlStateEx;
  lBevel: Integer;
  lPanelRect: TRect;
  lDrawControl: Boolean;
  lRepainted: Boolean;
  lRegion:TLazRegionWithChilds;
  lFontPath: String;
  lLF: TLogFont;
  lWasClipping: Boolean;
  lGroupPoints: Integer;
  lGroupAscent, lGroupDescent: Integer;
  lGroupCaptionMiddle: Integer;
  lCapHeight: Integer;
  {$ifdef CD_OHOS}
  lCtlRect, lDmgRect, lLocalDmg, lFullRect, lFillRect, lBlitRect: TRect;
  {$endif}
  lParentClipRect: TRect;
  { 本帧要用的底色（深色主题下会把应用写的浅色底压暗）。 }
  lBgColor: TColor;
  lSavedTextBg: TColor;
  lFontSource: TControl;
  lFontHeight: Integer;
  lTBState: TCDToolBarStateEx;
  lTBItem: TCDToolBarItem;
  lTBButton: TToolButton;
  lTBKind: TCDToolbarItemKind;
  lTBIndex: Integer;
  lTBCurX: Integer;
  {$ifdef CD_OHOS}
  { 分段计时（诊断用）：图像重建 / 背景填充 / LCL paint 消息 / 贴回父画布。 }
  lTMark: QWord;
  lImgMs, lBgMs, lPaintMs, lBlitMs: LongInt;
  {$endif}
begin
  Result := False;
  {$ifdef CD_OHOS}
  lImgMs := 0;
  lBgMs := 0;
  lPaintMs := 0;
  lBlitMs := 0;
  {$endif}

  lWinControl := ACDWinControl.WinControl;

  {$ifdef VerboseCDWinControl}
  DebugLn(Format('[RenderWinControl] lWinControl=%x Name=%s:%s Left=%d'
    + ' Top=%d Width=%d Height=%d', [PtrInt(lWinControl), lWinControl.Name, lWinControl.ClassName,
    lWinControl.Left, lWinControl.Top, lWinControl.Width, lWinControl.Height]));
  {$endif}

  if lWinControl.Visible = False then Exit;
  { 控件画廊这类“建好后再显示”的页面是 TPanel，ShowHide 不一定走到；
    在真正绘制前再归一一次，保证非默认调色板下 clWhite 页面不会留白。 }
  CDNormalizeControlPaletteColor(lWinControl);


  { A zero-sized control would create a zero-dimension TLazIntfImage
    in UpdateImageAndCanvas, whose FLineStarts table is never built --
    a subsequent CanvasCopyRect then crashes in GetDataLineStart on
    the nil positions array. There's nothing meaningful to render
    here. }
  if (lWinControl.Width <= 0) or (lWinControl.Height <= 0) then Exit;

  {$ifdef CD_OHOS}
  { Nothing inside the damage rectangle: never build an image or run its paint
    handler.  This is what keeps an idle memo from costing 55ms per blink. }
  if CDOhosClipValid then
  begin
    lCtlRect := Bounds(ACDWinControl.Region.Rect.Left, ACDWinControl.Region.Rect.Top,
      lWinControl.Width, lWinControl.Height);
    if (lCtlRect.Right > lCtlRect.Left) and (lCtlRect.Bottom > lCtlRect.Top)
       and (not RectsOverlap(lCtlRect, CDOhosClipRect)) then
      Exit;
  end;
  {$endif}

  { 注入的 CD 控件（复选框、单选钮、分组框、标签页、日历…）是按自己的
    TCDControl.Font 画的，而这份字体只在控件注入时拷过一次，之后 LCL 侧改
    Font 不会传过来 —— 表现就是"别的控件字号都调大了，只有复选框的文字还是
    很小"。每次绘制前同步一次，改动立刻生效。 }
  lFontSource := lWinControl;
  lFontHeight := Abs(lFontSource.Font.Height);
  { Font.Height = 0 表示这个控件没设字体、跟着父控件走。CD 的度量全靠字体高度
    定缩放，沿 Parent 链找到第一个真正设了字体的祖先，否则对话框里的编辑框、
    复选框都会按 96dpi 画成一小条。 }
  while (lFontHeight = 0) and (lFontSource.Parent <> nil) do
  begin
    lFontSource := lFontSource.Parent;
    lFontHeight := Abs(lFontSource.Font.Height);
  end;

  if ACDWinControl.CDControl <> nil then
    ACDWinControl.CDControl.Font.Assign(lFontSource.Font);

  { 注入控件的内部度量（复选框方块、单选圆圈、标签页、日历格）是按 96dpi
    写的固定像素。这里按当前控件的字体算出放大倍数，绘制期间度量统一乘上它，
    方块的尺寸才跟得上文字。 }
  CDUIScale := CDUIScaleForHeight(lFontHeight);

  // Disable the drawing itself, but keep the window org and region operations
  // or else clicking and other things are broken
  lDrawControl := ACDWinControl.IsControlBackgroundVisible() or CDForceDrawAllControlBackgrounds;

  // Save the Canvas state
  ACanvas.SaveState;
  ACanvas.ResetCanvasState;

  // lBaseWindowOrg makes debugging easier
  // Iterate to find the appropriate BaseWindowOrg relative to the parent control
  lBaseWindowOrg := FindControlPositionRelativeToTheForm(lWinControl);
  { The client area starts below the form's menu strip, so both the drawing
    origin and the hit box shift down by the same amount. }
  Inc(lBaseWindowOrg.Y, ACDForm.MenuHeight);
  ACanvas.BaseWindowOrg := Point(lBaseWindowOrg.X, lBaseWindowOrg.Y - ACDForm.ScrollY);
  ACanvas.WindowOrg := Point(0, 0);

  // Prepare the clippping relative to the form
  ACanvas.Clipping := True;
  ACDWinControl.Region.Rect := Bounds(lBaseWindowOrg.X, lBaseWindowOrg.Y - ACDForm.ScrollY,
    lWinControl.Width, lWinControl.Height);
  {$ifdef CD_OHOS}
  { 用 ClipRect 而不是 ClipRegion。

    ClipRegion 需要一个 TFPCustomRegion 对象：fpcanvas 的 SetClipRegion 会把它
    接过去并在下一次赋值时 Free 掉，而 TLazRegionWithChilds 的边界矩形/命中
    语义都不是给"画布裁剪"用的 —— 拿它当裁剪区会让绘制落在图像外面（越界写
    像素），几帧之后堆被写坏，进程在毫不相干的地方 SIGSEGV。

    ClipRect 是画布自持的普通矩形（内部只建一个 TFPRectRegion），坐标就是
    Surface/窗体像素，正好等于这里的 Region.Rect。 }
  lFullRect := ACDWinControl.Region.Rect;
  lCtlRect := lFullRect;
  { A child must never paint outside its parent. The previous code only
    clipped to the child's own bounds, so a button scrolled below a
    TScrollBox kept drawing over the form background. }
  if not IsRectEmpty(AParentClip) then
    if not IntersectRect(lCtlRect, lCtlRect, AParentClip) then
    begin
      ACanvas.RestoreState(-1);
      Exit(False);
    end;
  { 提前算：下面回贴分支要用它决定"整块贴"还是"按脏区切片贴"。 }
  lRepainted := (ACDWinControl.InvalidateCount > 0) and lDrawControl;

  if CDOhosClipValid then
  begin
    if not IntersectRect(lDmgRect, lCtlRect, CDOhosClipRect) then
    begin
      ACanvas.RestoreState(-1);
      Exit(False);
    end;
    ACanvas.ClipRect := lDmgRect;
  end
  else
  begin
    lDmgRect := lCtlRect;
    ACanvas.ClipRect := lCtlRect;
  end;
  {$else}
  lParentClipRect := ACDWinControl.Region.Rect;
  if (not IsRectEmpty(AParentClip)) and
     (not IntersectRect(lParentClipRect, lParentClipRect, AParentClip)) then
  begin
    ACanvas.RestoreState(-1);
    Exit(False);
  end;
  lRegion := TLazRegionWithChilds.Create;
  lRegion.Assign(ACDWinControl.Region);
  lRegion.SetAsSimpleRectRegion(lParentClipRect);
  ACanvas.ClipRegion := lRegion;
  {$endif}


  lControlCanvas := ACanvas;

  {$ifdef WLDIAG_TEXTSHAKE}
  if (GetEnvironmentVariable('WLDBG_GB') <> '') and (lWinControl is TCustomGroupBox) then
    WriteLn(StdErr, Format('[gb] %s.%s inval=%d drawbg=%s children=%s w=%d h=%d',
      [lWinControl.Name, lWinControl.ClassName, ACDWinControl.InvalidateCount,
       BoolToStr(lDrawControl, True),
       IntToStr(Ord(ACDWinControl.Children <> nil)) + '/' +
         IntToStr(IfThen(ACDWinControl.Children <> nil, ACDWinControl.Children.Count, 0)),
       lWinControl.Width, lWinControl.Height]));
  {$endif}

  { 这个控件这一帧是否真的重画过（InvalidateCount>0 走下面的 LCLSendPaintMsg，
    否则只是把缓存图像重新回贴）。lRepainted 已在裁剪分支前算好。 }

  if lRepainted then
  begin
    {$ifdef CD_OHOS}
    lTMark := GetTickCount64;
    {$endif}
    ACDWinControl.UpdateImageAndCanvas();
    {$ifdef CD_OHOS}
    lImgMs := LongInt(GetTickCount64 - lTMark);
    {$endif}
    lControlCanvas := ACDWinControl.ControlCanvas;
    ACDWinControl.InvalidateCount := 0;

    { 底色统一在这里算一次：深色主题下应用写的浅色底按调色板压暗，浅色主题
      下原样返回。擦背景的画刷同步成同一个值 —— 后面的 WMEraseBkgnd 会用它
      重新铺满客户区，用原色就等于把这里铺的底色盖掉。 }
    lBgColor := CDAdaptBackgroundColor(lWinControl.GetRGBColorResolvingParent());
    lWinControl.Brush.Color := lBgColor;

    { 控件离屏画布上的字体颜色初始是"未设置"（FPColor 全 0 = 纯黑）。多数
      控件在 Paint 里会自己 Assign 字体，等于顺手把颜色解析了；但 TToolButton
      这类控件只把标题递给 ThemeServices.DrawText，从不碰 Canvas.Font ——
      于是工具栏文字永远用默认黑。绘制前按控件自己的 Font.Color 先播一次
      种子，控件自己的 Paint 之后仍然可以覆盖。 }
    if (lControlCanvas.Font <> nil) and (lWinControl.Font.Color <> clNone) then
      lControlCanvas.Font.FPColor :=
        TColorToFPColor(ColorToRGB(lWinControl.Font.Color));

    {$ifdef CD_OHOS}
    { 控件离屏图（ControlImage）跨帧保留：尺寸不变时 UpdateImageAndCanvas
      不会重建它，于是上一帧的像素一直留在里面。VirtualTreeView 这类控件的
      Paint 只按 rcPaint 画它认为要画的部分，行背景没有整块覆盖，旧文字就
      留在离屏图上，每次回贴都连同旧字一起贴到屏幕 —— 屏幕上是"新字压旧字"
      的重影，首次显示时离屏图还是全零（黑），所以先黑底后白底。

      重画前把整块离屏图填成控件自己的背景色，离屏图就是干净的，剩下的内容
      由控件自己画。 }
    lFillRect := Rect(0, 0, lWinControl.Width, lWinControl.Height);
    lControlCanvas.SaveState;
    try
      lControlCanvas.Brush.Style := bsSolid;
      lControlCanvas.Brush.FPColor := TColorToFPColor(lBgColor);
      lControlCanvas.Pen.Style := psClear;
      lControlCanvas.FillRect(lFillRect);
    finally
      lControlCanvas.RestoreState(-1);
    end;
    {$endif}

    // Special drawing for some native controls
    if (lWinControl is TCustomPanel) or (lWinControl is TTabSheet)
     or (lWinControl is TCustomPage) or (lWinControl is TNotebook)  then
    begin
      // Erase the background of TPanel controls, since it can draw it's own border, but fails to draw it's own background
      // and also erase the background for TTabSheet (children of TPageControl) and TCustomPage (children of TNotebook)
      lControlCanvas.SaveState;
      lControlCanvas.Brush.FPColor := TColorToFPColor(lBgColor);
      lControlCanvas.Pen.FPColor := lControlCanvas.Brush.FPColor;
      {$ifdef CD_OHOS}
      lTMark := GetTickCount64;
      {$endif}
      lControlCanvas.Rectangle(Bounds(0, 0, lWinControl.Width, lWinControl.Height));
      {$ifdef CD_OHOS}
      lBgMs := LongInt(GetTickCount64 - lTMark);
      {$endif}
      lControlCanvas.RestoreState(-1);
    end;

    // Send the drawing message
    {$ifdef VerboseCDWinControl}
    DebugLn('[RenderWinControl] before LCLSendPaintMsg');
    {$endif}
    FillChar(struct, SizeOf(TPaintStruct), 0);
    struct.hdc := HDC(lControlCanvas);
    { rcPaint 不能留 0：VirtualTreeView 这类控件先从 PaintStruct^.rcPaint
      取更新区，空矩形会被判成"没有需要重绘的内容"而整段跳过 Paint。
      这里给整块客户区，与 Win32 首次显示时的行为一致。 }
    struct.rcPaint := Rect(0, 0, lWinControl.Width, lWinControl.Height);
    {$ifdef CD_OHOS}
    lTMark := GetTickCount64;
    {$endif}
    { 把当前控件的底色告诉 SetTextColor：面板标题这类写死黑字在深色底上
      会被换成调色板的文字色（见 TCDWidgetSet.SetTextColor）。 }
    lSavedTextBg := CDOhosTextBgColor;
    CDOhosTextBgColor := lBgColor;
    try
      LCLSendEraseBackgroundMsg(lWinControl, struct.hdc);
      LCLSendPaintMsg(lWinControl, struct.hdc, @struct);
    finally
      CDOhosTextBgColor := lSavedTextBg;
    end;
    {$ifdef CD_OHOS}
    lPaintMs := LongInt(GetTickCount64 - lTMark);
    {$endif}
    {$ifdef VerboseCDWinControl}
    DebugLn('[RenderWinControl] after LCLSendPaintMsg');
    {$endif}

    { The GroupBox frame and caption are painted AFTER the LCL erase/paint
      messages above: the erase-background handler fills the whole client
      area and wipes anything painted before it, which is why the frame
      never showed up. TCustomGroupBox paints nothing itself (it has no
      Paint override), so the frame must come entirely from the widgetset. }
    if lWinControl is TCustomGroupBox then
    begin
      lControlCanvas.SaveState;
      lControlStateEx := TCDControlStateEx.Create;
      try
        lControlStateEx.Font := lWinControl.Font;
        lControlStateEx.Caption := lWinControl.Caption;
        lControlStateEx.ParentRGBColor := lWinControl.GetRGBColorResolvingParent();
        { TCDControlStateEx's fields are plain data with no setter linkage:
          DrawGroupBox fills the background with FPParentRGBColor, which
          stays zeroed (black) unless set explicitly. Before the reorder
          the black fill was hidden underneath the erase-background pass;
          now that the frame is drawn last it must be correct. }
        lControlStateEx.FPParentRGBColor :=
          TColorToFPColor(lControlStateEx.ParentRGBColor);
        GetDefaultDrawer().DrawGroupBox(lControlCanvas, Point(0,0),
          Size(lWinControl.Width, lWinControl.Height), [], lControlStateEx);
      finally
        lControlStateEx.Free;
        lControlCanvas.RestoreState(-1);
      end;
    end;

  end;

  // Here we actually blit the control to the form canvas
  {$ifdef CD_OHOS}
  lTMark := GetTickCount64;
  {$endif}
  if lDrawControl then
  {$ifdef CD_OHOS}
  begin
    { 重画过的控件整块贴，但只能贴到"父裁剪之后"的范围内。原来一律贴
      Width x Height 的整块，父控件裁剪（上面的 lCtlRect ∩ AParentClip）
      就白做了：滚动容器里的子控件会画到框外面去 —— TScrollBox 里那块
      900dp 宽的面板在整页重绘时会横着冲出框外、压在旁边的控件上。
      未重画的分支用 lDmgRect，本来就是裁剪后的区域。 }
    if lRepainted then
      lLocalDmg := Rect(lCtlRect.Left - lFullRect.Left, lCtlRect.Top - lFullRect.Top,
        lCtlRect.Right - lFullRect.Left, lCtlRect.Bottom - lFullRect.Top)
    else
      lLocalDmg := Rect(lDmgRect.Left - lFullRect.Left, lDmgRect.Top - lFullRect.Top,
        lDmgRect.Right - lFullRect.Left, lDmgRect.Bottom - lFullRect.Top);
    { 源必须真的有一块可读的像素：控件在"重新显示 + 换过配色"这种路径上可能
      还没建出离屏图（ControlImage / ControlCanvas 为 nil），或者图像尺寸落后
      于控件尺寸（刚被 SetBounds 放大）。直接 CanvasCopyRect 会按控件尺寸从
      一块更小的缓冲区里 memcpy，读到映射区外就是 SIGSEGV。 }
    ClampToControlImage(ACDWinControl, lLocalDmg);
    if (lLocalDmg.Right > lLocalDmg.Left) and (lLocalDmg.Bottom > lLocalDmg.Top) then
      ACanvas.CanvasCopyRect(ACDWinControl.ControlCanvas,
        lLocalDmg.Left, lLocalDmg.Top, lLocalDmg.Left, lLocalDmg.Top,
        lLocalDmg.Right - lLocalDmg.Left, lLocalDmg.Bottom - lLocalDmg.Top);
  end;
  {$else}
  lBlitRect := Rect(0, 0, lWinControl.Width, lWinControl.Height);
  ClampToControlImage(ACDWinControl, lBlitRect);
  if (lBlitRect.Right > lBlitRect.Left) and (lBlitRect.Bottom > lBlitRect.Top) then
    ACanvas.CanvasCopyRect(ACDWinControl.ControlCanvas, 0, 0, 0, 0,
      lBlitRect.Right, lBlitRect.Bottom);
  {$endif}
  {$ifdef CD_OHOS}
  lBlitMs := LongInt(GetTickCount64 - lTMark);
  {$endif}


  { Group captions straddle the frame line -- half of the text height above
    the line, half below, the way GTK and Win32 draw them. The upper half
    falls outside the control rect, and the control canvas is only
    Width x Height, so the glyphs cannot be cached there: the blit would cut
    them. They are painted here instead, every time the control is blitted.

    Painting them must NOT be tied to InvalidateCount. Only the first render
    of a control enters the invalidation branch above; every later repaint
    re-blits the cached control image over the form, so a caption drawn once
    would be wiped by the next frame -- which is exactly what made the group
    titles vanish.

    WLDualTextOut rasterises straight into ACanvas.Image and works in
    absolute image pixels; it does not apply BaseWindowOrg the way TextOut
    does, so the control offset is added by hand. }
  if lDrawControl and (lWinControl is TCustomGroupBox) and (lWinControl.Caption <> '') then
  begin
    { The frame drawn above has no caption: DrawGroupBox only paints the
      rounded border.  The label straddles the frame line, so half of it falls
      outside the control rectangle and cannot live in the cached control
      canvas.  It is therefore painted straight onto the form canvas, every
      frame, using the same ascender/descender based positioning the frame
      used for its top line. }
    FillChar(lLF, SizeOf(lLF), 0);
    lLF.lfHeight := -Abs(lWinControl.Font.Height);
    if lLF.lfHeight = 0 then lLF.lfHeight := -12;
    StrPCopy(lLF.lfFaceName, 'default');
    lFontPath := CDWidgetSet.BackendGetFontPath(lLF, '');
    if lFontPath <> '' then
    begin
      lGroupPoints := MulDiv(Abs(lLF.lfHeight), 72, 96);
      if lGroupPoints < 7 then lGroupPoints := 7;
      CDFontMetrics(lFontPath, lGroupPoints, lGroupAscent, lGroupDescent);
      lGroupCaptionMiddle := (lGroupAscent + lGroupDescent) div 2;

      { 标题的字号直接沿用控件的 Font.Size（points）。

        CDOhosTextOut 把 canvas 字体的 Size 当作 points 交给
        TFreeTypeFont.SizeInPoints，而这份 FreeType 用 DefaultResolution=96
        光栅化，像素高 = Size * 96 / 72 —— 和 LCL 自己画字用的
        Font.Height = -Size*96/72 完全一致。
        以前这里传的是像素高度 |Font.Height|，等于按 points 又放大了一次，
        标题比正文大 4/3，"分组框/复选组标题偏大"就是这么来的。 }
      lCapHeight := Abs(lLF.lfHeight);

      lWasClipping := ACanvas.Clipping;
      ACanvas.Clipping := False;
      try
        { Notch: clear the frame line behind the caption before the glyphs go
          down, otherwise the line runs through the text.
          宽度按实际的标题字号算 —— 用 96dpi 的 points 值算出来的缺口比字窄，
          最后一个字会被边框线穿过去。 }
        ACanvas.Pen.Style := psClear;
        ACanvas.Brush.Style := bsSolid;
        ACanvas.Brush.FPColor :=
          TColorToFPColor(lWinControl.GetRGBColorResolvingParent());
        ACanvas.Rectangle(Bounds(3, 0,
          UTF8Length(lWinControl.Caption) * lCapHeight + 12,
          lGroupCaptionMiddle * 2));
        ACanvas.Brush.Style := bsClear;
        { TLazCanvas 的 Font 是 TFPEmptyFont。TFont 不能 Assign 进去 ——
          TFPEmptyFont 继承 TFPCustomFont，而 fpcanvas 的字体类只认
          TFPCustomFont，遇到 LCL 的 TFont 会走 TPersistent.Assign 抛
          EConvertError('Cannot assign a TFont to a TFPEmptyFont')。
          这个异常会中断整帧渲染（单 Surface 架构下等于屏幕冻在旧画面上），
          所以只能逐项拷贝：CDOhosTextOut 只读 Name / Size / FPColor。 }
        ACanvas.Font.Name := lWinControl.Font.Name;
        { points，不是像素：见上面的说明。Font.Size 为 0（继承父字体）
          时用像素高换算回 points 兜底。 }
        ACanvas.Font.Size := lWinControl.Font.Size;
        if ACanvas.Font.Size <= 0 then
          ACanvas.Font.Size := lGroupPoints;
        ACanvas.Font.FPColor := TColorToFPColor(ColorToRGB(clBtnText)); { follow active palette }
        { 垂直居中到 DrawGroupBox 画的那条边框线上：那条线在
          FCaptionMiddle = 字形像素高的一半（lGroupCaptionMiddle）处，
          标题上下各占一半，跟 GTK/Win32 的画法一致。 }
        CDOhosTextOut(ACanvas, 6 + lBaseWindowOrg.X,
          lBaseWindowOrg.Y - ACDForm.ScrollY
            + lGroupCaptionMiddle - lCapHeight div 2,
          lWinControl.Caption);
      finally
        ACanvas.Clipping := lWasClipping;
      end;
    end;
  end;

  { TPanel：LCL 的 TCustomPanel.Paint 本来就会画 bevel 和标题，但它在这个
    后端拿不到可用的 Canvas，一个像素都上不去。ControlCanvas 上画同样无效
    （回贴后屏幕没有任何变化），所以这里直接写窗体图像的像素：
    CDOhosFillImageRect32 正是"擦背景"用的那个函数，写进去就一定上屏；
    标题继续用 CDOhosTextOut 光栅化到同一张图上。

    必须每帧画，不能挂在 InvalidateCount 上 —— 后面的帧只是回贴缓存，
    画一次的内容会被下一帧的回贴盖掉。 }
  // Now restore it
  ACanvas.RestoreState(-1);

  {$ifdef CD_OHOS}
  if OHOSPerfCtlLog and (lImgMs + lBgMs + lPaintMs + lBlitMs > 0) then
    OHOSLogMsg('LclCtl2', Format('%s %dx%d img=%d bg=%d paint=%d blit=%d',
      [lWinControl.ClassName, lWinControl.Width, lWinControl.Height,
       lImgMs, lBgMs, lPaintMs, lBlitMs]));
  {$endif}

  Result := True;
end;

// Render a WinControl and all it's children
{ 在父窗体画布上直接画工具栏（绝对坐标）。必须在 RenderChildWinControls
  之后调用：TToolButton 是 TWinControl，渲染时会用自己的 ControlCanvas
  把按钮区填成父色，若在 RenderWinControl 阶段画工具栏，内容会被子控件
  覆盖掉（实测第5页工具栏完全空白）。这里用 TFPCustomCanvas 原语绘制，
  避免 DrawToolBar 的 TCanvas 参数与 TLazCanvas 不兼容。 }

{ TCustomGrid（TDBGrid / TStringGrid / TDrawGrid）的 bsSingle 边框。

  原生后端由窗口系统的 WS_BORDER 画这条边；customdrawn 后端没有原生边框，
  TCustomGrid.Paint 又只在 Flat=True 时才自己画（TDBGrid 的 Flat 默认 False，
  它指望 widgetset 画）—— 结果就是网格在界面上一条边都没有，和旁边的编辑框、
  面板、分组框完全不是一套视觉，用户反馈"grid 没了边框"。

  位置与 TCustomGrid.DrawBorder 一致：控件矩形最外一圈 1px，颜色取当前配色的
  WindowFrame，跟着配色切换走。 }
procedure CDOhosDrawControlFrame(ACDForm: TCDForm; const ARect: TRect;
  AWinControl: TWinControl);
var
  lColor: TColor;
  R: TRect;
begin
  if (ACDForm = nil) or (ACDForm.Image = nil) or (AWinControl = nil) then Exit;
  if not (AWinControl is TCustomGrid) then Exit;
  if TCustomGrid(AWinControl).BorderStyle <> bsSingle then Exit;
  if (ARect.Right - ARect.Left < 4) or (ARect.Bottom - ARect.Top < 4) then Exit;

  lColor := ColorToRGB(GetDefaultDrawer().FallbackPalette.WindowFrame);

  R := Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + 1);
  CDOhosFillImageRect32(ACDForm.Image, R, lColor);
  R := Rect(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom);
  CDOhosFillImageRect32(ACDForm.Image, R, lColor);
  R := Rect(ARect.Left, ARect.Top, ARect.Left + 1, ARect.Bottom);
  CDOhosFillImageRect32(ACDForm.Image, R, lColor);
  R := Rect(ARect.Right - 1, ARect.Top, ARect.Right, ARect.Bottom);
  CDOhosFillImageRect32(ACDForm.Image, R, lColor);
end;

procedure RenderWinControlAndChildren(var AImage: TLazIntfImage;
  var ACanvas: TLazCanvas; ACDWinControl: TCDWinControl; ACDForm: TCDForm;
  const AParentClip: TRect);
var
  ChildClip: TRect;
begin
  if not RenderWinControl(AImage, ACanvas, ACDWinControl, ACDForm, AParentClip) then Exit;

  ChildClip := ACDWinControl.Region.Rect;
  if (not IsRectEmpty(AParentClip)) and
     (not IntersectRect(ChildClip, ChildClip, AParentClip)) then Exit;

  // Now Draw all sub-controls
  if ACDWinControl.Children <> nil then
    RenderChildWinControls(AImage, ACanvas, ACDWinControl.Children,
      ACDForm, ChildClip);

  {$ifdef CD_OHOS}
  { 边框必须画在子控件之后：网格右侧的竖滚动条正好压在控件矩形的最右一列，
    先画就被它盖掉了。 }
  CDOhosDrawControlFrame(ACDForm, ChildClip, ACDWinControl.WinControl);
  {$endif}
end;

{$ifdef CD_OHOS}
{ 主窗体上若有可见的 TWinControl 完整覆盖客户区（例如控件画廊的全屏 TPanel），
  它下面的所有 TGraphicControl（TLabel/TStaticText/TImage…）都必然看不见。
  但 LCL 的 LMPaint 仍会把它们画到窗体画布上 —— 单 Surface 架构下，这些像素
  不一定会被上层面板的回贴覆盖：切页签触发的局部刷新帧只回贴脏矩形，标签就
  从面板下方透出来（用户截图中标题/姓名/城市/备注/状态文字浮在画廊上）。
  既然它们完全被遮住，直接跳过整段 LMPaint；面板关闭、不再有控件覆盖客户区
  时自动恢复。这是 z-order 层面的正确处理，而不是继续给局部刷新打补丁。 }
function CDOhosFormCoveringControl(AForm: TCustomForm): TWinControl;
var
  I: Integer;
  C: TControl;
begin
  Result := nil;
  if AForm = nil then Exit;
  for I := 0 to AForm.ControlCount - 1 do
  begin
    C := AForm.Controls[I];
    if not (C is TWinControl) or (not C.Visible) then Continue;
    if (C.Left <= 0) and (C.Top <= 0) and
       (C.Width >= AForm.ClientWidth) and (C.Height >= AForm.ClientHeight) then
      Exit(TWinControl(C));
  end;
end;

function CDOhosFormCoveredByWinControl(AForm: TCustomForm): Boolean;
begin
  Result := CDOhosFormCoveringControl(AForm) <> nil;
end;
{$endif}

// Draws a form and all of its child controls
procedure RenderForm(var AImage: TLazIntfImage; var ACanvas: TLazCanvas;
  AForm: TCustomForm);
var
  struct : TPaintStruct;
  lWindowHandle: TCDForm;
  lFormCanvas: TLazCanvas;
  lSavedTextBg: TColor;
  lDrawControl: Boolean;
  lFocusPos: TPoint;
  T0: QWord;
begin
  lWindowHandle := TCDForm(AForm.Handle);

  { A form's TMainMenu is a non-client strip on this backend: measure it before
    anything is laid out, so the client origin below matches the pixels the
    strip will occupy. }
  CDUpdateMenuGeometry(lWindowHandle);

  { Drop any clipping region left behind by the previous frame's last child.
    TLazCanvas.SaveState/RestoreState copy the Clipping *flag* but not the
    region itself, so the region assigned by the last rendered TCDWinControl
    survives into the next frame. With it in force, DrawFormBackground's fill
    is confined to that stale rectangle: everything outside it -- the labels,
    typically -- is not erased, so their glyphs get composited on top of the
    previous frame's glyphs and come out roughly twice as dark. Because the
    leak only takes effect on the frame after a control repaints, the text
    alternates between normal and bold: exactly the "TLabel flickers while
    typing in the edit" symptom. The form-level paint is by definition a
    whole-surface operation, so clipping must be off here. }
  ACanvas.Clipping := False;

  { Same class of leak for the origin: while painting a graphic control the
    LCL moves the canvas origin to that control's position, and
    TLazCanvas.ResetCanvasState only resets pen and brush. DrawFormBackground
    would then paint its (0,0,W,H) rectangle displaced by whatever offset the
    previous frame ended on, so the real background was never erased. What is
    left behind is the previous frame's glyphs, and the new text is composited
    on top of them: one frame of visibly bolder labels per caption change.
    Clear the origin before the erase. }
  ACanvas.BaseWindowOrg := Point(0, 0);
  ACanvas.WindowOrg := Point(0, 0);

  // Disable the drawing itself, but keep the window org and region operations
  // or else clicking and other things are broken, specially in Android
  //
  // If the form is smaller then the buffer (this might happen in Android)
  // then we need to force drawing the background to erase old contents of the buffer
  //
  // Consider also if the user wants to manually disable the background drawing
  {$ifdef CD_OHOS}
  { 永远是 True。

    IsControlBackgroundVisible 会在"某个子控件刚好覆盖整个窗体"时返回 False
    （CustomDrawn 想省掉一次背景擦除）。在别的后端这没问题 —— 每个控件有自己的
    原生窗口，它自己会收到绘制。但 OHOS 上整个应用只有一个 Surface，所有控件都
    由这一次 LMPaint 画出来；一旦它为 False，这一帧就什么都不画：
    控件状态变了、屏幕停在旧画面上。表现为"整屏面板翻页/切换后画面不刷新"。 }
  lDrawControl := True;
  {$else}
  lDrawControl := lWindowHandle.IsControlBackgroundVisible() or (AForm.Height < AImage.Height) or CDForceDrawAllControlBackgrounds;
  {$endif}
  if Assigned(CDWidgetset.DisableFormBackgroundDrawingProc) then
  begin
    if not CDWidgetset.DisableFormBackgroundDrawingProc(AForm) then
      if lDrawControl then
        DrawFormBackground(AImage, ACanvas, AForm);
  end
  else if lDrawControl then
    DrawFormBackground(AImage, ACanvas, AForm);

  // Consider the form scrolling
  // ToDo: Figure out why this "div 2" factor is necessary for drawing non-windows controls and remove this factor
  // If you remove this factor then the wincontrols are fine,
  // but graphiccontrols scroll with a different speed which is a huge problem
  ACanvas.BaseWindowOrg := Point(0, - lWindowHandle.ScrollY div 2
    + lWindowHandle.MenuHeight);
  ACanvas.WindowOrg := Point(0, 0);

  lFormCanvas := ACanvas;

  {$ifdef CD_OHOS}
  { 有全屏面板盖住客户区时跳过窗体的 LMPaint。

    LCL 的 TWinControl.PaintControls 会把窗体上的所有 TGraphicControl
    （TLabel/TStaticText…）都画一遍 —— 这些控件没有自己的 CD 句柄，不受
    RenderChildWinControls 的 z-order 与脏矩形约束。而本后端只有一个 Surface，
    面板只回贴它自己的脏矩形：切页签那样的小范围刷新里，标签被重画到面板
    覆盖的区域上却没人擦掉，就成了"标题/姓名/城市从画廊里透出来"的残影。

    LCLIntf.IntersectClipRect 在本后端是空实现（ExtSelectClipRGN 被注释掉），
    靠 ClipRect 限制 PaintControls 这条路走不通。既然这些标签此时必然被面板
    完全遮住，最正确、也最省的做法就是不画它们。面板隐藏后本条件自动不成立。 }
  if lDrawControl and (not CDOhosFormCoveredByWinControl(AForm)) then
  {$else}
  if lDrawControl then
  {$endif}
  begin
    // Send the paint message to the LCL
    {$IFDEF VerboseCDForms}
      DebugLn(Format('[RenderForm] OnPaint event started context: %x', [struct.hdc]));
    {$ENDIF}
    FillChar(struct, SizeOf(TPaintStruct), 0);
    struct.hdc := HDC(lFormCanvas);
    Inc(CDFormPaintCount);

    { 窗体画布同时也是所有 TGraphicControl 的画布，它的字体颜色初始是"未设置"
      （FPColor 全 0 = 纯黑）。TLabel 这类控件会在 Paint 里 Assign 自己的
      字体，颜色顺带被解析；但 TToolButton 只把标题递给 ThemeServices.DrawText，
      一次都不碰 Canvas.Font —— 于是整个工具栏永远用这团黑：浅色主题下碰巧
      看得过去，切到深色主题就是黑字压深色底。这里先用窗体自己的 Font.Color
      播一次种子，控件自己的 Paint 之后仍然可以覆盖。 }
    if (lFormCanvas.Font <> nil) and (AForm.Font.Color <> clNone) then
      lFormCanvas.Font.FPColor := TColorToFPColor(ColorToRGB(AForm.Font.Color));

    {$ifdef CD_OHOS}
    { 窗体自身的 WM_PAINT 走 LCL 的 PaintControls，它会把所有 TGraphicControl
      （标签、图形控件）整块重画一遍，完全不管脏矩形 —— 拖动一个 640x420 的
      窗口时，主窗体上 8 个标签每帧要重新光栅化，光这一段就 28ms。把画布裁剪
      到脏区域后，只有真正落在脏区内的绘制才会落到像素上。 }
    if CDOhosClipValid then
    begin
      ACanvas.Clipping := True;
      ACanvas.ClipRect := CDOhosClipRect;
    end
    else
      { 整幅重画：必须显式关掉裁剪。RectVisible 现在按裁剪区回答控件可见性，
        这里若留着上一帧的裁剪矩形，标签会被判成"不可见"而整块不画。 }
      ACanvas.Clipping := False;
    {$endif}

    T0 := GetTickCount64;
    { 窗体画布上画的都是 TGraphicControl（标签、工具按钮…），它们的底色
      就是窗体底色 —— 同样告诉 SetTextColor，写死的深色文字才不会在深色
      主题下消失。 }
    lSavedTextBg := CDOhosTextBgColor;
    CDOhosTextBgColor := CDAdaptBackgroundColor(AForm.GetRGBColorResolvingParent);
    try
      LCLSendPaintMsg(AForm, struct.hdc, @struct);
    finally
      CDOhosTextBgColor := lSavedTextBg;
      ACanvas.Clipping := False;
      Inc(OHOSPerfFormPaintMS, LongInt(GetTickCount64 - T0));
    end;

    {$IFDEF VerboseCDForms}
      DebugLn('[RenderForm] OnPaint event ended');
    {$ENDIF}
  end;

  // Now paint all child win controls
  T0 := GetTickCount64;
  {$ifdef CD_OHOS}
  { 有控件完整覆盖客户区时（画廊面板），只画它一个：下面的控件看不见，
    每帧重画它们只是白烧 CPU —— 切换页签时主窗体的 memo/编辑框各要
    20-30ms，叠起来就是上百毫秒。 }
  RenderChildWinControls(AImage, ACanvas, GetCDWinControlList(AForm), lWindowHandle,
    Rect(0, 0, 0, 0), CDOhosFormCoveringControl(AForm));
  {$else}
  RenderChildWinControls(AImage, ACanvas, GetCDWinControlList(AForm),
    lWindowHandle, Rect(0, 0, 0, 0));
  {$endif}
  Inc(OHOSPerfChildMS, LongInt(GetTickCount64 - T0));

  // The strip is drawn last: it must cover whatever the client paint spilled
  // into the top rows of the window.
  CDDrawMenuBar(lWindowHandle, ACanvas);

  { Keyboard (Tab) focus ring for a standard LCL button. Such a button
    paints itself, so neither the drawer nor RenderWinControl sees it;
    draw the ring onto the composited form image. }
  if CDKeyboardNavFocus and (CDFocusedButton <> nil) and
     (GetParentForm(CDFocusedButton) = AForm) and
     CDFocusedButton.Visible and CDFocusedButton.Enabled then
  begin
    lFocusPos := FindControlPositionRelativeToTheForm(CDFocusedButton);
    ACanvas.Clipping := False;
    ACanvas.BaseWindowOrg := Point(0, 0);
    ACanvas.WindowOrg := Point(0, 0);
    ACanvas.Pen.Style := psSolid;
    { TColor is $00BBGGRR: $000A84FF is a 2px orange accent ring. }
    ACanvas.Pen.FPColor := TColorToFPColor($000A84FF);
    ACanvas.Pen.Width := 2;
    ACanvas.Brush.Style := bsClear;
    ACanvas.Rectangle(lFocusPos.X, lFocusPos.Y + lWindowHandle.MenuHeight,
      lFocusPos.X + CDFocusedButton.Width,
      lFocusPos.Y + lWindowHandle.MenuHeight + CDFocusedButton.Height);
    ACanvas.Pen.Width := 1;
  end;

end;

function FindControlWhichReceivedEvent(AForm: TCustomForm;
  AControlsList: TFPList; AX, AY: Integer): TWinControl;

  { 深度优先、自顶向下（列表尾 = Z 序最高）。

    老实现只在顶层列表检查一次 HandleObjectShouldBeVisible，往下的层次交给
    TLazRegionWithChilds.IsPointInRegion 自动下钻 —— 下钻不看可见性，也没人
    保证 Region.Childs 里的矩形都是对的（隐藏控件、被 SetBounds 挪过的控件
    的矩形可能停留在错位值上），于是点击会命中看不见的控件，甚至命中别的
    层次的注入控件（第 6 页 TPageControl 的区域盖住页签行导致崩溃那次就是）。

    这个后端的 Region 永远是简单矩形（CreateHandle/SetBounds/Render 都只写
    Rect），逐层用 Rect 判断即可。每层都重新过 HandleObjectShouldBeVisible，
    隐藏的子树在任何深度都进不来。 }
  function Walk(AList: TFPList): TWinControl;
  var
    i: Integer;
    lCur: TCDWinControl;
    R: TRect;
  begin
    Result := nil;
    if AList = nil then Exit;
    for i := AList.Count-1 downto 0 do
    begin
      lCur := TCDWinControl(AList.Items[i]);
      if (lCur = nil) or (lCur.Region = nil) or (lCur.WinControl = nil) then
        Continue;
      if not lCur.WinControl.HandleObjectShouldBeVisible then Continue;
      { 禁用控件（含其子树）不接收鼠标：IsEnabled 沿父级链检查。 }
      if not lCur.WinControl.IsEnabled then Continue;
      R := lCur.Region.Rect;
      if (AX < R.Left) or (AY < R.Top) or (AX >= R.Right) or (AY >= R.Bottom) then
        Continue;
      { 先给子控件机会：它们 Z 序更高、更精确（例如注入 TSpinEdit 里的
        TUpDown）。没有更深的命中才落到本控件。 }
      Result := Walk(lCur.Children);
      if Result <> nil then Exit;
      if lCur.CDControl <> nil then
        Result := lCur.CDControl
      else
        Result := lCur.WinControl;
      Exit;
    end;
  end;

begin
  Result := Walk(AControlsList);
  if Result = nil then
    Result := AForm;
end;

function FindControlPositionRelativeToTheForm(ALCLControl: TWinControl; AConsiderScrolling: Boolean = False): TPoint;
var
  lParentControl: TWinControl;
  lParentHandle: TCDBaseControl;
  lScroll, lParentPos: TPoint;
begin
  lParentControl := ALCLControl.Parent;
  if lParentControl = nil then Exit(Point(0, 0));
  // Iterate to find the appropriate BaseWindowOrg relative to the parent control
  Result := Point(ALCLControl.Left, ALCLControl.Top);
  repeat
    if AConsiderScrolling and lParentControl.HandleAllocated then
    begin
      lParentHandle := TCDBaseControl(lParentControl.Handle);
      lScroll := Point(lParentHandle.ScrollX, lParentHandle.ScrollY);
    end
    else lScroll := Point(0, 0);

    if (lParentControl is TCustomForm) then lParentPos := Point(0, 0)
    else lParentPos := Point(lParentControl.Left, lParentControl.Top);

    Result.X := Result.X + lParentPos.X - lScroll.X;
    Result.Y := Result.Y + lParentPos.Y - lScroll.Y;
    lParentControl := lParentControl.Parent;
  until lParentControl = nil;
end;

function FormPosToControlPos(ALCLControl: TWinControl; AX, AY: Integer): TPoint;
var
  lControlPos: TPoint;
begin
  lControlPos := FindControlPositionRelativeToTheForm(ALCLControl, True);
  { The renderer places the client area below the menu strip, so the control's
    position inside the window is its form position plus the strip height. The
    input path works in window coordinates -- without this the pointer would be
    MenuHeight pixels off for every control of a form that has a menu. }
  Inc(lControlPos.Y, CDMenuHeightOfControl(ALCLControl));
  Result.X := AX - lControlPos.X;
  Result.Y := AY - lControlPos.Y;
end;

{ ------------------------------------------------------------------
  Non-client menu strip
  ------------------------------------------------------------------ }

function CDMenuHeightOfControl(AControl: TWinControl): Integer;
var
  lForm: TWinControl;
begin
  Result := 0;
  lForm := AControl;
  while (lForm <> nil) and (not (lForm is TCustomForm)) do
    lForm := lForm.Parent;
  if (lForm = nil) or (not lForm.HandleAllocated) then Exit;
  Result := TCDForm(lForm.Handle).MenuHeight;
end;

var
  CDPopupForms: TFPList = nil;  // of TCustomForm, the open drop-downs

procedure CDRegisterPopupForm(AForm: TCustomForm);
begin
  if AForm = nil then Exit;
  if CDPopupForms = nil then
    CDPopupForms := TFPList.Create;
  if CDPopupForms.IndexOf(AForm) < 0 then
    CDPopupForms.Add(AForm);
end;

function CDClosePopupFormsOutside(X, Y: Integer): Boolean;
var
  I: Integer;
  lForm: TCustomForm;
begin
  Result := False;
  if CDPopupForms = nil then Exit;
  for I := CDPopupForms.Count - 1 downto 0 do
  begin
    lForm := TCustomForm(CDPopupForms[I]);
    if (lForm = nil) or (not lForm.Visible) then Continue;
    { Inside the drop-down: leave it alone, the item under the pointer handles
      the press itself. }
    if (X >= lForm.Left) and (X < lForm.Left + lForm.Width)
      and (Y >= lForm.Top) and (Y < lForm.Top + lForm.Height) then Continue;
    lForm.Hide;
    Result := True;
  end;
end;

{ The font the strip is measured and drawn with. Forms usually leave Font.Size
  at 0 ("inherit"), and a zero-sized font makes ExtTextOut draw nothing at all,
  so fall back to the LCL menu font and force a usable size. }
function CDMenuStripFont(ACDForm: TCDForm): HFONT;
var
  lFont: TFont;
begin
  Result := 0;
  if ACDForm = nil then Exit;
  lFont := TFont(ACDForm.MenuFont);
  if lFont = nil then
  begin
    lFont := TFont.Create;
    if (ACDForm.LCLForm <> nil) and (Abs(ACDForm.LCLForm.Font.Size) > 0) then
      lFont.Assign(ACDForm.LCLForm.Font)
    else
      lFont.Assign(Screen.MenuFont);
    if lFont.Size <= 0 then
      lFont.Size := 10;
    ACDForm.MenuFont := lFont;
  end;
  Result := lFont.Handle;
end;

procedure CDUpdateMenuGeometry(ACDForm: TCDForm);
var
  M: TMainMenu;
  I, N, X, H: Integer;
  Cap: string;
  Sz: TSize;
  lDC: HDC;
begin
  if ACDForm = nil then Exit;
  ACDForm.MenuHeight := 0;
  SetLength(ACDForm.MenuRects, 0);
  if (ACDForm.LCLForm = nil) or (ACDForm.Canvas = nil) then Exit;
  M := ACDForm.LCLForm.Menu;
  if (M = nil) or (M.Items.Count = 0) then Exit;

  { Measure with the form font selected on the form canvas: the caption widths
    must match what CDDrawMenuBar draws, and ExtTextOut/GetTextExtentPoint both
    read the font from the DC. }
  lDC := HDC(ACDForm.Canvas);
  CDWidgetset.SelectObject(lDC, CDMenuStripFont(ACDForm));

  Sz.cx := 0;
  Sz.cy := 0;
  CDWidgetset.GetTextExtentPoint(lDC, PChar('Ag'), 2, Sz);
  H := Sz.cy + 12;
  if H < 22 then H := 22;

  SetLength(ACDForm.MenuRects, M.Items.Count);
  N := 0;
  X := 6;
  for I := 0 to M.Items.Count - 1 do
  begin
    if not M.Items[I].Visible then Continue;
    Cap := RemoveAccelChars(M.Items[I].Caption);
    Sz.cx := 0;
    Sz.cy := 0;
    if Cap <> '' then
      CDWidgetset.GetTextExtentPoint(lDC, PChar(Cap), Length(Cap), Sz);
    ACDForm.MenuRects[N] := Rect(X, 0, X + Sz.cx + 22, H);
    Inc(X, Sz.cx + 22);
    Inc(N);
  end;
  SetLength(ACDForm.MenuRects, N);
  if N = 0 then Exit;
  ACDForm.MenuHeight := H;
end;

{ TColor ($00BBGGRR) to TFPColor, resolving system colours first: the plain
  TColorToFPColor turns clBtnFace ($8000000F) into a near-black. }
function CDColorToFP(AColor: TColor): TFPColor;
var
  C: TColor;
begin
  C := ColorToRGB(AColor);
  Result.Red := (C and $FF) * 257;
  Result.Green := ((C shr 8) and $FF) * 257;
  Result.Blue := ((C shr 16) and $FF) * 257;
  Result.Alpha := $FFFF;
end;

{ ---------------------------------------------------------------------------
  OHOS window management helpers.  See the interface section above.
  --------------------------------------------------------------------------- }

function CDOhosIsPopupForm(AForm: TCustomForm): Boolean;
begin
  Result := (CDPopupForms <> nil) and (AForm <> nil)
    and (CDPopupForms.IndexOf(Pointer(AForm)) >= 0);
end;

function CDOhosIsManagedWindow(AForm: TCustomForm): Boolean;
begin
  Result := (AForm <> nil)
    and not (csDestroying in AForm.ComponentState)
    and (AForm.BorderStyle <> bsNone)
    and not CDOhosIsPopupForm(AForm);
end;

function CDOhosFrameRect(AWI: TCDNonNativeForm): TRect;
var
  W, H, B, TH: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if (AWI = nil) or (AWI.LCLForm = nil) then Exit;
  B := CDOhosFrameBorder;
  TH := CDOhosTitleHeight;
  W := AWI.LCLForm.Width;
  H := AWI.LCLForm.Height;
  Result := Rect(AWI.DrawLeft - B, AWI.DrawTop - TH - B,
                 AWI.DrawLeft + W + B, AWI.DrawTop + H + B);
end;

function CDOhosFrameZoneAt(AWI: TCDNonNativeForm; AX, AY: Integer): Integer;
var
  B, TH, CS, G: Integer;
  IX0, IY0, IX1, IY1: Integer;
  CR: TRect;
  lSizeable: Boolean;
begin
  Result := CDOhzNone;
  if (AWI = nil) or (AWI.LCLForm = nil) then Exit;
  { 最大化窗口铺满 surface，没有框；弹窗（下拉/菜单）和 bsNone 窗体同样不参与。 }
  if AWI.Maximized then Exit;
  if not CDOhosIsManagedWindow(AWI.LCLForm) then Exit;

  B := CDOhosFrameBorder;
  TH := CDOhosTitleHeight;
  CS := CDOhosCloseBtnSize;
  G := CDOhosGrabWidth;
  IX0 := AWI.DrawLeft;
  IY0 := AWI.DrawTop;
  IX1 := IX0 + AWI.LCLForm.Width;
  IY1 := IY0 + AWI.LCLForm.Height;

  { 关闭按钮优先：它叠在标题栏矩形内。 }
  CR := Rect(IX1 - 6 - CS, IY0 - TH + (TH - CS) div 2,
             IX1 - 6, IY0 - TH + (TH - CS) div 2 + CS);
  if (AX >= CR.Left) and (AX < CR.Right) and (AY >= CR.Top) and (AY < CR.Bottom) then
    Exit(CDOhzClose);

  { 标题栏（不含按钮）＝ 拖动区。 }
  if (AX >= IX0) and (AX < IX1) and (AY >= IY0 - TH) and (AY < IY0) then
    Exit(CDOhzTitle);

  { 缩放命中带只给 bsSizeable：对话框本来就不可缩放，边框纯装饰。 }
  lSizeable := AWI.LCLForm.BorderStyle = bsSizeable;
  if not lSizeable then Exit;

  { 四角优先于四边。命中带画在边框外侧 G 像素 + 边框本身，手指才够得着。 }
  if (AX >= IX1 - B) and (AX < IX1 + G) then
  begin
    if (AY >= IY1 - B) and (AY < IY1 + G) then Exit(CDOhzBottomRight);
    if (AY >= IY0 - TH - G) and (AY < IY0 - TH + B) then Exit(CDOhzTopRight);
  end;
  if (AX >= IX0 - G) and (AX < IX0 + B) then
  begin
    if (AY >= IY1 - B) and (AY < IY1 + G) then Exit(CDOhzBottomLeft);
    if (AY >= IY0 - TH - G) and (AY < IY0 - TH + B) then Exit(CDOhzTopLeft);
  end;
  if (AY >= IY1 - B) and (AY < IY1 + G) and (AX >= IX0 - G) and (AX < IX1 + G) then
    Exit(CDOhzBottom);
  if (AY >= IY0 - TH - G) and (AY < IY0 - TH + B)
    and (AX >= IX0 - G) and (AX < IX1 + G) then
    Exit(CDOhzTop);
  { 左右边框带（标题栏下方到窗口底）。 }
  if (AX >= IX0 - G) and (AX < IX0 + B) and (AY >= IY0 - TH) and (AY < IY1) then
    Exit(CDOhzLeft);
  if (AX >= IX1 - B) and (AX < IX1 + G) and (AY >= IY0 - TH) and (AY < IY1) then
    Exit(CDOhzRight);
end;

procedure CDOhosAdjustFramePos(AWI: TCDNonNativeForm; ASurfW, ASurfH: Integer);
var
  B, TH: Integer;
begin
  if AWI = nil then Exit;
  { 最大化窗口铺满 surface、没有标题栏，不能套用"标题栏必须留在 surface 里"
    这条钳位规则：它会把 DrawTop 抬到 29、DrawLeft 抬到 1，合成时整幅内容
    向右下偏，surface 顶部 29 行 / 左侧 1 列就留着前一个窗口（主窗体）的像素。
    报表预览、报表设计器都是最大化的模态窗体，症状正是菜单条/工具条上方
    露出一行主界面的残留文字（用户反馈"红框里的文字被挡住"）。 }
  if AWI.Maximized then Exit;
  B := CDOhosFrameBorder;
  TH := CDOhosTitleHeight;
  { 标题栏必须留在 surface 里，否则窗口看得见却拖不了。 }
  if AWI.DrawTop < TH + B then AWI.DrawTop := TH + B;
  if AWI.DrawTop > ASurfH - TH - 40 then AWI.DrawTop := ASurfH - TH - 40;
  if AWI.DrawLeft < B then AWI.DrawLeft := B;
  if AWI.DrawLeft > ASurfW - 80 then AWI.DrawLeft := ASurfW - 80;
end;

procedure CDOhosDrawWindowFrame(ABase: TCDForm; AWI: TCDNonNativeForm);
var
  C: TLazCanvas;
  DC: HDC;
  IX0, IY0, IX1, IY1, B, TH, CS: Integer;
  bx0, by0, bx1, by1, I, GX, GY, Sz2: Integer;
  Cap: string;
  Sz: TSize;
  { 边框 / 标题栏 / 关闭按钮的颜色全部取当前配色的实时值。
    以前是写死的浅色字面量（$00EBEBEB 标题栏、clBlack 标题字）：切到深色
    配色后标题栏还是浅灰、标题文字还是黑的，和整个界面完全脱节 —— 用户反馈
    "深色配色时，窗口的文字是黑色的"。 }
  lPal: TCDColorPalette;
  CDFrameBorderC, CDFrameFace, CDFrameLine: TColor;
  CDFBtnGlyph, CDTitleText: TColor;
begin
  if (ABase = nil) or (ABase.Canvas = nil) or (ABase.Canvas.Image = nil) then Exit;
  if (AWI = nil) or (AWI.LCLForm = nil) or (not AWI.Visible) then Exit;
  if AWI.Maximized then Exit;
  if not CDOhosIsManagedWindow(AWI.LCLForm) then Exit;

  lPal := GetDefaultDrawer().FallbackPalette;
  CDFrameBorderC := ColorToRGB(lPal.WindowFrame);
  CDFrameFace    := ColorToRGB(lPal.ActiveCaption);
  CDFrameLine    := ColorToRGB(lPal.BtnShadow);
  CDFBtnGlyph    := ColorToRGB(lPal.CaptionText);
  CDTitleText    := ColorToRGB(lPal.CaptionText);

  B := CDOhosFrameBorder;
  TH := CDOhosTitleHeight;
  CS := CDOhosCloseBtnSize;
  IX0 := AWI.DrawLeft;
  IY0 := AWI.DrawTop;
  IX1 := IX0 + AWI.LCLForm.Width;
  IY1 := IY0 + AWI.LCLForm.Height;

  C := ABase.Canvas;
  { 与 CDDrawMenuBar 相同的复位顺序：先 BaseWindowOrg 再 WindowOrg。 }
  C.Clipping := False;
  C.BaseWindowOrg := Point(0, 0);
  C.WindowOrg := Point(0, 0);

  { 1) 整个框外接矩形涂成边框色，随后标题栏条带再涂回面板色，
      留下的就是 B 像素的边框环。窗口客户区像素随后由 CompositeFrom 盖上。 }
  CDOhosFillImageRect32(ABase.Image, Rect(IX0 - B, IY0 - TH - B, IX1 + B, IY1 + B),
    CDFrameBorderC);
  CDOhosFillImageRect32(ABase.Image, Rect(IX0, IY0 - TH, IX1, IY0), CDFrameFace);
  CDOhosFillImageRect32(ABase.Image, Rect(IX0, IY0 - B, IX1, IY0), CDFrameLine);

  { 2) 关闭按钮：扁平风格 —— 不再画灰底方块和 1px 边框，10x10 的 1px ×
        直接落在标题条上（22px 命中区，四边各 6px 居中）。悬停时整块
        红底、× 变白，与 drmkms / wayland 后端保持一致。 }
  bx0 := IX1 - 6 - CS;
  by0 := IY0 - TH + (TH - CS) div 2;
  bx1 := bx0 + CS;
  by1 := by0 + CS;
  if AWI.CloseBtnHover then
  begin
    CDOhosFillImageRect32(ABase.Image, Rect(bx0, by0, bx1, by1),
      RGBToColor(232, 17, 35));
    CDFBtnGlyph := RGBToColor(255, 255, 255);
  end;
  Sz2 := 10;
  GX := bx0 + (CS - Sz2) div 2;
  GY := by0 + (CS - Sz2) div 2;
  for I := 0 to Sz2 - 1 do
  begin
    CDOhosFillImageRect32(ABase.Image, Rect(GX + I, GY + I, GX + I + 1, GY + I + 1),
      CDFBtnGlyph);
    CDOhosFillImageRect32(ABase.Image, Rect(GX + Sz2 - 1 - I, GY + I,
      GX + Sz2 - I, GY + I + 1), CDFBtnGlyph);
  end;

  { 3) 标题文字。字体与颜色走菜单条同一套（CDMenuStripFont / SetTextColor），
      画进主窗体缓冲，坐标就是 surface 坐标（org 已复位为 0,0）。 }
  Cap := AWI.CaptionCache;
  if Cap <> '' then
  begin
    DC := HDC(C);
    if CDMenuStripFont(AWI) <> 0 then
      CDWidgetset.SelectObject(DC, CDMenuStripFont(AWI));
    CDWidgetset.SetTextColor(DC, TColorRef(CDTitleText));
    Sz.cx := 0;
    Sz.cy := 0;
    CDWidgetset.GetTextExtentPoint(DC, PChar(Cap), Length(Cap), Sz);
    { 标题过长时按可用宽度截断（关闭按钮左侧留 8px）。 }
    while (Cap <> '') and (Sz.cx > IX1 - IX0 - 6 - CS - 8 - 16) do
    begin
      Delete(Cap, Length(Cap), 1);
      Sz.cx := 0;
      Sz.cy := 0;
      CDWidgetset.GetTextExtentPoint(DC, PChar(Cap), Length(Cap), Sz);
    end;
    if Cap <> '' then
      CDWidgetset.ExtTextOut(DC, IX0 + 8, IY0 - TH + (TH - Sz.cy) div 2, 0, nil,
        PChar(Cap), Length(Cap), nil);
  end;
end;

procedure CDDrawMenuBar(ACDForm: TCDForm; ACanvas: TLazCanvas);
var
  M: TMainMenu;
  I, N, Y: Integer;
  Cap: string;
  Sz: TSize;
  lDC: HDC;
  R: TRect;
  lPal: TCDColorPalette;
  lBack, lLine, lHot, lText: TColor;
begin
  if (ACDForm = nil) or (ACanvas = nil) or (ACanvas.Image = nil) then Exit;
  if ACDForm.MenuHeight <= 0 then Exit;

  { The strip and its captions must follow the active palette. Fixed
    light-theme literals left the menu bar white after a runtime switch. }
  lPal := GetDefaultDrawer().FallbackPalette;
  lBack := ColorToRGB(lPal.MenuBar);
  lLine := ColorToRGB(lPal.BtnShadow);
  lHot := ColorToRGB(lPal.MenuHighlight);
  lText := ColorToRGB(lPal.MenuText);

  { The strip belongs to the window, not to any control: draw it in absolute
    image coordinates, with no origin and no clipping left over from the last
    child that was painted.

    Order matters: TLazCanvas.WindowOrg is stored as an *absolute* point with
    BaseWindowOrg already summed in, and SetWindowOrg recomputes it from the
    current BaseWindowOrg. Clearing WindowOrg and then BaseWindowOrg therefore
    leaves the old vertical origin in place - which is why the strip came out
    one strip-height too low. Base first, then WindowOrg. }
  ACanvas.Clipping := False;
  ACanvas.BaseWindowOrg := Point(0, 0);
  ACanvas.WindowOrg := Point(0, 0);

  ACanvas.Brush.FPColor := CDColorToFP(lBack);
  ACanvas.FillRect(0, 0, ACanvas.Image.Width, ACDForm.MenuHeight);
  ACanvas.Brush.FPColor := CDColorToFP(lLine);
  ACanvas.FillRect(0, ACDForm.MenuHeight - 1, ACanvas.Image.Width, ACDForm.MenuHeight);

  M := ACDForm.LCLForm.Menu;
  if M = nil then Exit;

  lDC := HDC(ACanvas);
  if CDMenuStripFont(ACDForm) <> 0 then
    CDWidgetset.SelectObject(lDC, CDMenuStripFont(ACDForm));
  { LCL's own canvas sets the text colour before every draw; this manual path
    has to do it too, otherwise the caption keeps whatever colour the last
    control selected (white, typically). }
  CDWidgetset.SetTextColor(lDC, TColorRef(lText));

  N := -1;
  for I := 0 to M.Items.Count - 1 do
  begin
    if not M.Items[I].Visible then Continue;
    Inc(N);
    if N > High(ACDForm.MenuRects) then Break;
    R := ACDForm.MenuRects[N];
    if N = ACDForm.MenuHoverIndex then
    begin
      ACanvas.Brush.FPColor := CDColorToFP(lHot);
      ACanvas.FillRect(R.Left + 1, 1, R.Right - 1, ACDForm.MenuHeight - 1);
    end;
    Cap := RemoveAccelChars(M.Items[I].Caption);
    if Cap = '' then Continue;
    Sz.cx := 0;
    Sz.cy := 0;
    CDWidgetset.GetTextExtentPoint(lDC, PChar(Cap), Length(Cap), Sz);
    Y := (ACDForm.MenuHeight - Sz.cy) div 2;
    CDWidgetset.ExtTextOut(lDC, R.Left + 11, Y, 0, nil,
      PChar(Cap), Length(Cap), nil);
  end;
end;

function CDMenuBarItemAt(ACDForm: TCDForm; X, Y: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  if (ACDForm = nil) or (ACDForm.MenuHeight <= 0) then Exit;
  if (Y < 0) or (Y >= ACDForm.MenuHeight) then Exit;
  for I := 0 to High(ACDForm.MenuRects) do
    if (X >= ACDForm.MenuRects[I].Left) and (X < ACDForm.MenuRects[I].Right) then
      Exit(I);
end;

function CDMenuBarMouseMove(ACDForm: TCDForm; X, Y: Integer): Boolean;
var
  lIdx: Integer;
begin
  Result := False;
  if (ACDForm = nil) or (ACDForm.MenuHeight <= 0) then Exit;
  if (Y < 0) or (Y >= ACDForm.MenuHeight) then Exit;
  Result := True;
  lIdx := CDMenuBarItemAt(ACDForm, X, Y);
  if lIdx <> ACDForm.MenuHoverIndex then
  begin
    ACDForm.MenuHoverIndex := lIdx;
    if ACDForm.LCLForm <> nil then
      ACDForm.LCLForm.Invalidate;
  end;
end;

procedure TCDForm.MenuItemForwardClick(Sender: TObject);
var
  lOriginal: TMenuItem;
begin
  { The drop-down entries are copies: they carry the address of the TMenuItem
    they stand for in Tag, and clicking a copy must run the original action
    (the copy has no owner that knows about OnClick / actions). }
  if not (Sender is TMenuItem) then Exit;
  lOriginal := TMenuItem(TMenuItem(Sender).Tag);
  if lOriginal <> nil then
    lOriginal.Click;
end;

procedure CDShowMenuDropDown(ACDForm: TCDForm; AItem: TMenuItem; AX, AY: Integer);
var
  I: Integer;
  lSub, lCopy: TMenuItem;
  lPopup: TPopupMenu;
begin
  lPopup := TPopupMenu(ACDForm.MenuPopup);
  if lPopup = nil then
  begin
    lPopup := TPopupMenu.Create(nil);
    ACDForm.MenuPopup := lPopup;
  end;
  lPopup.Items.Clear;
  for I := 0 to AItem.Count - 1 do
  begin
    lSub := AItem.Items[I];
    if (not lSub.Visible) or (lSub.Caption = '-') then Continue;
    lCopy := TMenuItem.Create(lPopup);
    lCopy.Caption := lSub.Caption;
    lCopy.Enabled := lSub.Enabled;
    lCopy.Checked := lSub.Checked;
    lCopy.ShortCut := lSub.ShortCut;
    lCopy.Tag := PtrInt(lSub);
    lCopy.OnClick := @ACDForm.MenuItemForwardClick;
    lPopup.Items.Add(lCopy);
  end;
  if lPopup.Items.Count = 0 then Exit;
  ACDForm.MenuPopupFor := AItem;
  lPopup.PopUp(AX, AY);
end;

{ Open the drop-down of the AIndex-th visible top-level entry.  Returns False
  when that entry has no sub-items (nothing was shown). }
function CDMenuBarOpenEntry(ACDForm: TCDForm; AIndex: Integer): Boolean;
var
  I, N: Integer;
  lItem: TMenuItem;
begin
  Result := False;
  if (ACDForm = nil) or (ACDForm.LCLForm = nil) or (ACDForm.LCLForm.Menu = nil)
    or (AIndex < 0) or (AIndex > High(ACDForm.MenuRects)) then Exit;
  lItem := nil;
  N := -1;
  for I := 0 to ACDForm.LCLForm.Menu.Items.Count - 1 do
  begin
    if not ACDForm.LCLForm.Menu.Items[I].Visible then Continue;
    Inc(N);
    if N = AIndex then
    begin
      lItem := ACDForm.LCLForm.Menu.Items[I];
      Break;
    end;
  end;
  if (lItem = nil) or (not lItem.Enabled) or (lItem.Count = 0) then Exit;
  CDShowMenuDropDown(ACDForm, lItem, ACDForm.MenuRects[AIndex].Left,
    ACDForm.MenuHeight);
  Result := True;
end;

function CDMenuBarMouseDown(ACDForm: TCDForm; X, Y: Integer): Boolean;
var
  lIdx: Integer;
begin
  Result := False;
  if (ACDForm = nil) or (ACDForm.MenuHeight <= 0) then Exit;
  if (Y < 0) or (Y >= ACDForm.MenuHeight) then Exit;
  { A press in the strip is never a client click, even on empty space. }
  Result := True;
  lIdx := CDMenuBarItemAt(ACDForm, X, Y);
  if (lIdx >= 0) and (ACDForm.MenuHoverIndex <> lIdx) then
  begin
    ACDForm.MenuHoverIndex := lIdx;
    if ACDForm.LCLForm <> nil then
      ACDForm.LCLForm.Invalidate;
  end;
end;

function CDMenuBarMouseUp(ACDForm: TCDForm; X, Y: Integer): Boolean;
var
  lIdx: Integer;
begin
  Result := False;
  if (ACDForm = nil) or (ACDForm.MenuHeight <= 0) then Exit;
  if (Y < 0) or (Y >= ACDForm.MenuHeight) then Exit;
  Result := True;
  { Open on the release. Opening on the press was tried and reverted: the
    drop-down was created while the LCL was still inside the press, its item
    labels were never painted, and the entry list came out blank. }
  lIdx := CDMenuBarItemAt(ACDForm, X, Y);
  if lIdx < 0 then Exit;
  CDMenuBarOpenEntry(ACDForm, lIdx);
end;

function DateTimeToMilliseconds(aDateTime: TDateTime): Int64;
var
  TimeStamp: TTimeStamp;
begin
  {Call DateTimeToTimeStamp to convert DateTime to TimeStamp:}
  TimeStamp:= DateTimeToTimeStamp (aDateTime);
  {Multiply and add to complete the conversion:}
  Result:= TimeStamp.Time;
end;

function IsValidDC(ADC: HDC): Boolean;
begin
  Result := ADC <> 0;
end;

function IsValidGDIObject(AGDIObj: HGDIOBJ): Boolean;
begin
  Result := AGDIObj <> 0;
end;

function IsValidBitmap(ABitmap: HBITMAP): Boolean;
begin
  Result := ABitmap <> 0;
end;

function RemoveAccelChars(AStr: string): string;
begin
  // ToDo convert && to & and keep it
  Result := StringReplace(AStr, '&', '', [rfReplaceAll]);
end;

procedure InitTimersList;
begin
  if TimersList = nil then TimersList := TFPList.Create;
end;

procedure AddTimer(ATimer: TCDTimer);
begin
  InitTimersList();
  TimersList.Add(ATimer);
end;

function GetTimer(AIndex: Integer): TCDTimer;
begin
  InitTimersList();
  Result := TCDTimer(TimersList.Items[AIndex]);
end;

function GetTimerCount: Integer;
begin
  InitTimersList();
  Result := TimersList.Count;
end;

function GetSmallestTimerInterval: Integer;
var
  i: Integer;
  lTimer: TCDTimer;
begin
  Result := High(Integer);
  for i := 0 to GetTimerCount()-1 do
  begin
    lTimer := GetTimer(i);
    Result := Min(Result, lTimer.Interval);
  end;
  if Result = High(Integer) then Result := -1;
end;

procedure RemoveTimer(ATimer: TCDTimer);
begin
  InitTimersList();
  TimersList.Remove(ATimer);
end;

function FindTimerWithNativeHandle(ANativeHandle: PtrInt): TCDTimer;
var
  lTimer: TCDTimer;
  i: Integer;
begin
  Result := nil;
  InitTimersList();
  for i := 0 to TimersList.Count - 1 do
  begin
    lTimer := TCDTimer(TimersList.Items[i]);
    if lTimer.NativeHandle = ANativeHandle then
      Exit(lTimer);
  end;
end;

{$ifndef CD_UseNativeText}
procedure VerifyAndCleanUpFontDirectories(AFontDirectories: TStringList);
var
  i, j: Integer;
begin
  // Add path delimitiers to the end of all paths
  for i := 0 to AFontDirectories.Count -1 do
  begin
    AFontDirectories.Strings[i] := IncludeTrailingPathDelimiter(AFontDirectories.Strings[i]);
  end;

  // remove all duplicates
  i := 0;
  while i < AFontDirectories.Count do
  begin
    j := i+1;
    while j < AFontDirectories.Count do
    begin
      if AFontDirectories.Strings[i] = AFontDirectories.Strings[j] then
        AFontDirectories.Delete(j)
      else
        Inc(j);
    end;
    Inc(i);
  end;

  // Now remove all directories which don't exist
  i := 0;
  while i < AFontDirectories.Count do
  begin
    if not DirectoryExistsUTF8(AFontDirectories.Strings[i]) then
      AFontDirectories.Delete(i)
    else
      Inc(i);
  end;

  // Raise an exception if there are no font directories
  if AFontDirectories.Count = 0 then
    raise Exception.Create('[VerifyAndCleanUpFontDirectories] After cleaning up no font directories were found.');
end;

{------------------------------------------------------------------------------
 Procedure: BackendScanForTTF - Scope=local
 Params: APath - path for a font directory
         AFontTable - Font name to Font path Hashed List

 Scan a directory for ttf fonts and updates the FontTable
------------------------------------------------------------------------------}
procedure FontsScanForTTF(APath: string; var AFontTable: THashedStringList);
var
  Rslt: TSearchRec;
  AFace: TT_Face;
  ErrNum: TT_Error;
  SearchResult, J: Integer;
  FontPath: String;
  NameCount: Integer;
  NameString: Pchar;
  NameLen: Integer;
  Platform,Encoding,Language: Integer;
  NameID: Integer;
  AName: String;
{$ifdef CD_Debug_TTF}
  DebugList: TstringList;
{$endif}
begin
  SearchResult := FindFirstUTF8(APath+'*.ttf', faAnyFile, Rslt);
{$ifdef CD_Debug_TTF}
  DebugList:= TStringList.Create;
{$endif}
  while SearchResult = 0 do
  begin
    FontPath:= APath+Rslt.Name;

    {$ifdef CD_Debug_TTF}
      DebugLn(Format('[FontsScanForTTF] font=%s', [FontPath]));
    {$endif}

    // Work around for fonts which cause errors. See bug 21456
    if Rslt.Name = 'tunga.ttf' then
    begin
      SearchResult := FindNextUTF8(Rslt);
      Continue;
    end;

    ErrNum:= TT_Open_Face(FontPath, AFace);
    if ErrNum = TT_Err_Ok then
    begin
      NameCount:= TT_Get_Name_Count(AFace);
      for J:= 0 to NameCount-1 do
      begin
        ErrNum:= TT_Get_Name_ID(AFace, J, Platform, Encoding, Language, NameID);
        { -------------------------------------------------------------------
            NameID: 0= Copyright
                    1= Font Family (e.g. Arial, Times, Liberation )
                    2= Font Subfamily (e.g. Bold, Italic, Condensed)
                    3= Unique Font Identifier
                    4= Full Name - Human readable - the one used by the IDE
        -----------------------------------------------------------------------}
        {$ifdef CD_Debug_TTF}
        if ErrNum = TT_Err_Ok then
        begin
          ErrNum:= TT_Get_Name_String(AFace,J,NameString,NameLen);
          AName:= NameString;
          if NameString <> '' then //DBG
          begin
            SetLength(AName,NameLen);
            DebugList.Add('ID='+IntToStr(NameID)+' Path='+FontPath+' Name='+AName);
          end
          else DebugList.Add('ID='+IntToStr(NameID)+' Path='+FontPath+' Name=<Empty String>');
        end;
        {$endif}
        if (ErrNum = TT_Err_Ok) and (NameID = 4) then begin
          ErrNum:= TT_Get_Name_String(AFace,J,NameString,NameLen);
          AName:= NameString;
          // Skip empty entries
          if NameString <> '' then begin
            SetLength(AName,NameLen);
            AFontTable.Add(AName+'='+FontPath);
          end;
        end;
      end;
    end;
    {$ifdef CD_Debug_TTF}
    DebugList.Add('------');
    {$endif}
    ErrNum:= TT_Close_Face(AFace);
    SearchResult := FindNextUTF8(Rslt);
  end;
  FindCloseUTF8(Rslt);
{$ifdef CD_Debug_TTF}
  AName:= ExtractFileDir(Apath);
  AName:= ExtractFileName(AName) + '.txt';
  DebugList.SaveToFile({$ifdef UNIX}'/tmp/'+{$endif}{$ifdef Windows}'C:\'+{$endif}AName);
  DebugList.Free;
{$endif}
end;

{------------------------------------------------------------------------------
 Procedure: BackendScanDir - Scope=Local
 Params: APath - path for a font directory
         AFontPaths - Font path List

 Recursively scans font directories to find the ones populated only
by fonts
------------------------------------------------------------------------------}
procedure FontsScanDir(APath: string; var AFontPaths: TStringList; var AFontList: THashedStringList);
var
  NextPath: string;
  Rslt: TSearchRec;
  I: Integer;
  DirFound,DirEmpty: Boolean;
  TmpList: THashedStringList;
begin
  DirFound:= False;
  DirEmpty:= True;
  I:= FindFirstUTF8(APath+'*',faAnyFile,Rslt);
  while I >= 0 do begin
    if (Rslt.Name <> '.') and (Rslt.Name <> '..') then
    begin
      DirEmpty:= False;
      if (Rslt.Attr and faDirectory) <> 0 then
      begin
        NextPath:= APath + Rslt.Name + PathDelim;
        DirFound:= true;
        FontsScanDir(NextPath,AFontPaths,AFontList);
      end;
    end;
    I:= FindNextUTF8(Rslt);
  end;
  FindCloseUTF8(Rslt);
  if (not DirFound) and (not DirEmpty) then
    AFontPaths.Add(APath);
end;

{$endif}

{ TCDWinControl }

procedure TCDWinControl.UpdateImageAndCanvas;
begin
  UpdateControlLazImageAndCanvas(ControlImage, ControlCanvas,
    WinControl.Width, WinControl.Height, {$ifdef CD_Support_Alpha_Controls}clfARGB32{$else}CDWidgetset.ScreenFormat{$endif});
end;

function TCDWinControl.IsControlBackgroundVisible: Boolean;
begin
  FWinControl := WinControl;
  Result:=inherited IsControlBackgroundVisible;
end;

function TCDWinControl.GetWinControl: TWinControl;
begin
  Result := WinControl;
end;

{ TCDBitmap }

destructor TCDBitmap.Destroy;
begin
  if Image <> nil then Image.Free;
  inherited Destroy;
end;

{ TCDBaseControl }

function TCDBaseControl.GetProps(AnIndex: String): pointer;
var
  i: Integer;
begin
  i:=Fprops.IndexOf(AnIndex);
  if i>=0 then
  begin
    result:=Fprops.Objects[i];
    exit;
  end;
  result := nil;
end;

function TCDBaseControl.GetWinControl: TWinControl;
begin
  Result := FWinControl;
end;

procedure TCDBaseControl.SetProps(AnIndex: String; AValue: pointer);
var
  i: Integer;
begin
  i := Fprops.IndexOf(AnIndex);
  if i < 0 then
    i := FProps.Add(AnIndex);
  Fprops.Objects[i] := TObject(AValue);
end;

constructor TCDBaseControl.Create;
begin
  inherited Create;
  FProps := TStringList.Create;
  //FProps.CaseSensitive:=false; commented as in the qt widgetset
  FProps.Sorted:=true;
  IncInvalidateCount(); // Always starts needing an invalidate

  Children := TFPList.Create;
end;

{ TCDScrollBars }

constructor TCDScrollBars.Create(AOwner: TWinControl);
begin
  inherited Create;
  FOwner := AOwner;
  FHParams.cbSize := SizeOf(FHParams);
  FVParams.cbSize := SizeOf(FVParams);
  FHParams.fMask := SIF_RANGE or SIF_PAGE or SIF_POS;
  FVParams.fMask := SIF_RANGE or SIF_PAGE or SIF_POS;
end;

destructor TCDScrollBars.Destroy;
begin
  { Bars are LCL children of FOwner; freed by the owner's
    destruction. Clear these references here. }
  FHSB := nil;
  FVSB := nil;
  inherited Destroy;
end;

function TCDScrollBars.CreateBar(Kind: TScrollBarKind): TScrollBar;
var
  Bar: TScrollBar;
  lSavedScale: Double;
begin
  Bar := TScrollBar.Create(FOwner);
  Bar.Visible := False;        { keep hidden until caller enables -- avoids
                                 a zero-sized control entering the form's
                                 paint pipeline before AlignControls runs }
  Bar.Kind := Kind;
  { 厚度按宿主控件的字体密度换算。LCL 给 TScrollBar 的默认尺寸是 96dpi 的
    17px；真机 1.5 密度下只有 17 像素宽，既难点中，和旁边 48dp 的控件也不成
    比例。CDScale 读的是全局 CDUIScale，这里临时按宿主的字体算一次再还原。 }
  lSavedScale := CDUIScale;
  try
    CDUIScale := CDUIScaleForFont(FOwner.Font);
    if Kind = sbHorizontal then
      Bar.Height := CDScale(16)
    else
      Bar.Width := CDScale(16);
  finally
    CDUIScale := lSavedScale;
  end;
  if Kind = sbHorizontal then
    Bar.OnScroll := @HSBScroll
  else
    Bar.OnScroll := @VSBScroll;
  { 不用 Align：LCL 的对齐按宿主的 ClientRect 算，而 TVirtualTreeView 的
    GetClientRect 已经把表头高度减掉了（表头画在自己的画布里），alRight 的
    竖条就会比控件矮一整条表头，底部露出白块。这里一律 alNone，尺寸交给
    Relayout 按 Width/Height 直接摆 —— 竖条通高、横条贴底。 }
  Bar.Align := alNone;
  Bar.Parent := FOwner;          { handle is allocated here; ApplyParams
                                   then has the inner TCDIntfScrollBar to
                                   push SmallChange/LargeChange into. }
  if Kind = sbHorizontal then ApplyParams(Bar, FHParams)
                         else ApplyParams(Bar, FVParams);
  Relayout;
  Result := Bar;
end;

procedure TCDScrollBars.Relayout;
{ 把两条滚动条摆到宿主控件边上：竖条通高、横条通宽（永远和控件一样长，不会
  再出现"底部缺一截"）。

   位置分两种宿主：
   * TCustomGrid（含 TDBGrid/TStringGrid）：它的绘制区自己已经按
     SM_CXVSCROLL 扣掉了滚动条厚度，条要摆在控件内侧（Width-条宽），正好
     落在它让出的那条空当里。
   * 其它（TScrollBox / TVirtualStringTree 等）：也摆在控件内侧边缘。

     曾经为了"不盖住最右一列"把条摆到控件右外侧（x = Width）。那是按原生
     后端（滚动条占用非客户区，客户区会被 OS 让出来）的思路写的，在
     customdrawn 上根本不成立：LCL 的 TWinControl.PaintControls 只画落在
     父控件 ClientRect 里的子控件，摆在 Width..Width+16 的条永远画不出来
     （实测 TScrollBox 与 VTV 都没有滚动条，TCDScrollBars 却确实建好了
     子控件）。改成压在客户区内侧边缘 —— 现代触摸界面本来就是覆盖式滚动条，
     盖住十几 dp 的内容比"完全看不见滚动条"好得多。滚动时这两条由
     TCDWSWinControl.ScrollBy 的 FindScrollBars 过滤掉，不会跟着内容跑。

  为什么不用 Align：LCL 的对齐按宿主的 ClientRect 算，而 TVirtualTreeView
  的 GetClientRect 已经把表头高度减掉了（表头画在自己的画布里），alRight
  的竖条就会比控件矮一整条表头，底部露出一块白。这里按 Width/Height 摆。 }
var
  VW, HH, InW, InH: Integer;
begin
  if FOwner = nil then Exit;

  if FOwner is TCustomGrid then
  begin
    if FVSB <> nil then InW := FVSB.Width else InW := 0;
    if FHSB <> nil then InH := FHSB.Height else InH := 0;
  end
  else
  begin
    InW := 0;
    InH := 0;
  end;

  VW := 0;
  if FVSB <> nil then
  begin
    VW := FVSB.Width;
    if FOwner is TCustomGrid then
      FVSB.SetBounds(FOwner.Width - InW, 0, VW, FOwner.Height)
    else
      { 非 grid 宿主：压在客户区右内侧。以前摆在 FOwner.Width（外侧），
        但 LCL 的 PaintControls 只画落在父 ClientRect 里的子控件，外侧的条
        永远画不出来 —— TScrollBox / VTV 一直没有滚动条就是这个原因。 }
      FVSB.SetBounds(Max(0, FOwner.Width - VW), 0, VW, FOwner.Height);
  end;
  if FHSB <> nil then
  begin
    HH := FHSB.Height;
    if FVSB = nil then VW := 0;
    { TCustomGrid 的绘制区已经按 SM_CXVSCROLL 扣掉了竖条厚度，InW 就是竖条
      宽度（竖条摆在 Width-InW），横条必须一路通到竖条左缘 Width-InW。
      原来这里又减了一次 VW（对 grid 等于 InW），横条右端少一个条宽，
      在右下角留下空白方块（横条右箭头与竖条下箭头之间）。
      非 grid 宿主的竖条也压在内侧，横条同样要让出 VW。 }
    if FOwner is TCustomGrid then
      FHSB.SetBounds(0, FOwner.Height - InH,
        Max(0, FOwner.Width - InW), HH)
    else
      FHSB.SetBounds(0, Max(0, FOwner.Height - HH),
        Max(0, FOwner.Width - VW), HH);
  end;
end;

procedure TCDScrollBars.ApplyParams(Bar: TScrollBar; const Info: TScrollInfo);
var
  PageSz, SmallC, LargeC: Integer;
  Inner: TCDScrollBar;
begin
  if Bar = nil then Exit;
  if (Info.fMask and SIF_RANGE) <> 0 then
  begin
    Bar.Min := Info.nMin;
    Bar.Max := Info.nMax;
  end;
  if (Info.fMask and SIF_PAGE) <> 0 then
  begin
    PageSz := Integer(Info.nPage);
    if PageSz < 1 then PageSz := 1;
    Bar.PageSize := PageSz;
    { TCustomGrid (and other clients that don't manage SmallChange /
      LargeChange explicitly) need a useful trough-click step. Native
      backends get this from the OS scrollbar; here we derive
      sensible values from the page size. The actual scroll amounts
      are determined by the host's WMVScroll handler from the SB_*
      code (TCDIntfScrollBar.HandleChangeByUser dispatches LINEUP /
      PAGEUP / etc); FLargeChange has to be distinct from the
      thumb-drag deltas so detection works. }
    LargeC := PageSz;
    SmallC := PageSz div 10;
    if SmallC < 1 then SmallC := 1;
    Bar.LargeChange := LargeC;
    Bar.SmallChange := SmallC;
  end;
  if (Info.fMask and SIF_POS) <> 0 then
    Bar.Position := Info.nPos;
  { Mirror to the inner customdrawn drawer. TCDWSScrollBar.SetParams is
    a no-op stub, so the LCL setters above don't reach the drawer; we
    have to walk to it ourselves. Without this the thumb visualisation
    and the trough hit-test ignore the host's range. }
  if Bar.HandleAllocated then
  begin
    Inner := TCDScrollBar(TCDWinControl(Bar.Handle).CDControl);
    if Inner <> nil then
    begin
      if (Info.fMask and SIF_RANGE) <> 0 then
      begin
        Inner.Min := Bar.Min;
        Inner.Max := Bar.Max;
      end;
      if (Info.fMask and SIF_PAGE) <> 0 then
      begin
        Inner.PageSize := Bar.PageSize;
        Inner.SetIncrements(Bar.SmallChange, Bar.LargeChange);
      end;
      if (Info.fMask and SIF_POS) <> 0 then
        Inner.Position := Bar.Position;
    end;
  end;
end;

function TCDScrollBars.GetBar(SBStyle: Integer): TScrollBar;
begin
  case SBStyle of
    SB_HORZ: Result := FHSB;
    SB_VERT: Result := FVSB;
  else
    Result := nil;
  end;
end;

procedure TCDScrollBars.StoreParams(SBStyle: Integer; const Info: TScrollInfo);
  procedure MergeInto(var Dst: TScrollInfo; const Src: TScrollInfo);
  begin
    if (Src.fMask and SIF_RANGE) <> 0 then
    begin
      Dst.nMin := Src.nMin;
      Dst.nMax := Src.nMax;
      Dst.fMask := Dst.fMask or SIF_RANGE;
    end;
    if (Src.fMask and SIF_PAGE) <> 0 then
    begin
      Dst.nPage := Src.nPage;
      Dst.fMask := Dst.fMask or SIF_PAGE;
    end;
    if (Src.fMask and SIF_POS) <> 0 then
    begin
      Dst.nPos := Src.nPos;
      Dst.fMask := Dst.fMask or SIF_POS;
    end;
  end;
begin
  case SBStyle of
    SB_HORZ:
    begin
      MergeInto(FHParams, Info);
      if FHSB <> nil then ApplyParams(FHSB, Info);
    end;
    SB_VERT:
    begin
      MergeInto(FVParams, Info);
      if FVSB <> nil then ApplyParams(FVSB, Info);
    end;
  end;
  { 宿主尺寸变化时（网格/VST 在 WM_SIZE 里都会重发 SetScrollInfo）顺手
    重摆一次，滚动条始终贴着控件的宽高。 }
  Relayout;
end;

procedure TCDScrollBars.ReadParams(SBStyle: Integer; var Info: TScrollInfo);
var
  Bar: TScrollBar;
  Src: TScrollInfo;
begin
  Bar := GetBar(SBStyle);
  if Bar <> nil then
  begin
    if (Info.fMask and SIF_RANGE) <> 0 then
    begin
      Info.nMin := Bar.Min;
      Info.nMax := Bar.Max;
    end;
    if (Info.fMask and SIF_PAGE) <> 0 then
      Info.nPage := Bar.PageSize;
    if (Info.fMask and SIF_POS) <> 0 then
      Info.nPos := Bar.Position;
    if (Info.fMask and SIF_TRACKPOS) <> 0 then
      Info.nTrackPos := Bar.Position;
    Exit;
  end;
  case SBStyle of
    SB_HORZ: Src := FHParams;
    SB_VERT: Src := FVParams;
  else
    Exit;
  end;
  if (Info.fMask and SIF_RANGE) <> 0 then
  begin
    Info.nMin := Src.nMin;
    Info.nMax := Src.nMax;
  end;
  if (Info.fMask and SIF_PAGE) <> 0 then
    Info.nPage := Src.nPage;
  if (Info.fMask and SIF_POS) <> 0 then
    Info.nPos := Src.nPos;
end;

procedure TCDScrollBars.SetVisibility(SBStyle: Integer; bShow: Boolean);
  procedure ApplyOne(Style: Integer);
  var
    Existing: TScrollBar;
  begin
    Existing := GetBar(Style);
    if Existing = nil then
    begin
      if not bShow then Exit;  // hide-without-bar is a no-op
      if Style = SB_HORZ then FHSB := CreateBar(sbHorizontal)
      else FVSB := CreateBar(sbVertical);
      Existing := GetBar(Style);
    end;
    if Existing <> nil then Existing.Visible := bShow;
  end;
begin
  if SBStyle in [SB_HORZ, SB_BOTH] then ApplyOne(SB_HORZ);
  if SBStyle in [SB_VERT, SB_BOTH] then ApplyOne(SB_VERT);
  { 横条要让出竖条的位置，所以可见性一改就得重摆一次。 }
  Relayout;
end;

procedure TCDScrollBars.DispatchScroll(LMMsg: Cardinal; ABar: TScrollBar;
  ScrollCode: TScrollCode; ScrollPos: Integer);
var
  Msg: TLMScroll;
begin
  if FOwner = nil then Exit;
  FillChar(Msg, SizeOf(Msg), 0);
  Msg.Msg := LMMsg;
  Msg.ScrollCode := SmallInt(Ord(ScrollCode));
  Msg.SmallPos := SmallInt(ScrollPos);
  Msg.Pos := ScrollPos;
  if (ABar <> nil) and ABar.HandleAllocated then
    Msg.ScrollBar := ABar.Handle;
  FOwner.Dispatch(Msg);
end;

procedure TCDScrollBars.HSBScroll(Sender: TObject; ScrollCode: TScrollCode;
  var ScrollPos: Integer);
begin
  DispatchScroll(LM_HSCROLL, TScrollBar(Sender), ScrollCode, ScrollPos);
end;

procedure TCDScrollBars.VSBScroll(Sender: TObject; ScrollCode: TScrollCode;
  var ScrollPos: Integer);
begin
  DispatchScroll(LM_VSCROLL, TScrollBar(Sender), ScrollCode, ScrollPos);
end;

const
  CDScrollBarsKey = 'cdScrollBars';

function FindScrollBars(AHandle: HWND): TCDScrollBars;
var
  Base: TCDBaseControl;
begin
  Result := nil;
  if AHandle = 0 then Exit;
  Base := TCDBaseControl(AHandle);
  Result := TCDScrollBars(Base.Props[CDScrollBarsKey]);
end;

function IsHostScrollBarOf(AControl, AParent: TWinControl): Boolean;
{ True when AControl is one of the scrollbars TCDScrollBars hosts inside
  AParent's client area. Those bars are pinned to the client edges: they
  neither move with AParent's scroll offset nor count as content. }
var
  Bars: TCDScrollBars;
begin
  Result := False;
  if (AControl = nil) or (AParent = nil) then Exit;
  if not AParent.HandleAllocated then Exit;
  Bars := FindScrollBars(AParent.Handle);
  if Bars = nil then Exit;
  Result := (AControl = Bars.GetBar(SB_HORZ)) or (AControl = Bars.GetBar(SB_VERT));
end;

function GetOrCreateScrollBars(AHandle: HWND): TCDScrollBars;
var
  Base: TCDBaseControl;
  WC: TWinControl;
begin
  Result := nil;
  if AHandle = 0 then Exit;
  Base := TCDBaseControl(AHandle);
  Result := TCDScrollBars(Base.Props[CDScrollBarsKey]);
  if Result <> nil then Exit;

  WC := Base.GetWinControl;
  if WC = nil then Exit;

  Result := TCDScrollBars.Create(WC);
  Base.Props[CDScrollBarsKey] := Result;
end;

destructor TCDBaseControl.Destroy;
begin
  FProps.Free;
  Children.Free;

  // Free the Canvas and Image if required
  // Dont free for the Form because elsewhere this is taken care of
  if ControlCanvas <> nil then ControlCanvas.Free;
  if ControlImage <> nil then ControlImage.Free;

  inherited Destroy;
end;

procedure TCDBaseControl.IncInvalidateCount;
begin
  Inc(InvalidateCount);
end;

function TCDBaseControl.AdjustCoordinatesForScrolling(AX, AY: Integer): TPoint;
begin
  DebugLn(Format('AX=%d AY=%d ScrollX=%d ScrollY=%d', [AX, AY, ScrollX, ScrollY]));
  Result := Point(AX + ScrollX, AY + ScrollY);
end;

procedure TCDBaseControl.UpdateImageAndCanvas;
begin

end;

// This is utilized for optimizing the painting. If we figure out that there is
// nothing visible from a control, just give up drawing it completely
//
// What usually happens is that child controls might completely cover their
// parent controls
//
// We should watch out for alpha-blending, however
function TCDBaseControl.IsControlBackgroundVisible: Boolean;
var
  i: Integer;
  lChild: TControl;
  lWinChild: TWinControl;
begin
  Result := True;
  if FWinControl = nil then Exit;
  for i := 0 to FWinControl.ControlCount-1 do
  begin
    lChild := FWinControl.Controls[i];
    if not (lChild is TWinControl) then Continue;
    lWinChild := TWinControl(lChild);

    // Ignore invisible controls
    if not lWinChild.Visible then Continue;

    // ToDo: Ignore alpha blended controls

    // Basic case: alClient, but watch out for borders!!!
    if (lWinChild.Align = alClient) and
      (lWinChild.BorderSpacing.Around = 0) and
      (lWinChild.BorderSpacing.Bottom = 0) and
      (lWinChild.BorderSpacing.Left = 0) and
      (lWinChild.BorderSpacing.Right = 0) and
      (lWinChild.BorderSpacing.Top = 0) then Exit(False);

    // Another case: coordinates match
    if (lWinChild.Left = 0) and (lWinChild.Top = 0) and
       (lWinChild.Width = FWinControl.Width) and (lWinChild.Height = FWinControl.Height) then
       Exit(False);
  end;
end;

{ TCDForm }

constructor TCDForm.Create;
begin
  inherited Create;
  InvalidateCount := 1;
  MenuHeight := 0;
  MenuHoverIndex := -1;
end;

destructor TCDForm.Destroy;
begin
  if MenuPopup <> nil then
    MenuPopup.Free;
  MenuPopup := nil;
  if MenuFont <> nil then
    TFont(MenuFont).Free;
  MenuFont := nil;
  inherited Destroy;
end;

function TCDForm.GetFocusedControl: TWinControl;
begin
  if FocusedIntfControl <> nil then Result := FocusedIntfControl
  else if FocusedControl <> nil then Result := FocusedControl
  else Result := LCLForm;
end;

function TCDForm.GetFormVirtualHeight(AScreenHeight: Integer): Integer;
var
  i, lControlRequiredHeight: Integer;
  lControl: TControl;
begin
  Result := AScreenHeight;
  for i := 0 to LCLForm.ControlCount-1 do
  begin
    lControl := LCLForm.Controls[i];
    lControlRequiredHeight := lControl.Top + lControl.Height;
    Result := Max(lControlRequiredHeight, Result);
  end;
end;

procedure TCDForm.SanityCheckScrollPos;
begin
  ScrollY := Max(ScrollY, 0);
  ScrollY := Min(ScrollY, GetFormVirtualHeight(Image.Height) - Image.Height);
end;

procedure TCDForm.UpdateImageAndCanvas;
begin
  UpdateControlLazImageAndCanvas(ControlImage, ControlCanvas,
    LCLForm.ClientWIdth, LCLForm.ClientHeight, clfARGB32);
end;

function TCDForm.IsControlBackgroundVisible: Boolean;
begin
  FWinControl := LCLForm;
  Result:=inherited IsControlBackgroundVisible;
end;

function TCDForm.GetWinControl: TWinControl;
begin
  Result := LCLForm;
end;

initialization
  { Palette/style switches report back here from customdrawn_common. }
  CDForceRepaintProc := @CDOHOSForceRepaint;

end.

