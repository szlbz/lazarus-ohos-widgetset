{
  LCL OHOS Widgetset
  Author: 秋风(QQ:315795176)
  HarmonyOS-only LCL widgetset derived from Lazarus CustomDrawn.
  Android / Cocoa / Win32 / X11 platform code has been removed.
}
{ Local modifications by Qiufeng, Wayland Widgetset Maintainer (QQ: 315795176),
  2026-12-01. Upstream original copyright stays with its respective authors.
  See docs/04-Source-Provenance-and-Acknowledgment.md. }
unit CustomDrawn_Common;

{$mode objfpc}{$H+}

interface

uses
  // RTL / FCL
  Classes, SysUtils, Types, Math, fpcanvas, fpimage,
  // LazUtils
  lazutf8,
  // LCL -> Use only TForm, TWinControl, TCanvas and TLazIntfImage
  Graphics, Controls, LCLType, LCLProc,
  // Others only for types
  StdCtrls, ComCtrls, Forms,
  //
  customdrawndrawers, ExtCtrls
;

{ 由控件字体推出缩放系数：以系统默认 UI 字体高度为 1 倍基准。 }
function CDUIScaleForFont(AFont: TFont): Double;

type

  { TCDDrawerCommon }

  TCDDrawerCommon = class(TCDDrawer)
  public
    function  PalDefaultUsesNativePalette: Boolean; override;
    procedure LoadFallbackPaletteColors; override;
    // General
    function GetMeasures(AMeasureID: Integer): Integer; override;
    function GetMeasuresEx(ADest: TCanvas; AMeasureID: Integer;
      AState: TCDControlState; AStateEx: TCDControlStateEx): Integer; override;
    procedure CalculatePreferredSize(ADest: TCanvas; AControlId: TCDControlID;
      AState: TCDControlState; AStateEx: TCDControlStateEx;
      var PreferredWidth, PreferredHeight: integer; WithThemeSpace, AAllowUseOfMeasuresEx: Boolean); override;
    function GetColor(AColorID: Integer): TColor; override;
    function GetClientArea(ADest: TCanvas; ASize: TSize; AControlId: TCDControlID;
      AState: TCDControlState; AStateEx: TCDControlStateEx): TRect; override;
    function DPIAdjustment(const AValue: Integer): Integer;
    // General drawing routines
    procedure DrawFocusRect(ADest: TFPCustomCanvas; ADestPos: TPoint; ASize: TSize); override;
    procedure DrawRaisedFrame(ADest: TCanvas; ADestPos: TPoint; ASize: TSize); override;
    procedure DrawFrame3D(ADest: TFPCustomCanvas; ADestPos: TPoint; ASize: TSize;
      const FrameWidth : integer; const Style : TBevelCut); override;
    procedure DrawSunkenFrame(ADest: TCanvas; ADestPos: TPoint; ASize: TSize); override;
    procedure DrawShallowSunkenFrame(ADest: TCanvas; ADestPos: TPoint; ASize: TSize); override;
    procedure DrawTickmark(ADest: TFPCustomCanvas; ADestPos: TPoint; AState: TCDControlState); override;
    procedure DrawSlider(ADest: TCanvas; ADestPos: TPoint; ASize: TSize; AState: TCDControlState); override;
    procedure DrawArrow(ADest: TCanvas; ADestPos: TPoint; ADirection: TCDControlState; ASize: Integer = 7); override;
    // Extra buttons drawing routines
    procedure DrawSmallCloseButton(ADest: TCanvas; ADestPos: TPoint); override;
    procedure DrawButtonWithArrow(ADest: TCanvas; ADestPos: TPoint; ASize: TSize; AState: TCDControlState); override;
    // TCDControl
    procedure DrawControl(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDControlStateEx); override;
    // ===================================
    // Standard Tab
    // ===================================
    // TCDButton
    procedure DrawButton(ADest: TFPCustomCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDButtonStateEx); override;
    // TCDEdit
    procedure DrawEditBackground(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDEditStateEx); override;
    procedure DrawEditFrame(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDEditStateEx); override;
    procedure DrawCaret(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDEditStateEx); override;
    procedure DrawEdit(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDEditStateEx); override;
    // TCDCheckBox
    procedure DrawCheckBoxSquare(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDControlStateEx); override;
    procedure DrawCheckBox(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDControlStateEx); override;
    // TCDRadioButton
    procedure DrawRadioButtonCircle(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDControlStateEx); override;
    procedure DrawRadioButton(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDControlStateEx); override;
    // TCDComboBox
    procedure DrawComboBox(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDEditStateEx); override;
    // TCDListBox
    procedure DrawListBox(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDListBoxStateEx); override;
    // TCDCheckListBox
    procedure DrawCheckListBox(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDCheckListBoxStateEx); override;
    // TCDScrollBar
    procedure DrawScrollBar(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDPositionedCStateEx); override;
    // TCDGroupBox
    procedure DrawGroupBox(ADest: TFPCustomCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDControlStateEx); override;
    // TCDPanel
    procedure DrawPanel(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDPanelStateEx); override;
    // ===================================
    // Additional Tab
    // ===================================
    procedure DrawStaticText(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDControlStateEx); override;
    // ===================================
    // Common Controls Tab
    // ===================================
    // TCDTrackBar
    procedure DrawTrackBar(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDPositionedCStateEx); override;
    // TCDProgressBar
    procedure DrawProgressBar(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDProgressBarStateEx); override;
    // TCDListView
    procedure DrawListView(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDListViewStateEx); override;
    procedure DrawReportListView(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDListViewStateEx); override;
    procedure DrawReportListViewItem(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      ACurItem: TCDListItems; AState: TCDControlState; AStateEx: TCDListViewStateEx); override;
    // TCDToolBar
    procedure DrawToolBar(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDToolBarStateEx); override;
    procedure DrawToolBarItem(ADest: TCanvas; ASize: TSize;
      ACurItem: TCDToolBarItem; AX, AY: Integer;
      AState: TCDControlState; AStateEx: TCDToolBarStateEx); override;
    // TCDCustomTabControl
    procedure DrawCTabControl(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDCTabControlStateEx); override;
    procedure DrawCTabControlFrame(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDCTabControlStateEx); override;
    procedure DrawTabSheet(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDCTabControlStateEx); override;
    procedure DrawTabs(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDCTabControlStateEx); override;
    procedure DrawTab(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDCTabControlStateEx); override;
    // TCDStatusBar
    procedure DrawStatusBar(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDStatusBarStateEx); override;
    // ===================================
    // Misc Tab
    // ===================================
    procedure DrawSpinEdit(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDSpinStateEx); override;
  end;

{ ---------------------------------------------------------------------------
  Runtime style / palette switching (all three CustomDrawn backends)

  TCDFlatPalette holds the eleven colours used by TCDDrawerFlat. SetCDFlatPalette
  applies one preset (or a caller-built palette), reloads every registered
  drawer's Palette+FallbackPalette and invalidates every top-level window so
  the change is visible without recreating controls. SetCDDefaultStyle does the
  same for a style switch. Both are safe to call from a button/menu handler.
  --------------------------------------------------------------------------- }
type
  TCDFlatPalette = record
    Accent, AccentHover, AccentPress: TColor;
    Face, FaceAlt, HeaderBg: TColor;
    Border, BorderStrong, Track: TColor;
    Text, TextDisabled: TColor;
  end;

  TCDFlatPaletteKind = (
    fpkLightBlue,   // current default
    fpkDark,        // dark surface, light text
    fpkWarmGray,    // warm neutral, muted accent
    fpkForest,      // green accent
    fkViolet,       // violet accent
    fpkAmber,       // amber accent
    fpkCustom       // caller-supplied palette
  );

{ Set by the backend at initialization. CustomDrawnProc cannot be used from
  this unit (it already uses it), so the palette switch reports back through
  this callback. }
type
  TCDForceRepaintProc = procedure;

var
  CDForceRepaintProc: TCDForceRepaintProc = nil;

procedure SetCDDefaultStyle(AStyle: TCDDrawStyle);
function GetCDDefaultStyle: TCDDrawStyle;
procedure SetCDFlatPalette(APalette: TCDFlatPaletteKind);
procedure SetCDFlatPaletteCustom(const APalette: TCDFlatPalette);
function GetCDFlatPaletteKind: TCDFlatPaletteKind;
function GetCDFlatPalette: TCDFlatPalette;
function CDFlatPaletteOf(AKind: TCDFlatPaletteKind): TCDFlatPalette;

implementation

{ Route drawer TextOut calls through the Wayland dual-font callback when it
  is installed. Non-Wayland widgetsets keep TFPCustomCanvas.TextOut. }
procedure CDTextOutSafe(ADest: TFPCustomCanvas; X, Y: Integer; const S: string);
begin
  if Assigned(CDWLTextOutProc) then
    CDWLTextOutProc(ADest, X, Y, S)
  else
    ADest.TextOut(X, Y, S);
end;

const
  { customdrawn paints every control itself and, on a pure Wayland client,
    there is no portable API which exposes the compositor's theme colours
    (the desktop theme is GTK CSS, not a window-manager setting). The
    palette is therefore spelled out here, and it mirrors the light theme
    the desktop actually uses -- GNOME/Adwaita, the Ubuntu default -- so
    the result looks native instead of the historical Windows 2000 beige.
    NB: TColor is $00BBGGRR, hence the byte order of the #RRGGBB comments. }

  // #FFFFFF
  WIN2000_FRAME_WHITE = clWhite;
  // #D4D4D4
  WIN2000_FRAME_LIGHT_GRAY = $00D4D4D4;
  // #BDBDBD
  WIN2000_FRAME_GRAY = $00BDBDBD;
  // #7A7A7A
  WIN2000_FRAME_DARK_GRAY = $007A7A7A;

  WIN2000_DISABLED_TEXT = WIN2000_FRAME_GRAY;

  // #3584E4 -- Adwaita selected_bg_color
  WIN2000_SELECTION_BACKGROUND = $00E48435;

  // #F2F2F2
  WIN2000_SCROLLBAR_BACKGROUND = $00F2F2F2;
  WIN2000_LIGHTGRAY_BACKGROUND = $00F2F2F2;

  // #3584E4
  WIN2000_PROGRESSBAR_BLUE = $00E48435;

  // #EBEBEB -- Adwaita button face
  WIN2000_BTNFACE = $00EBEBEB;

  // #F6F5F4 -- Adwaita window background, used for TForm
  WIN2000_FORM    = $00F6F5F4;

  { DrawRadioButtonCircle paints rows 0..10 of its measure cell. Using the
    painted extent (not the 15px cell) keeps the glyph's ink centre on the
    control centre line at any font size or DPI. }
  RADIO_CIRCLE_INK_HEIGHT = 11;

{ TCDDrawerCommon }

function TCDDrawerCommon.PalDefaultUsesNativePalette: Boolean;
begin
  {$ifdef MSWindows}
  Result := True;
  {$else}
  Result := False;
  {$endif}
end;

procedure TCDDrawerCommon.LoadFallbackPaletteColors;
begin
  { These are the colours the LCL resolves for clXxx, so every place which
    paints with a system colour follows them automatically. }
  Palette.ScrollBar := $00F2F2F2;              // #F2F2F2
  Palette.Background := $002E3436;             // #36342E, desktop backdrop
  Palette.ActiveCaption := $00EBEBEB;          // #EBEBEB
  Palette.InactiveCaption := $00F6F5F4;        // #F5F4F6
  Palette.Menu := $00FFFFFF;
  Palette.Window := clWhite;                   // inside of an edit, list, ...
  Palette.WindowFrame := $00BDBDBD;            // #BDBDBD
  Palette.MenuText := $0036342E;               // #2E3436, Adwaita text
  Palette.WindowText := $0036342E;
  Palette.CaptionText := $0036342E;
  Palette.ActiveBorder := $00BDBDBD;
  Palette.InactiveBorder := $00BDBDBD;
  Palette.AppWorkspace := $00DEDDDA;           // #DADDDE
  Palette.Highlight := $00E48435;              // #3584E4
  Palette.HighlightText := $00FFFFFF;
  Palette.BtnFace := WIN2000_BTNFACE;
  Palette.BtnShadow := $00BDBDBD;
  Palette.GrayText := $00929292;               // #929292, insensitive text
  Palette.BtnText := $0036342E;
  Palette.InactiveCaptionText := $00929292;
  Palette.BtnHighlight := $00FFFFFF;
  Palette.color3DDkShadow := $007A7A7A;
  Palette.color3DLight := $00FFFFFF;
  Palette.InfoText := $0036342E;
  Palette.InfoBk := $00F5F5F5;
    //
  Palette.HotLight := $00E48435;
  Palette.GradientActiveCaption := $00EBEBEB;
  Palette.GradientInactiveCaption := $00F6F5F4;
  Palette.MenuHighlight := $00E48435;
  Palette.MenuBar := $00F6F5F4;
  Palette.Form := WIN2000_FORM;
end;

function TCDDrawerCommon.GetMeasures(AMeasureID: Integer): Integer;
begin
  { 这里的数值都是 96dpi 下的设计像素。CDScale 把它们换算到当前 UI 缩放
    （见 CDUIScale），否则字按屏幕密度放大之后，复选框方块/单选圆圈/滚动条
    按钮还停在 15、17 像素，看起来就是"方块压在字上、小得点不中"。 }
  case AMeasureID of
  TCDEDIT_LEFT_TEXT_SPACING: Result := CDScale(6);
  TCDEDIT_RIGHT_TEXT_SPACING: Result := CDScale(3);
  TCDEDIT_TOP_TEXT_SPACING: Result := CDScale(3);
  TCDEDIT_BOTTOM_TEXT_SPACING: Result := CDScale(3);
  //
  TCDCHECKBOX_SQUARE_HALF_HEIGHT: Result := Floor(GetMeasures(TCDCHECKBOX_SQUARE_HEIGHT)/2);
  TCDCHECKBOX_SQUARE_HEIGHT: Result := CDScale(15);
  //
  TCDCOMBOBOX_DEFAULT_HEIGHT: Result := CDScale(21);
  //
  TCDRADIOBUTTON_CIRCLE_HEIGHT: Result := CDScale(15);
  //
  TCDSCROLLBAR_BUTTON_WIDTH: Result := CDScale(17);
  TCDSCROLLBAR_LEFT_SPACING: Result := CDScale(17);
  TCDSCROLLBAR_RIGHT_SPACING: Result := CDScale(17);
  TCDSCROLLBAR_LEFT_BUTTON_POS: Result := 0;
  TCDSCROLLBAR_RIGHT_BUTTON_POS: Result := -CDScale(17);
  //
  TCDTRACKBAR_LEFT_SPACING: Result := CDScale(9);
  TCDTRACKBAR_RIGHT_SPACING: Result := CDScale(9);
  TCDTRACKBAR_TOP_SPACING: Result := CDScale(5);
  TCDTRACKBAR_FRAME_HEIGHT: Result := CDScale(17);
  //
  TCDLISTVIEW_COLUMN_LEFT_SPACING:  Result := CDScale(10);
  TCDLISTVIEW_COLUMN_RIGHT_SPACING: Result := CDScale(10);
  TCDLISTVIEW_COLUMN_TEXT_LEFT_SPACING:  Result := CDScale(5);
  TCDLISTVIEW_LINE_TOP_SPACING: Result := CDScale(3);
  TCDLISTVIEW_LINE_BOTTOM_SPACING: Result := CDScale(3);
  //
  TCDTOOLBAR_ITEM_SPACING: Result := CDScale(2);
  TCDTOOLBAR_ITEM_ARROW_WIDTH: Result := CDScale(7);
  TCDTOOLBAR_ITEM_BUTTON_DEFAULT_WIDTH: Result := CDScale(23);
  TCDTOOLBAR_ITEM_ARROW_RESERVED_WIDTH: Result := CDScale(12);
  TCDTOOLBAR_ITEM_SEPARATOR_DEFAULT_WIDTH: Result := CDScale(8);
  TCDTOOLBAR_DEFAULT_HEIGHT: Result := CDScale(26);
  //
  TCDCTABCONTROL_CLOSE_TAB_BUTTON_WIDTH: Result := CDScale(10);
  TCDCTABCONTROL_CLOSE_TAB_BUTTON_EXTRA_SPACING: Result := CDScale(10);
  else
    Result := 0;
  end;
end;

function TCDDrawerCommon.GetMeasuresEx(ADest: TCanvas; AMeasureID: Integer;
  AState: TCDControlState; AStateEx: TCDControlStateEx): Integer;
const
  TCDTabControl_Common_TabCaptionExtraWidth = 20;
var
  ATabsStateEx: TCDCTabControlStateEx absolute AStateEx;
  lCaption: String;
  lTabWidth, i, t: Integer;
  IsPainting: Boolean = False;
begin
  ADest.Font.Assign(AStateEx.Font);

  case AMeasureID of
  TCDCONTROL_CAPTION_WIDTH:  Result := ADest.TextWidth(AStateEx.Caption);
  TCDCONTROL_CAPTION_HEIGHT: Result := ADest.TextHeight(cddTestStr);
  TCDCTABCONTROL_TAB_HEIGHT:
  begin
    Result := ADest.TextHeight(cddTestStr)+CDScale(10);
    { 第一次绘制发生在字体落地之前（AStateEx.Font.Height 还是 0，TextHeight
      只量到 2），条高算出 12。这一帧是整窗重绘，标签按 12 画进控件缓存，
      等字体落地后按 26 重画时，LCL 给的脏矩形常常只覆盖条的一部分，屏幕上
      就留着半截标签："Page 1" 的文字被水平切断、焦点虚线框没有底边。
      与 TCDWSCustomTabControl.GetNotebookMinTabHeight 给布局的下限对齐，
      第一次画就是最终高度，不再依赖后续重绘是否恰好盖住这一条。 }
    if Result < CDScale(26) then Result := CDScale(26);
  end;
  TCDCTABCONTROL_TAB_WIDTH:
  begin
    if ATabsStateEx.CurTabIndex < ATabsStateEx.TabCount then
    begin
      lCaption := ATabsStateEx.Tabs.Strings[ATabsStateEx.CurTabIndex];
      Result := ADest.TextWidth(lCaption) + CDScale(TCDTabControl_Common_TabCaptionExtraWidth);
      if (nboShowCloseButtons in ATabsStateEx.Options) then
        Result := Result + GetMeasures(TCDCTABCONTROL_CLOSE_TAB_BUTTON_WIDTH)
          + GetMeasures(TCDCTABCONTROL_CLOSE_TAB_BUTTON_EXTRA_SPACING);
    end
    // in any other case we are referring to the aditional + button for adding a new tab
    else
      Result := ADest.TextWidth('+') + CDScale(TCDTabControl_Common_TabCaptionExtraWidth);
  end;
  TCDCTABCONTROL_TAB_LEFT_POS:
  begin
    Result := 0;
    for i := 0 to ATabsStateEx.CurTabIndex-1 do
    begin
      if i = ATabsStateEx.LeftmostTabVisibleIndex then IsPainting := True;

      if IsPainting then
      begin
        t := ATabsStateEx.CurTabIndex;
        ATabsStateEx.CurTabIndex := i;
        Result := Result + GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_WIDTH, AState, AStateEx);
        ATabsStateEx.CurTabIndex := t;
      end;
    end;
  end;
  TCDCTABCONTROL_CLOSE_BUTTON_POS_X:
  begin
    lTabWidth := GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_WIDTH, AState, AStateEx);
    Result := GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_LEFT_POS, AState, AStateEx)
      +lTabWidth
      -GetMeasures(TCDCTABCONTROL_CLOSE_TAB_BUTTON_WIDTH)
      -GetMeasures(TCDCTABCONTROL_CLOSE_TAB_BUTTON_EXTRA_SPACING);
  end;
  TCDCTABCONTROL_CLOSE_BUTTON_POS_Y:
  begin
    if ATabsStateEx.TabIndex = ATabsStateEx.CurTabIndex then Result := 8
    else Result := 10;
  end;
  else
    Result := 0;
  end;
end;

procedure TCDDrawerCommon.CalculatePreferredSize(ADest: TCanvas;
  AControlId: TCDControlID; AState: TCDControlState;
  AStateEx: TCDControlStateEx; var PreferredWidth, PreferredHeight: integer;
  WithThemeSpace, AAllowUseOfMeasuresEx: Boolean);
begin
  PreferredWidth := 0;
  PreferredHeight := 0;

  case AControlId of
  // In the LCL TEdit AutoSizes only its Height, so follow this here
  cidEdit: PreferredHeight := GetMeasuresEx(ADest, TCDCONTROL_CAPTION_HEIGHT, AState, AStateEx)+8;
  cidCheckBox, cidRadioButton:
  begin
    if AStateEx.AutoSize and AAllowUseOfMeasuresEx then
    begin
      { 这里的 +6 原来是按 96dpi 写的常数，而左边的方块和文字的起始位置都是
        按密度缩放的（方块 15*scale，文字从 square+5*scale 开始）。3 倍密度
        下方块 45、文字从 60 开始，宽度却只给 square+text+6 = 51+text —— 少了
        9 像素，于是 LCL 按这个宽度 AutoSize 出来的复选框/单选钮只有"方块加
        一个半字"宽，标题最后一个字被右边裁掉一半。
        按绘制时的偏移算：square + 5*scale(起始) + 3*scale(右边距)。 }
      PreferredWidth := GetMeasures(TCDCHECKBOX_SQUARE_HEIGHT);
      PreferredWidth := PreferredWidth
        + GetMeasuresEx(ADest, TCDCONTROL_CAPTION_WIDTH, AState, AStateEx)
        + CDScale(8);
    end;

    PreferredHeight := GetMeasures(TCDCHECKBOX_SQUARE_HEIGHT);
    if AAllowUseOfMeasuresEx then
      PreferredHeight := Max(PreferredHeight,
        GetMeasuresEx(ADest, TCDCONTROL_CAPTION_HEIGHT, AState, AStateEx));
  end;
  // In the LCL TComboBox AutoSizes only its Height, so follow this here
  cidComboBox:
  begin
    PreferredHeight := GetMeasures(TCDCOMBOBOX_DEFAULT_HEIGHT);
    if AAllowUseOfMeasuresEx then
    begin
      { DrawEdit paints the caption at TCDEDIT_TOP_TEXT_SPACING and keeps
        TCDEDIT_BOTTOM_TEXT_SPACING free below it, with a 1px frame at both
        ends. The fixed 21px default only leaves room for a 14px line, i.e.
        a compact western face at 9pt. A CJK-capable face reports a taller
        line (DroidSansFallbackFull: asc 1.043em + desc 0.266em = 1.309em),
        so the glyph bottoms ended up glued to the lower frame. Derive the
        height from the face actually in use instead of hardcoding it. }
      PreferredHeight := Max(PreferredHeight,
        GetMeasuresEx(ADest, TCDCONTROL_CAPTION_HEIGHT, AState, AStateEx)
        + GetMeasures(TCDEDIT_TOP_TEXT_SPACING)
        + GetMeasures(TCDEDIT_BOTTOM_TEXT_SPACING)
        + 2);
    end;
  end;
  end;
end;

function TCDDrawerCommon.GetColor(AColorID: Integer): TColor;
begin
  case AColorId of
  TCDEDIT_BACKGROUND_COLOR:    Result := clWhite;
  TCDEDIT_TEXT_COLOR:          Result := clBlack;
  TCDEDIT_SELECTED_BACKGROUND_COLOR: Result := clBlue;
  TCDEDIT_SELECTED_TEXT_COLOR: Result := clWhite;
  TCDBUTTON_DEFAULT_COLOR:     Result := $00F1F5F5;
  else
    Result := clBlack;
  end;
end;

function TCDDrawerCommon.GetClientArea(ADest: TCanvas; ASize: TSize;
  AControlId: TCDControlID; AState: TCDControlState; AStateEx: TCDControlStateEx
  ): TRect;
var
  lWidth: Integer = 0;
  lRows: Integer = 1;
  lTabCtrlState : TCDCTabControlStateEx;
  lLastIndex, i, lIndex: Integer;
begin
  Result := Bounds(0, 0, ASize.cx, ASize.cy);

  case AControlId of
  cidCTabControl:
  begin
    lTabCtrlState := TCDCTabControlStateEx(AStateEx);
    lLastIndex := lTabCtrlState.TabCount - Ord(not(nboShowAddTabButton in lTabCtrlState.Options));
    if nboMultiLine in lTabCtrlState.Options then
    begin
      lIndex := lTabCtrlState.CurTabIndex;
      for i := 0 to lLastIndex do
      begin
        lTabCtrlState.TabIndex:=i;
        lWidth := lWidth + GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_WIDTH, AState, AStateEx);
        if lWidth > ASize.Width then
        begin
          lWidth:=0;
          Inc(lRows);
        end;
      end;
      lTabCtrlState.TabIndex:=lIndex;
    end;

    Result.Top := GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_HEIGHT, AState, AStateEx)*lRows + 2;
    Result.Left := 2;
    Result.Right := Result.Right - 2;
    Result.Bottom := Result.Bottom - 2;
  end;
  end;
end;

function CDUIScaleForFont(AFont: TFont): Double;
var
  H, Ref: Integer;
begin
  Result := 1;
  if AFont = nil then Exit;
  H := Abs(AFont.Height);
  if H = 0 then Exit;
  Ref := Abs(Screen.SystemFont.Height);
  if Ref < 8 then Ref := 12;
  Result := H / Ref;
  { 下限 1：小字体（96dpi 及以下）保持原样，不去缩小本来正常的度量。
    上限 6：防止某个控件乱设字体把方块撑到荒唐的尺寸。 }
  if Result < 1 then Result := 1
  else if Result > 6 then Result := 6;
end;

function TCDDrawerCommon.DPIAdjustment(const AValue: Integer): Integer;
begin
  { OHOS 的缩放基准不是 PixelsPerInch（后端恒为 96），而是控件字体的实际
    像素高度，见 CDUIScale 的说明。 }
  if CDUIScale > 1 then
    Result := CDScale(AValue)
  else if Screen.PixelsPerInch <= 125 then Result := AValue
  else Result := Round(AValue * Screen.PixelsPerInch / 125);
end;

procedure TCDDrawerCommon.DrawFocusRect(ADest: TFPCustomCanvas; ADestPos: TPoint;
  ASize: TSize);
begin
  ADest.Pen.FPColor := colWhite;
  ADest.Pen.Style := psSolid;
  ADest.Brush.Style := bsClear;
  ADest.Rectangle(ADestPos.X, ADestPos.Y, ADestPos.X + ASize.CX, ADestPos.Y + ASize.CY);
  ADest.Pen.FPColor := colBlack;
  ADest.Pen.Style := psDot;
  ADest.Rectangle(ADestPos.X, ADestPos.Y, ADestPos.X + ASize.CX, ADestPos.Y + ASize.CY);
end;

procedure TCDDrawerCommon.DrawRaisedFrame(ADest: TCanvas; ADestPos: TPoint;
  ASize: TSize);
begin
  // white lines in the left and top
  ADest.Pen.Style := psSolid;
  ADest.Brush.Style := bsClear;
  ADest.Pen.Color := WIN2000_FRAME_WHITE;
  ADest.MoveTo(ADestPos.X, ADestPos.Y+ASize.cy-1);
  ADest.LineTo(ADestPos.X, ADestPos.Y);
  ADest.LineTo(ADestPos.X+ASize.cx-1, ADestPos.Y);
  // Grey line on the inside left and top
  ADest.Pen.Color := WIN2000_FRAME_LIGHT_GRAY;
  ADest.MoveTo(ADestPos.X+1, ADestPos.Y+ASize.cy-2);
  ADest.LineTo(ADestPos.X+1, ADestPos.Y+1);
  ADest.LineTo(ADestPos.X+ASize.cx-1, ADestPos.Y+1);
  // Dark grey line on the right and bottom
  ADest.Pen.Color := WIN2000_FRAME_DARK_GRAY;
  ADest.MoveTo(ADestPos.X,            ADestPos.Y+ASize.cy-1);
  ADest.LineTo(ADestPos.X+ASize.cx-1, ADestPos.Y+ASize.cy-1);
  ADest.LineTo(ADestPos.X+ASize.cx-1, ADestPos.Y);
  // Grey line on the inside right and bottom
  ADest.Pen.Color := WIN2000_FRAME_GRAY;
  ADest.MoveTo(ADestPos.X+1,          ADestPos.Y+ASize.cy-2);
  ADest.LineTo(ADestPos.X+ASize.cx-2, ADestPos.Y+ASize.cy-2);
  ADest.LineTo(ADestPos.X+ASize.cx-2, ADestPos.Y-1);
end;

procedure TCDDrawerCommon.DrawFrame3D(ADest: TFPCustomCanvas; ADestPos: TPoint; ASize: TSize;
    const FrameWidth : integer; const Style : TBevelCut);
var
  i, R, B: Integer;
  ARect: TRect;
begin
  { ARect.Right / ARect.Bottom are exclusive per LCL TRect convention,
    so the rightmost / bottommost drawable pixels are Right-1 / Bottom-1.
    GTK2 (gtk2winapi.inc Frame3d) and MUI (muiwinapi.inc Frame3d) do the
    same -1 adjustment; the previous code here used the exclusive values
    directly and lost the right and bottom edges of the outer iteration
    to clipping. }
  ARect := Bounds(ADestPos.X, ADestPos.Y, ASize.cx, ASize.cy);
  for i := 0 to FrameWidth-1 do
  begin
    R := ARect.Right - 1;
    B := ARect.Bottom - 1;
    case Style of
      bvLowered:
      begin
        ADest.Pen.Style := psSolid;
        ADest.Brush.Style := bsClear;
        ADest.Pen.FPColor := TColorToFPColor(WIN2000_FRAME_GRAY);
        ADest.MoveTo(ARect.Left, B);
        ADest.LineTo(ARect.Left, ARect.Top);
        ADest.LineTo(R,          ARect.Top);
        ADest.Pen.FPColor := TColorToFPColor(WIN2000_FRAME_WHITE);
        ADest.MoveTo(ARect.Left, B);
        ADest.LineTo(R,          B);
        ADest.LineTo(R,          ARect.Top);
      end;
      bvRaised:
      begin
        ADest.Pen.Style := psSolid;
        ADest.Brush.Style := bsClear;
        ADest.Pen.FPColor := TColorToFPColor(WIN2000_FRAME_WHITE);
        ADest.MoveTo(ARect.Left, B);
        ADest.LineTo(ARect.Left, ARect.Top);
        ADest.LineTo(R,          ARect.Top);
        ADest.Pen.FPColor := TColorToFPColor(WIN2000_FRAME_GRAY);
        ADest.MoveTo(ARect.Left, B);
        ADest.LineTo(R,          B);
        ADest.LineTo(R,          ARect.Top);
      end;
      bvSpace:
      begin
      end;
    end;

    InflateRect(ARect, -1, -1);
  end;
end;

procedure TCDDrawerCommon.DrawSunkenFrame(ADest: TCanvas; ADestPos: TPoint;
  ASize: TSize);
begin
  // The Frame, except the lower-bottom which is white anyway
  // outter top-right
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := WIN2000_FRAME_GRAY;
  ADest.MoveTo(ADestPos.X,            ADestPos.Y+ASize.cy-1);
  ADest.LineTo(ADestPos.X,            ADestPos.Y);
  ADest.LineTo(ADestPos.X+ASize.cx-1, ADestPos.Y);
  // inner top-right
  ADest.Pen.Color := WIN2000_FRAME_DARK_GRAY;
  ADest.MoveTo(ADestPos.X+1,          ADestPos.Y+ASize.cy-2);
  ADest.LineTo(ADestPos.X+1,          ADestPos.Y+1);
  ADest.LineTo(ADestPos.X+ASize.cx-2, ADestPos.Y+1);
  // inner bottom-right
  ADest.Pen.Color := WIN2000_FRAME_LIGHT_GRAY;
  ADest.MoveTo(ADestPos.X+1,          ADestPos.Y+ASize.cy-2);
  ADest.LineTo(ADestPos.X+ASize.cx-2, ADestPos.Y+ASize.cy-2);
  ADest.LineTo(ADestPos.X+ASize.cx-2, ADestPos.Y);
  // outter bottom-right
  ADest.Pen.Color := WIN2000_FRAME_WHITE;
  ADest.MoveTo(ADestPos.X+1,          ADestPos.Y+ASize.cy-1);
  ADest.LineTo(ADestPos.X+ASize.cx-1, ADestPos.Y+ASize.cy-1);
  ADest.LineTo(ADestPos.X+ASize.cx-1, ADestPos.Y);
end;

procedure TCDDrawerCommon.DrawShallowSunkenFrame(ADest: TCanvas;
  ADestPos: TPoint; ASize: TSize);
begin
  // Inside area, there is no background because the control occupies the entire area
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := WIN2000_FRAME_GRAY;
  ADest.MoveTo(ADestPos.X, ADestPos.Y + ASize.cy);
  ADest.LineTo(ADestPos.X, ADestPos.Y);
  ADest.LineTo(ADestPos.X + ASize.cx, ADestPos.Y);
  ADest.Pen.Color := WIN2000_FRAME_WHITE;
  ADest.MoveTo(ADestPos.X, ADestPos.Y + ASize.cy-1);
  ADest.LineTo(ADestPos.X + ASize.cx-1, ADestPos.Y + ASize.cy-1);
  ADest.LineTo(ADestPos.X + ASize.cx-1, ADestPos.Y-1);
end;

procedure TCDDrawerCommon.DrawTickmark(ADest: TFPCustomCanvas; ADestPos: TPoint; AState: TCDControlState);
var
  i: Integer;
  lSpacing5, lFirstLinesEnd, lSecondLinesEnd: Integer;
begin
  if csfPartiallyOn in AState then
    ADest.Pen.FPColor := TColorToFPColor(WIN2000_FRAME_GRAY)
  else
    ADest.Pen.FPColor := colBlack;
  ADest.Pen.Style := psSolid;

  { 96dpi 分支的线条坐标是写死的 1..9 像素。CDUIScale > 1 时必须走下面
    按 DPIAdjustment 缩放的路径，否则方块放大了、勾还是个小米粒。 }
  if (CDUIScale <= 1) and (Screen.PixelsPerInch <= 125) then
  begin
    // 4 lines going down and to the right
    for i := 0 to 3 do
      ADest.Line(ADestPos.X+1+i, ADestPos.Y+2+i, ADestPos.X+1+i, ADestPos.Y+5+i);
    // Now 5 lines going up and to the right
    for i := 4 to 8 do
     ADest.Line(ADestPos.X+1+i, ADestPos.Y+2+6-i, ADestPos.X+1+i, ADestPos.Y+5+6-i);
    Exit;
  end;

  lSpacing5 := DPIAdjustment(5);
  lFirstLinesEnd := DPIAdjustment(4)-1;
  lSecondLinesEnd := DPIAdjustment(9)-1;

  // 4 lines going down and to the right
  for i := 0 to lFirstLinesEnd do
    ADest.Line(ADestPos.X+2+i, ADestPos.Y+2+i, ADestPos.X+2+i, ADestPos.Y+lSpacing5+i);
  // Now 5 lines going up and to the right
  for i := lFirstLinesEnd+1 to lSecondLinesEnd do
    ADest.Line(ADestPos.X+2+i, ADestPos.Y+2+lFirstLinesEnd*2-i, ADestPos.X+2+i, ADestPos.Y+2+lFirstLinesEnd*2+lSpacing5-i);
end;

procedure TCDDrawerCommon.DrawSlider(ADest: TCanvas; ADestPos: TPoint;
  ASize: TSize; AState: TCDControlState);
var
  lPoints: array[0..4] of TPoint;
  lBevel, lLen: Integer;
  X0, Y0, X1, Y1, MX, MY: Integer;
begin
  { 斜角的宽度必须取自滑块的"短边"，长度取自"长边"。原实现两个都取自
    ASize.cx：横滑块被压成 11~16px 宽、高度只有轨道框那么高时，
    lSpacing5 > 滑块高度，多边形退化成一条线 —— 这正是真机上滑块
    只剩一根细横杠的原因。竖滑块同理，用 ASize.cy 当斜角会完全画不出来。 }
  if csfHorizontal in AState then
  begin
    lBevel := (ASize.cy - 1) div 2;
    lLen   := ASize.cx - 1;
    if lBevel > lLen div 2 then lBevel := lLen div 2;
    if lBevel < 1 then lBevel := 1;
    X0 := ADestPos.X;  Y0 := ADestPos.Y;
    X1 := X0 + lLen;   Y1 := Y0 + ASize.cy - 1;
    MX := X0 + lBevel; MY := Y1 - lBevel;
  end
  else
  begin
    lBevel := (ASize.cx - 1) div 2;
    lLen   := ASize.cy - 1;
    if lBevel > lLen div 2 then lBevel := lLen div 2;
    if lBevel < 1 then lBevel := 1;
    X0 := ADestPos.X;  Y0 := ADestPos.Y;
    X1 := X0 + ASize.cx - 1;  Y1 := Y0 + lLen;
    MX := X0 + lBevel; MY := Y1 - lBevel;
  end;

  ADest.Brush.Color := Palette.BtnFace;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Color := WIN2000_FRAME_WHITE;

  if csfHorizontal in AState then
  begin
    // outter white frame
    lPoints[0] := Point(MX, Y1);
    lPoints[1] := Point(X0, MY);
    lPoints[2] := Point(X0, Y0);
    lPoints[3] := Point(X1, Y0);
    lPoints[4] := Point(X1, MY);
    ADest.Polygon(lPoints);
    // left-top inner frame
    ADest.Pen.Color := WIN2000_FRAME_LIGHT_GRAY;
    ADest.MoveTo(MX, Y1-1);
    ADest.LineTo(X0+1, MY);
    ADest.LineTo(X0+1, Y0+1);
    ADest.LineTo(X1-1, Y0+1);
    // right inner frame
    ADest.Pen.Color := WIN2000_FRAME_GRAY;
    ADest.MoveTo(MX, Y1-1);
    ADest.LineTo(X1-1, MY);
    ADest.LineTo(X1-1, Y0);
    // right outter frame
    ADest.Pen.Color := WIN2000_FRAME_DARK_GRAY;
    ADest.MoveTo(MX, Y1);
    ADest.LineTo(X1, MY);
    ADest.LineTo(X1, Y0-1);
  end
  else
  begin
    // outter white frame
    lPoints[0] := Point(MX, Y1);
    lPoints[1] := Point(X0, MY);
    lPoints[2] := Point(X0, Y0);
    lPoints[3] := Point(X1, Y0);
    lPoints[4] := Point(X1, MY);
    ADest.Polygon(lPoints);
    // left-top inner frame
    ADest.Pen.Color := WIN2000_FRAME_LIGHT_GRAY;
    ADest.MoveTo(MX-1, Y1);
    ADest.LineTo(X0+1, MY);
    ADest.LineTo(X0+1, Y0+1);
    ADest.LineTo(X1-1, Y0+1);
    // right inner frame
    ADest.Pen.Color := WIN2000_FRAME_GRAY;
    ADest.MoveTo(MX-1, Y1);
    ADest.LineTo(X1-1, MY);
    ADest.LineTo(X1-1, Y0);
    // right outter frame
    ADest.Pen.Color := WIN2000_FRAME_DARK_GRAY;
    ADest.MoveTo(MX, Y1);
    ADest.LineTo(X1, MY);
    ADest.LineTo(X1, Y0-1);
  end;
end;

procedure TCDDrawerCommon.DrawArrow(ADest: TCanvas; ADestPos: TPoint;
  ADirection: TCDControlState; ASize: Integer = 7);
var
  lPoints: array[0..2] of TPoint;
  lPos: TPoint;
  lSize, lSizeHalf: Integer;
begin
  lPos := ADestPos;
  lSize := ASize - 1;
  lSizeHalf := ASize div 2;
  // Move the arrow a little bit when a sunken state is passed
  if csfSunken in ADirection then lPos := Point(lPos.X+1, lPos.Y+1);

  if csfLeftArrow in ADirection then
  begin
    lPoints[0] := Point(lPos.X,           lPos.Y+lSizeHalf);// left point
    lPoints[1] := Point(lPos.X+lSizeHalf, lPos.Y+lSize);// lower point
    lPoints[2] := Point(lPos.X+lSizeHalf, lPos.Y);  // upper point
  end
  else if csfRightArrow in ADirection then
  begin
    lPoints[0] := Point(lPos.X+1,           lPos.Y);  // upper point
    lPoints[1] := Point(lPos.X+1,           lPos.Y+lSize);// lower point
    lPoints[2] := Point(lPos.X+1+lSizeHalf, lPos.Y+lSizeHalf);// right point
  end
  else if csfUpArrow in ADirection then
  begin
    lPoints[0] := Point(lPos.X+lSizeHalf, lPos.Y);  // upper point
    lPoints[1] := Point(lPos.X,           lPos.Y+lSizeHalf);// left point
    lPoints[2] := Point(lPos.X+lSize,     lPos.Y+lSizeHalf);// right point
  end
  else // downArrow
  begin
    lPoints[0] := Point(lPos.X,           lPos.Y+1);// left point
    lPoints[1] := Point(lPos.X+lSize,     lPos.Y+1);// right point
    lPoints[2] := Point(lPos.X+lSizeHalf, lPos.Y+1+lSizeHalf);// lower point
  end;
  ADest.Brush.Style := bsSolid;
  ADest.Brush.Color := clBlack;
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := clBlack;
  ADest.Polygon(lPoints);
end;

{ DrawArrow 画的是三角形，墨迹盒并不是 ASize 见方的方框：
    上/下箭头：宽 ASize，高 ASize div 2 + 1（down 的顶点还多 1px 起始偏移）
    左/右箭头：宽 ASize div 2 + 1，高 ASize（right 的顶点多 1px 起始偏移）
  按方框居中（(矩形 - ASize) div 2）会让三角形整体偏上 / 偏左 ASize div 4 像素。
  滚动条按钮里 ASize = CDScale(7)，density 2 时就是 14px，偏差 3~4px —— 肉眼
  一眼就能看出"箭头没居中"。CDArrowInkPos 按真实墨迹盒算偏移，让墨迹落在
  AButton 的正中。 }
function CDArrowInkPos(const AButton: TRect; ADirection: TCDControlState;
  AArrowSize: Integer): TPoint;
var
  lW, lH, lOfsX, lOfsY, lHalf: Integer;
begin
  lHalf := AArrowSize div 2;
  lOfsX := 0;
  lOfsY := 0;
  if (csfUpArrow in ADirection) or (csfDownArrow in ADirection) then
  begin
    lW := AArrowSize;
    lH := lHalf + 1;
    if csfDownArrow in ADirection then lOfsY := 1;  // 从 Y+1 起画
  end
  else
  begin
    lW := lHalf + 1;
    lH := AArrowSize;
    if csfRightArrow in ADirection then lOfsX := 1; // 从 X+1 起画
  end;
  Result.X := AButton.Left + (AButton.Right - AButton.Left - lW) div 2 - lOfsX;
  Result.Y := AButton.Top + (AButton.Bottom - AButton.Top - lH) div 2 - lOfsY;
end;

{ 箭头尺寸 + 位置一次算好：尺寸先按按钮矩形留 2px 边钳位（滚动条比 17px 窄时
  老代码会让三角形露到控件外面），再交给 CDArrowInkPos 居中。 }
procedure CDArrowLayout(const AButton: TRect; ADirection: TCDControlState;
  ADesiredSize: Integer; out APos: TPoint; out AArrowSize: Integer);
var
  lMax, lMargin: Integer;
begin
  lMax := Min(AButton.Right - AButton.Left, AButton.Bottom - AButton.Top);
  lMargin := CDScale(2);
  if lMax - lMargin * 2 >= 5 then Dec(lMax, lMargin * 2);
  AArrowSize := ADesiredSize;
  if AArrowSize > lMax then AArrowSize := lMax;
  if AArrowSize < 4 then AArrowSize := 4;
  { 极端窄的条（lMax < 4）：宁可把箭头压成一个点，也不能画到控件外面。 }
  if AArrowSize > lMax then AArrowSize := lMax;
  if AArrowSize < 1 then AArrowSize := 1;
  APos := CDArrowInkPos(AButton, ADirection, AArrowSize);
end;

procedure TCDDrawerCommon.DrawSmallCloseButton(ADest: TCanvas; ADestPos: TPoint);
begin
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := clGray;
  ADest.Pen.Width := 4;
  ADest.Line(ADestPos.X, ADestPos.Y, ADestPos.X+10, ADestPos.Y+10);
  ADest.Line(ADestPos.X+9, ADestPos.Y, ADestPos.X-1, ADestPos.Y+10);
  ADest.Pen.Width := 1;
end;

procedure TCDDrawerCommon.DrawButtonWithArrow(ADest: TCanvas; ADestPos: TPoint;
  ASize: TSize; AState: TCDControlState);
begin
  // First the background color
  ADest.Brush.Color := WIN2000_BTNFACE;
  ADest.Brush.Style := bsSolid;
  ADest.FillRect(Bounds(ADestPos.X, ADestPos.Y, ASize.CX, ASize.CY));

  // Now the button frame
  if csfSunken in AState then DrawSunkenFrame(ADest, ADestPos, ASize)
  else DrawRaisedFrame(ADest, ADestPos, ASize);

  // Now the arrow
  DrawArrow(ADest, Point(ADestPos.X + ASize.CY div 4, ADestPos.Y + ASize.CY * 3 div 8), AState, ASize.CY div 2);
end;

procedure TCDDrawerCommon.DrawControl(ADest: TCanvas;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDControlStateEx);
var
  lColor: TColor;
begin
  // Background
  lColor := AStateEx.RGBColor;
  ADest.Brush.Color := lColor;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := lColor;
  ADest.FillRect(0, 0, ASize.cx, ASize.cy);
end;

{ Draw a button glyph without its background. TLazCanvas.StretchDraw
  ignores TransparentColor, so the LCL's 32x32 dialog icons used to be
  painted as opaque white squares on the button face. Scale and blit the
  glyph by hand instead, skipping every pixel that matches the icon's
  background colour (sampled at its bottom-left corner). Nearest-neighbour
  sampling is adequate for a 16..26px target. }
procedure DrawGlyphTransparent(ACanvas: TCanvas; const ADstRect: TRect;
  AGlyph: TGraphic);
var
  Src: TBitmap;
  SrcW, SrcH, DstW, DstH, X, Y, SX, SY: Integer;
  KeyColor, Pix: TColor;
begin
  if (AGlyph = nil) or AGlyph.Empty then Exit;
  DstW := ADstRect.Right - ADstRect.Left;
  DstH := ADstRect.Bottom - ADstRect.Top;
  if (DstW <= 0) or (DstH <= 0) then Exit;
  Src := TBitmap.Create;
  try
    Src.Assign(AGlyph);
    SrcW := Src.Width;
    SrcH := Src.Height;
    if (SrcW <= 0) or (SrcH <= 0) then Exit;
    KeyColor := Src.Canvas.Pixels[0, SrcH - 1];
    for Y := 0 to DstH - 1 do
    begin
      SY := Y * SrcH div DstH;
      if SY >= SrcH then SY := SrcH - 1;
      for X := 0 to DstW - 1 do
      begin
        SX := X * SrcW div DstW;
        if SX >= SrcW then SX := SrcW - 1;
        Pix := Src.Canvas.Pixels[SX, SY];
        if Pix <> KeyColor then
          ACanvas.Pixels[ADstRect.Left + X, ADstRect.Top + Y] := Pix;
      end;
    end;
  finally
    Src.Free;
  end;
end;

procedure TCDDrawerCommon.DrawButton(ADest: TFPCustomCanvas;
  ADestPos: TPoint; ASize: TSize; AState: TCDControlState; AStateEx: TCDButtonStateEx);
var
  Str: string;
  lGlyphLeftSpacing: Integer = 0;
  lGlyphExtra: Integer = 0;
  lTextOutPos: TPoint;
  lGlyphCaptionHeight: Integer;
  lGlyphW, lGlyphH: Integer;
  lGlyphY: Integer;
  AccelPos, AccelXLeft, AccelXRight, AccelYTop: Integer;
begin
  // background
  ADest.Brush.Style := bsSolid;
  ADest.Brush.FPColor := AStateEx.FPRGBColor;
  ADest.Pen.FPColor := colWhite;
  ADest.Pen.Style := psSolid;
  ADest.Rectangle(0, 0, ASize.cx - 1, ASize.cy - 1);
  ADest.Pen.FPColor := colWhite;
  ADest.Line(0, 0, ASize.cx - 1, 0);
  ADest.Line(0, 0, 0, ASize.cy - 1);
  ADest.Pen.FPColor := colGray;
  ADest.Line(0, ASize.cy - 1, ASize.cx - 1, ASize.cy - 1);
  ADest.Line(ASize.cx - 1, ASize.cy - 1, ASize.cx - 1, -1);
  ADest.Pen.FPColor := TColorToFPColor($0099A8AC);
  ADest.Line(1, ASize.cy - 2, ASize.cx - 2, ASize.cy - 2);
  ADest.Line(ASize.cx - 2, ASize.cy - 2, ASize.cx - 2, 0);
  ADest.Pen.FPColor := TColorToFPColor($00E2EFF1);
  ADest.Line(1, 1, ASize.cx - 2, 1);
  ADest.Line(1, 1, 1, ASize.cy - 2);

  // Button image
  if csfSunken in AState then
  begin
    ADest.Brush.Style := bsSolid;
    ADest.Brush.FPColor := AStateEx.FPRGBColor;
    ADest.Pen.FPColor := colWhite;
    ADest.Pen.Style := psSolid;
    ADest.Rectangle(0, 0, ASize.cx - 1, ASize.cy - 1);
    ADest.Pen.FPColor := colGray;
    ADest.Line(0, 0, ASize.cx - 1, 0);
    ADest.Line(0, 0, 0, ASize.cy - 1);
    ADest.Pen.FPColor := colWhite;
    ADest.Line(0, ASize.cy - 1, ASize.cx - 1, ASize.cy - 1);
    ADest.Line(ASize.cx - 1, ASize.cy - 1, ASize.cx - 1, -1);
    ADest.Pen.FPColor := TColorToFPColor($00E2EFF1);
    ADest.Line(1, ASize.cy - 2, ASize.cx - 2, ASize.cy - 2);
    ADest.Line(ASize.cx - 2, ASize.cy - 2, ASize.cx - 2, 0);
    ADest.Pen.FPColor := TColorToFPColor($0099A8AC);
    ADest.Line(1, 1, ASize.cx - 2, 1);
    ADest.Line(1, 1, 1, ASize.cy - 2);
  end
  else if csfHasFocus in AState then
  begin
    if ADest is TCanvas then
      DrawFocusRect(TCanvas(ADest), Point(3, 3), Size(ASize.cx - 7, ASize.cy - 7));
  end;

  // Position calculations
  if ADest is TCanvas then
  begin
    ADest.Font.Assign(AStateEx.Font);
    Str := AStateEx.Caption;
    { LCL convention: '&X' marks X as the accelerator letter -- the &
      is removed for display, X gets an underline. The button caption
      arrives here straight from TCustomButton.Caption (e.g. '&Yes'
      from TBitBtn.Kind=bkYes). DeleteAmpersands strips the & and
      returns the position of the accelerator in the resulting Str so
      we can underline it after the TextOut. }
    AccelPos := DeleteAmpersands(Str);
    { Fit the glyph inside the button. LCL's built-in dialog icons are
      32x32 while the dialog buttons are only about 26px tall, so drawing
      them at natural size overflows the face and covers the caption.
      Shrink proportionally, keeping a 2px margin, then lay out caption
      and glyph side by side. }
    if AStateEx.Glyph.Empty then
    begin
      lGlyphW := 0;
      lGlyphH := 0;
    end
    else
    begin
      lGlyphW := AStateEx.Glyph.Width;
      lGlyphH := AStateEx.Glyph.Height;
      if (lGlyphH > 0) and (lGlyphH > ASize.cy - 4) then
      begin
        lGlyphW := Max(1, (lGlyphW * (ASize.cy - 4)) div lGlyphH);
        lGlyphH := ASize.cy - 4;
      end;
    end;
    lGlyphCaptionHeight := Max(TCanvas(ADest).TextHeight(Str), lGlyphH);
    lTextOutPos.X := (ASize.cx - TCanvas(ADest).TextWidth(Str) - lGlyphW) div 2;
    lTextOutPos.Y := (ASize.cy - lGlyphCaptionHeight) div 2;
    lTextOutPos.X := Max(lTextOutPos.X, 5);
    lTextOutPos.Y := Max(lTextOutPos.Y, 5);

    // Button glyph
    if not AStateEx.Glyph.Empty then
    begin
      if csfSunken in AState then lGlyphExtra := 1;
      { 图标在按钮面上垂直居中，而不是跟文字顶端对齐。
        原来 y 取 lTextOutPos.Y = (cy - max(TextHeight, GlyphH)) div 2，
        图标比文字矮时就贴在文字顶边，看起来"偏上、没垂直居中"。 }
      lGlyphY := (ASize.cy - lGlyphH) div 2;
      { Draw the icon with its background colour keyed out, so it blends
        with the button face instead of covering it with a white square. }
      DrawGlyphTransparent(TCanvas(ADest),
        Rect(lTextOutPos.X + lGlyphExtra, lGlyphY + lGlyphExtra,
             lTextOutPos.X + lGlyphExtra + lGlyphW,
             lGlyphY + lGlyphExtra + lGlyphH), AStateEx.Glyph);
      lGlyphLeftSpacing := lGlyphW + 5;
    end;

    // Button text
    lTextOutPos.X := lTextOutPos.X + lGlyphLeftSpacing;
    lTextOutPos.Y := (ASize.cy - TCanvas(ADest).TextHeight(Str)) div 2;
    ADest.Brush.Style := bsClear;
    ADest.Pen.Style := psSolid;
    if csfEnabled in AState then
    begin
      if csfSunken in AState then
      begin
        Inc(lTextOutPos.X);
        Inc(lTextOutPos.Y);
      end;
      CDTextOutSafe(ADest,lTextOutPos.X, lTextOutPos.Y, Str)
    end
    else
    begin
      // The disabled text is composed by a white shadow under it and a grey text
      TCanvas(ADest).Font.Color := clWhite;
      Inc(lTextOutPos.X);
      Inc(lTextOutPos.Y);
      TCanvas(ADest).TextOut(lTextOutPos.X, lTextOutPos.Y, Str);
      //
      TCanvas(ADest).Font.Color := WIN2000_DISABLED_TEXT;
      Dec(lTextOutPos.X);
      Dec(lTextOutPos.Y);
      CDTextOutSafe(ADest,lTextOutPos.X, lTextOutPos.Y, Str);
    end;
    { Underline the accelerator letter (the character that originally
      followed '&'). We don't have per-character TextOut coordinates,
      so use TextWidth on the prefix and the letter to find the slice
      of the baseline that needs a 1px line underneath. Pen colour is
      set explicitly because earlier draws (button bevel, focus rect)
      leave it at a near-white tint that disappears against the
      button's face on an unfocused button. }
    if AccelPos > 0 then
    begin
      AccelXLeft  := lTextOutPos.X
        + TCanvas(ADest).TextWidth(Copy(Str, 1, AccelPos - 1));
      AccelXRight := lTextOutPos.X
        + TCanvas(ADest).TextWidth(Copy(Str, 1, AccelPos));
      { TextHeight returns ascent+descent. The visible letter ends at
        the baseline (~ ascent), well above the bbox bottom. Drop the
        underline two pixels below the baseline -- close enough to the
        letter to read as an underline rather than a stray line near
        the focus rectangle. }
      AccelYTop   := lTextOutPos.Y + TCanvas(ADest).TextHeight(Str) - 3;
      ADest.Pen.Style := psSolid;
      if csfEnabled in AState then
        ADest.Pen.FPColor := TColorToFPColor(TCanvas(ADest).Font.Color)
      else
        ADest.Pen.FPColor := TColorToFPColor(WIN2000_DISABLED_TEXT);
      ADest.Line(AccelXLeft, AccelYTop, AccelXRight, AccelYTop);
    end;
  end;
end;

procedure TCDDrawerCommon.DrawEditBackground(ADest: TCanvas;
  ADestPos: TPoint; ASize: TSize; AState: TCDControlState;
  AStateEx: TCDEditStateEx);
begin
  // The background
  ADest.Brush.Color := clWhite;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Color := WIN2000_FRAME_WHITE;
  ADest.Pen.Style := psSolid;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);
end;

procedure TCDDrawerCommon.DrawEditFrame(ADest: TCanvas; ADestPos: TPoint;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDEditStateEx);
begin
  // The Frame, except the lower-bottom which is white anyway
  // outter top-right
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := WIN2000_FRAME_GRAY;
  ADest.MoveTo(0, ASize.cy-1);
  ADest.LineTo(0, 0);
  ADest.LineTo(ASize.cx-1, 0);
  // inner top-right
  ADest.Pen.Color := WIN2000_FRAME_DARK_GRAY;
  ADest.MoveTo(1, ASize.cy-2);
  ADest.LineTo(1, 1);
  ADest.LineTo(ASize.cx-2, 1);
  // inner bottom-right
  ADest.Pen.Color := WIN2000_FRAME_LIGHT_GRAY;
  ADest.MoveTo(1, ASize.cy-2);
  ADest.LineTo(ASize.cx-2, ASize.cy-2);
  ADest.LineTo(ASize.cx-2, 0);
end;

procedure TCDDrawerCommon.DrawCaret(ADest: TCanvas; ADestPos: TPoint;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDEditStateEx);
var
  lTextTopSpacing, lCaptionHeight, lLineHeight, lLineTop: Integer;
  lControlText, lTmpText: string;
  lTextBottomSpacing, lCaretPixelPos, lPreeditOffset: Integer;
begin
  if not AStateEx.CaretIsVisible then Exit;

  if (AStateEx.Lines.Count = 0)
     or (AStateEx.CaretPos.Y < 0) or (AStateEx.CaretPos.Y >= AStateEx.Lines.Count) then
    lControlText := ''
  else
    lControlText := AStateEx.Lines.Strings[AStateEx.CaretPos.Y];
  lCaptionHeight := GetMeasuresEx(ADest, TCDCONTROL_CAPTION_HEIGHT, AState, AStateEx);
  lTextBottomSpacing := GetMeasures(TCDEDIT_BOTTOM_TEXT_SPACING);
  lTextTopSpacing := GetMeasures(TCDEDIT_TOP_TEXT_SPACING);
  lLineHeight := ADest.TextHeight(cddTestStr)+2;
  lLineHeight := Min(ASize.cy-lTextBottomSpacing, lLineHeight);
  lLineTop := lTextTopSpacing + (AStateEx.CaretPos.Y - AStateEx.VisibleTextStart.Y) * lLineHeight;
  { 光标必须相对"可视原点"定位：直接用 CaretPos.Y 会在滚动后把光标画到
    CaretPos.Y 行的位置上，也就是画到控件外面去。超出可视区就干脆不画。 }
  if lLineTop < lTextTopSpacing then Exit;
  if AStateEx.CaretPos.X < AStateEx.VisibleTextStart.X - 1 then Exit;
  if AStateEx.Multiline then
  begin
    if (AStateEx.TextAreaH > 0)
       and (lLineTop + lCaptionHeight > lTextTopSpacing + AStateEx.TextAreaH) then
      Exit;
  end;
  { 单行编辑框里光标的纵向位置必须和文字一致，见 DrawEdit 的说明。 }
  if not AStateEx.Multiline then
    lLineTop := (ASize.cy - lLineHeight) div 2;

  lTmpText := UTF8Copy(lControlText, AStateEx.VisibleTextStart.X, AStateEx.CaretPos.X-AStateEx.VisibleTextStart.X+1);
  lTmpText :=  VisibleText(lTmpText, AStateEx.PasswordChar);
  lCaretPixelPos := ADest.TextWidth(lTmpText) + GetMeasures(TCDEDIT_LEFT_TEXT_SPACING)
    + AStateEx.LeftTextMargin;
  { When an IME is composing pre-edit text inline at the caret, the
    visual caret sits inside the preedit at byte offset PreeditCursorBegin.
    PreeditCursorBegin / End are byte offsets per the zwp_text_input_v3
    spec; AnsiString Copy is byte-based in FPC, which lines up. }
  if (AStateEx.PreeditText <> '')
     and (AStateEx.PreeditCursorBegin >= 0) then
  begin
    lPreeditOffset := AStateEx.PreeditCursorBegin;
    if lPreeditOffset > Length(AStateEx.PreeditText) then
      lPreeditOffset := Length(AStateEx.PreeditText);
    lCaretPixelPos := lCaretPixelPos
      + ADest.TextWidth(Copy(AStateEx.PreeditText, 1, lPreeditOffset));
  end;
  { 光标必须留在文字区内。窄框里一长串预编辑文本（或可编辑 ComboBox 里被
    下拉按钮吃掉右侧的情况）会把光标推到右边距、边框甚至按钮上。TextAreaW
    由 DrawEdit 在调用我们之前填好；0 表示还没排版过，保持原样。 }
  if (AStateEx.TextAreaW > 0)
     and (lCaretPixelPos > GetMeasures(TCDEDIT_LEFT_TEXT_SPACING)
                              + AStateEx.LeftTextMargin
                              + AStateEx.TextAreaW) then
    lCaretPixelPos := GetMeasures(TCDEDIT_LEFT_TEXT_SPACING)
                      + AStateEx.LeftTextMargin
                      + AStateEx.TextAreaW;
  ADest.Pen.Color := clBlack;
  ADest.Pen.Style := psSolid;
  ADest.Line(lCaretPixelPos, lLineTop, lCaretPixelPos, lLineTop+lCaptionHeight);
end;

procedure TCDDrawerCommon.DrawEdit(ADest: TCanvas;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDEditStateEx);
var
  lVisibleText, lControlText: TCaption;
  lSelLeftPixelPos: Integer;
  lSelL1, lSelC1, lSelL2, lSelC2: Integer;
  lLineIdx, lFromCol, lToCol, lVisCol: Integer;
  lHasSel: Boolean;
  lTextWidth, lLineHeight, lLineTop: Integer;
  lControlTextLen: PtrInt;
  lTextLeftSpacing, lTextTopSpacing, lTextBottomSpacing: Integer;
  lTextColor: TColor;
  i, lVisibleLinesCount: Integer;
  lMaxStart, lThumbTop, lThumbH, lTrackTop, lTrackH, lSbW: Integer;
  lSbH, lContentW, lLongestW, lHMaxPx, lHCurPx: Integer;
  lTextAreaBottom, lMaxStartX: Integer;
  lShowV, lShowH: Boolean;
  lLongest: TCaption;
  lSBState: TCDPositionedCStateEx;
  lSBBmp: TBitmap;
  { 文字区（控件矩形里真正能排字的范围）的宽度，以及逐段裁剪用的计数。 }
  lTextAreaW, lDrawCount, lFitCount, lRemainingW: Integer;
  { 从行尾按真实像素回推的可显示字数，用于算滚动上限。 }
  lTailChars, lTailW: Integer;

  { 从 lControlText 的第 AStartChar 个字符起，最多几个字能塞进 AMaxWidth
    像素里。纯文本分支原来把这个循环写在行内，选区分支却把整段直接丢给
    TextOut、靠 canvas 裁剪兜底 —— 而 canvas 裁剪是**控件矩形**而不是文字区，
    于是选区右边的文字画过右边距、压到边框和 ComboBox 的下拉按钮上。一个
    公共函数让三段（选区前 / 选区内 / 选区后）和光标、横条用同一个界限。 }
  function FitCharsFrom(AStartChar, ACount, AMaxWidth: Integer): Integer;
  var
    lW: Integer;
  begin
    Result := 0;
    lW := 0;
    while Result < ACount do
    begin
      lW := lW + ADest.TextWidth(UTF8Copy(lControlText, AStartChar + Result, 1));
      if lW > AMaxWidth then Break;
      Inc(Result);
    end;
  end;

begin
  // Background
  DrawEditBackground(ADest, Point(0, 0), ASize, AState, AStateEx);

  // General text configurations which apply to all lines
  // Configure the text color
  if csfEnabled in AState then
    lTextColor := AStateEx.Font.Color
  else
    lTextColor := WIN2000_DISABLED_TEXT;

  ADest.Brush.Style := bsClear;
  ADest.Font.Assign(AStateEx.Font);
  ADest.Font.Color := lTextColor;
  lTextLeftSpacing := GetMeasures(TCDEDIT_LEFT_TEXT_SPACING);
  //lTextRightSpacing := GetMeasures(TCDEDIT_RIGHT_TEXT_SPACING);
  lTextTopSpacing := GetMeasures(TCDEDIT_TOP_TEXT_SPACING);
  lTextBottomSpacing := GetMeasures(TCDEDIT_BOTTOM_TEXT_SPACING);

  lLineHeight := ADest.TextHeight(cddTestStr)+2;
  lLineHeight := Min(ASize.cy-lTextBottomSpacing, lLineHeight);

  { 滚动条由宿主的 ScrollBars 属性决定，而不是"只要是多行就画竖条"。

    横条的可见高度要从可排字的高度里扣掉，否则最后一行会被横条压住；同理
    竖条的宽度要从文本区宽度里扣掉。两条都按要求无条件显示（Windows 的
    TMemo 也是这样：ssBoth 就一直有两条，不管内容长短）。 }
  lSbW := GetMeasures(TCDSCROLLBAR_BUTTON_WIDTH);
  lSbH := lSbW;
  lShowV := AStateEx.Multiline
    and (AStateEx.ScrollBars in [ssVertical, ssBoth, ssAutoVertical, ssAutoBoth]);
  lShowH := AStateEx.Multiline
    and (AStateEx.ScrollBars in [ssHorizontal, ssBoth, ssAutoHorizontal, ssAutoBoth]);
  { 控件比两条滚动条还窄的时候别画了，否则整个编辑框只剩滚动条。 }
  if (ASize.cx < 4 * lSbW) or (ASize.cy < 4 * lSbH) then
  begin
    lShowV := False;
    lShowH := False;
  end;
  lContentW := ASize.cx - IfThen(lShowV, lSbW, 0);

  { 文字区宽度：左右内边距、边框（1px）和外部抽屉预留的 RightTextMargin 都
    不算。RightTextMargin 是 DrawComboBox 在画编辑框之前设的下拉按钮宽度 ——
    原来这里忽略它，可编辑 ComboBox 的长文本尾巴就画到按钮底下（按钮最后画，
    直接把字盖住），看着像"文字越界"。 }
  lTextAreaW := ASize.cx - lTextLeftSpacing
                - GetMeasures(TCDEDIT_RIGHT_TEXT_SPACING) - 1
                - AStateEx.RightTextMargin;
  if lShowV then Dec(lTextAreaW, lSbW);
  if lTextAreaW < 1 then lTextAreaW := 1;
  { 发布出去：DrawCaret 用它把光标挡在文字区内。 }
  AStateEx.TextAreaW := lTextAreaW;

  { 最长行像素宽度 + 它最多能"滚掉"多少个字符。

    两个用途：横条滑块的比例，以及把 VisibleTextStart.X 钳在合法范围内。
    没有这个上限时，视图停在很靠右的位置上删字（或在短行之间上下移动）会
    让 VisibleTextStart.X 超过行长度，UTF8Copy 返回空串，整块 memo 看起来
    是空的。 }
  lLongest := CDLongestLine(ADest, AStateEx.Lines, lLongestW);
  { 滚动上限必须从行尾按真实像素回推，而不是 CDCharsForPx(整行, 超出宽度)：
    后者从行首数"能滚掉几个字"，遇到前窄后宽的混排（abc中国人民）会因 abc
    偏窄而高估可滚字符数，把上限算小，视图停在行中间，末尾中文字被裁。
    与控制端 DoManageVisibleTextStart 用同一套尾部回推算法，两端才一致。 }
  lMaxStartX := 1;
  if lLongest <> '' then
  begin
    lTailChars := 0;
    lTailW := 0;
    for i := UTF8Length(lLongest) downto 1 do
    begin
      lTailW := lTailW + ADest.TextWidth(UTF8Copy(lLongest, i, 1));
      if lTailW > lTextAreaW then Break;
      Inc(lTailChars);
    end;
    if lTailChars < 1 then lTailChars := 1;
    lMaxStartX := UTF8Length(lLongest) - lTailChars + 1;
  end;
  if lMaxStartX < 1 then lMaxStartX := 1;
  if AStateEx.VisibleTextStart.X > lMaxStartX then
    AStateEx.VisibleTextStart.X := lMaxStartX;
  if AStateEx.VisibleTextStart.X < 1 then
    AStateEx.VisibleTextStart.X := 1;

  { 起始行和光标行的越界保护。

    多行编辑框滚动之后 VisibleTextStart.Y 会变成非 0，而下面"要画几行"是
    按 VisibleTextStart.Y + i 去取行的：只有 6 行、滚到第 4 行时 i 到 3 就
    已经越过末尾，Strings[] 抛 Index out of range。异常发生在滚动条和边框
    绘制之前，于是表现成"滚动一次以后边框和滚动条全没了，只剩几行字"。
    CaretPos.Y 同样可能被 ScrollBarMoveThumb 推到列表末尾之外。 }
  if AStateEx.Lines.Count > 0 then
  begin
    if AStateEx.VisibleTextStart.Y < 0 then
      AStateEx.VisibleTextStart.Y := 0;
    if AStateEx.VisibleTextStart.Y >= AStateEx.Lines.Count then
      AStateEx.VisibleTextStart.Y := AStateEx.Lines.Count - 1;
    if AStateEx.CaretPos.Y < 0 then
      AStateEx.CaretPos.Y := 0;
    if AStateEx.CaretPos.Y >= AStateEx.Lines.Count then
      AStateEx.CaretPos.Y := AStateEx.Lines.Count - 1;
  end
  else
  begin
    AStateEx.VisibleTextStart.Y := 0;
    AStateEx.CaretPos.Y := 0;
  end;

  // Fill this to be used in other parts
  AStateEx.LineHeight := lLineHeight;
  AStateEx.FullyVisibleLinesCount := ASize.cy - lTextTopSpacing - lTextBottomSpacing
    - IfThen(lShowH, lSbH, 0);
  if AStateEx.FullyVisibleLinesCount < lLineHeight then
    AStateEx.FullyVisibleLinesCount := lLineHeight;
  AStateEx.FullyVisibleLinesCount := AStateEx.FullyVisibleLinesCount div lLineHeight;
  AStateEx.FullyVisibleLinesCount := Min(AStateEx.FullyVisibleLinesCount, AStateEx.Lines.Count);

  // Calculate how many lines to draw
  if AStateEx.Multiline then
    lVisibleLinesCount := AStateEx.FullyVisibleLinesCount + 1
  else
    lVisibleLinesCount := 1;
  { 只能画到列表末尾为止：扣掉已经滚过的 VisibleTextStart.Y 行，否则下面
    的 Strings[VisibleTextStart.Y+i] 会越界。 }
  lVisibleLinesCount := Min(lVisibleLinesCount,
    AStateEx.Lines.Count - AStateEx.VisibleTextStart.Y);
  if lVisibleLinesCount < 0 then
    lVisibleLinesCount := 0;

  { 文字区底边：横条和边框都不可占用。下面的 +1 残行只画到这条线为止，
    否则 12px 高的字形会压到 1px 的边框上（用户看到的"最后一行贴边"）。 }
  lTextAreaBottom := ASize.cy - lTextBottomSpacing;
  if lShowH then Dec(lTextAreaBottom, lSbH);
  AStateEx.TextAreaH := lTextAreaBottom - lTextTopSpacing;
  if AStateEx.TextAreaH < 0 then AStateEx.TextAreaH := 0;

  { 选区换算成跨行的左右端，循环里逐行裁剪。SelLength 是字符数（可为负），
    跨行时里面的换行符也占字符，必须一次算清，不能每行各猜。 }
  CDNormalizeSelRange(AStateEx.SelStart, AStateEx.SelLength, AStateEx.Lines,
    lSelL1, lSelC1, lSelL2, lSelC2);

  // Now draw each line
  for i := 0 to lVisibleLinesCount - 1 do
  begin
    lControlText := AStateEx.Lines.Strings[AStateEx.VisibleTextStart.Y+i];
    lControlText :=  VisibleText(lControlText, AStateEx.PasswordChar);
    { Splice IME pre-edit text inline at the caret on the relevant
      line. The preedit becomes part of the visible string for layout
      and selection-rendering purposes, but is NOT in Lines so it
      doesn't affect Length / cursor logic. We re-draw an underline
      below the spliced range after the line text is painted. }
    if (AStateEx.PreeditText <> '')
       and (AStateEx.CaretPos.Y = AStateEx.VisibleTextStart.Y + i) then
      lControlText := UTF8Copy(lControlText, 1, AStateEx.CaretPos.X)
                      + AStateEx.PreeditText
                      + UTF8Copy(lControlText, AStateEx.CaretPos.X + 1, MaxInt);
    lControlTextLen := UTF8Length(lControlText);
    lLineTop := lTextTopSpacing + i * lLineHeight;
    { 单行编辑框：文字垂直居中。

      原来是固定从 TCDEDIT_TOP_TEXT_SPACING（3px）处开始画，这个常量是给
      96dpi 的小编辑框定的；控件一高（高 DPI 用了 DP 字号），文字就贴在顶边
      上，看着像"文字偏上顶"。多行编辑框仍然保持从顶部排。 }
    if not AStateEx.Multiline then
      lLineTop := (ASize.cy - lLineHeight) div 2;
    { 画到文字区底边就停：+1 的残行只露出一部分，让它整行画出去正是"末行
      压边框"的成因（边框最后画，1px 盖不住 12px 的字形）。 }
    if lLineTop + lLineHeight > lTextAreaBottom then
    begin
      { 单行编辑框：文字是垂直居中的，行高只要比可用高度多 1 像素，这里就会
        把唯一的一行裁掉 —— 字体一大，编辑框就彻底空白（光标也跟着消失，
        因为光标位置按同一行算）。单行本来只有一行，允许它贴到底边；
        只有多行才需要这层保护（残行压边框）。 }
      if AStateEx.Multiline then
        Break;
    end;

    // The text
    ADest.Pen.Style := psClear;
    ADest.Brush.Style := bsClear;
    { 本行在选区里的片段。原来只在"锚点所在那一行"画高亮，跨行选区因此
      完全不显示 —— 多行编辑框里 Ctrl+A、鼠标拖选都看不到选中效果。

      现在按左右端逐行裁剪：首行从起始列画到行末、末行从行首画到结束列、
      中间行整行。单行编辑框自然退化成"从 SelStart 画 SelLength 个字符"，
      与原来的行为一致。 }
    lLineIdx := AStateEx.VisibleTextStart.Y + i;
    lFromCol := 0;
    lToCol := 0;
    lHasSel := (AStateEx.SelLength <> 0)
      and (lLineIdx >= lSelL1) and (lLineIdx <= lSelL2);
    if lHasSel then
    begin
      if lLineIdx = lSelL1 then lFromCol := lSelC1;
      if lLineIdx = lSelL2 then lToCol := lSelC2
      else lToCol := lControlTextLen;
      if lFromCol > lControlTextLen then lFromCol := lControlTextLen;
      if lToCol > lControlTextLen then lToCol := lControlTextLen;
      lHasSel := lToCol > lFromCol;
    end;

    if not lHasSel then
    begin
      { 只画文字区宽度之内能放下的那几个字，不再把整行剩下的都丢给 TextOut
        让 canvas 裁剪 —— 那是控件矩形，长行会画到右边距、边框或下拉按钮上。 }
      lDrawCount := lControlTextLen - AStateEx.VisibleTextStart.X + 1;
      if lDrawCount < 0 then lDrawCount := 0;
      lFitCount := FitCharsFrom(AStateEx.VisibleTextStart.X, lDrawCount, lTextAreaW);
      // 别把输入框画成空的：至少留一个字形。
      if (lFitCount < 1) and (lDrawCount > 0) then lFitCount := 1;
      lVisibleText := UTF8Copy(lControlText, AStateEx.VisibleTextStart.X, lFitCount);
      CDTextOutSafe(ADest,lTextLeftSpacing, lLineTop, lVisibleText);
    end
    else
    begin
      { VisibleTextStart.X 是 1-based（横向滚动位置 + 1），选区列是 0-based。 }
      lVisCol := AStateEx.VisibleTextStart.X - 1;
      if lVisCol < 0 then lVisCol := 0;

      // Text left of the selection
      lSelLeftPixelPos := lTextLeftSpacing;
      if lFromCol > lVisCol then
      begin
        lDrawCount := lFromCol - lVisCol;
        lFitCount := FitCharsFrom(lVisCol + 1, lDrawCount, lTextAreaW);
        if (lFitCount < 1) and (lDrawCount > 0) then lFitCount := 1;
        lVisibleText := UTF8Copy(lControlText, lVisCol + 1, lFitCount);
        CDTextOutSafe(ADest,lTextLeftSpacing, lLineTop, lVisibleText);
        lSelLeftPixelPos := lSelLeftPixelPos + ADest.TextWidth(lVisibleText);
      end;

      // The selection background，宽度也裁到文字区剩下的部分
      lRemainingW := lTextAreaW - (lSelLeftPixelPos - lTextLeftSpacing);
      if lRemainingW < 0 then lRemainingW := 0;
      lFitCount := FitCharsFrom(lFromCol + 1, lToCol - lFromCol, lRemainingW);
      lVisibleText := UTF8Copy(lControlText, lFromCol + 1, lFitCount);
      lTextWidth := ADest.TextWidth(lVisibleText);
      if lTextWidth > lRemainingW then lTextWidth := lRemainingW;
      ADest.Brush.Color := WIN2000_SELECTION_BACKGROUND;
      ADest.Brush.Style := bsSolid;
      ADest.Rectangle(Bounds(lSelLeftPixelPos, lLineTop, lTextWidth, lLineHeight));
      ADest.Brush.Style := bsClear;

      // The selection text
      ADest.Font.Color := clWhite;
      CDTextOutSafe(ADest,lSelLeftPixelPos, lLineTop, lVisibleText);
      lSelLeftPixelPos := lSelLeftPixelPos + lTextWidth;

      // Text right of the selection
      ADest.Brush.Color := clWhite;
      ADest.Font.Color := lTextColor;
      lRemainingW := lTextAreaW - (lSelLeftPixelPos - lTextLeftSpacing);
      if lRemainingW < 0 then lRemainingW := 0;
      lDrawCount := lControlTextLen - lToCol;
      if lDrawCount < 0 then lDrawCount := 0;
      lFitCount := FitCharsFrom(lToCol + 1, lDrawCount, lRemainingW);
      lVisibleText := UTF8Copy(lControlText, lToCol + 1, lFitCount);
      CDTextOutSafe(ADest,lSelLeftPixelPos, lLineTop, lVisibleText);
    end;
  end;

  { Pre-edit underline. Draw after the line text(s) so it sits below.
    Compute the left pixel of the preedit (= width of text from
    VisibleTextStart up to the original CaretPos) and the right edge
    (left + width(preedit)). Paint a 1px line at lLineTop + lLineHeight
    - 1. Done outside the per-line loop because the line index that
    contains the caret is CaretPos.Y - VisibleTextStart.Y. }
  if AStateEx.PreeditText <> '' then
  begin
    i := AStateEx.CaretPos.Y - AStateEx.VisibleTextStart.Y;
    if (i >= 0) and (i < lVisibleLinesCount) then
    begin
      lLineTop := lTextTopSpacing + i * lLineHeight;
      if (AStateEx.CaretPos.Y >= 0) and (AStateEx.CaretPos.Y < AStateEx.Lines.Count) then
        lControlText := AStateEx.Lines.Strings[AStateEx.CaretPos.Y]
      else
        lControlText := '';
      lVisibleText := UTF8Copy(lControlText, AStateEx.VisibleTextStart.X,
                               AStateEx.CaretPos.X - AStateEx.VisibleTextStart.X + 1);
      lVisibleText := VisibleText(lVisibleText, AStateEx.PasswordChar);
      lSelLeftPixelPos := ADest.TextWidth(lVisibleText) + lTextLeftSpacing
                          + AStateEx.LeftTextMargin;
      { 下划线也停到文字区边上：窄框里一大串拼音原来会画过右边距、压到边框或
        下拉按钮上，和裁剪前的正文一模一样。 }
      lRemainingW := lTextAreaW - (lSelLeftPixelPos - lTextLeftSpacing);
      if lRemainingW < 0 then lRemainingW := 0;
      lTextWidth := ADest.TextWidth(AStateEx.PreeditText);
      if lTextWidth > lRemainingW then lTextWidth := lRemainingW;
      ADest.Pen.Color := lTextColor;
      ADest.Pen.Style := psSolid;
      ADest.Line(lSelLeftPixelPos,
                 lLineTop + lLineHeight - DPIAdjustment(2),
                 lSelLeftPixelPos + lTextWidth,
                 lLineTop + lLineHeight - DPIAdjustment(2));
    end;
  end;

  // And the caret
  DrawCaret(ADest, Point(0, 0), ASize, AState, AStateEx);

  { 两条滚动条都交给 DrawScrollBar 画：先画到离屏位图上，再贴到编辑框相应的
    边上，这样 memo 的滚动条和 TListBox / TScrollBar 长得完全一样（带箭头
    按钮）。竖条高度要避开横条，横条宽度要避开竖条，两条就不会在右下角打架。

    位置换算：竖条用行数，横条用像素 —— VisibleTextStart.X 是字符下标，得
    先按当前字体把"跳过的前缀"量成像素，滑块才能和实际滚出的文字对齐。 }
  if lShowV and (AStateEx.FullyVisibleLinesCount > 0)
     and (AStateEx.Lines.Count > 0) then
  begin
    lMaxStart := AStateEx.Lines.Count - AStateEx.FullyVisibleLinesCount;
    if lMaxStart < 1 then lMaxStart := 1;
    lSBState := TCDPositionedCStateEx.Create;
    try
      { DrawScrollBar only reads FloatPos / FloatPageSize and the palette;
        the edit state's Font is a borrowed reference we must not copy. }
      lSBState.FloatPageSize := AStateEx.FullyVisibleLinesCount /
                                AStateEx.Lines.Count;
      if lSBState.FloatPageSize > 1 then lSBState.FloatPageSize := 1;
      lSBState.FloatPos := AStateEx.VisibleTextStart.Y / lMaxStart;
      if lSBState.FloatPos < 0 then lSBState.FloatPos := 0;
      if lSBState.FloatPos > 1 then lSBState.FloatPos := 1;
      lSBBmp := TBitmap.Create;
      try
        lSBBmp.SetSize(lSbW, ASize.cy - IfThen(lShowH, lSbH, 0));
        DrawScrollBar(lSBBmp.Canvas, Size(lSbW, ASize.cy - IfThen(lShowH, lSbH, 0)),
                      [], lSBState);
        ADest.Draw(ASize.cx - lSbW, 0, lSBBmp);
      finally
        lSBBmp.Free;
      end;
    finally
      lSBState.Free;
    end;
  end;

  if lShowH then
  begin
    lLongest := CDLongestLine(ADest, AStateEx.Lines, lLongestW);
    lHMaxPx := lLongestW - lContentW;
    if lHMaxPx < 1 then lHMaxPx := 0;
    lSBState := TCDPositionedCStateEx.Create;
    try
      if (lHMaxPx > 0) then
      begin
        lHCurPx := CDTextPrefixWidth(ADest, lLongest,
          AStateEx.VisibleTextStart.X - 1);
        if lHCurPx > lHMaxPx then lHCurPx := lHMaxPx;
        lSBState.FloatPos := lHCurPx / lHMaxPx;
        lSBState.FloatPageSize := lContentW / Max(lLongestW, 1);
      end
      else
      begin
        { 文字比可视区短，滑块占满整条轨道。 }
        lSBState.FloatPos := 0;
        lSBState.FloatPageSize := 1;
      end;
      if lSBState.FloatPageSize > 1 then lSBState.FloatPageSize := 1;
      lSBBmp := TBitmap.Create;
      try
        lSBBmp.SetSize(ASize.cx - IfThen(lShowV, lSbW, 0), lSbH);
        DrawScrollBar(lSBBmp.Canvas,
          Size(ASize.cx - IfThen(lShowV, lSbW, 0), lSbH),
          [csfHorizontal], lSBState);
        ADest.Draw(0, ASize.cy - lSbH, lSBBmp);
      finally
        lSBBmp.Free;
      end;
    finally
      lSBState.Free;
    end;
  end;

  // In the end the frame, because it must be on top of everything
  DrawEditFrame(ADest, Point(0, 0), ASize, AState, AStateEx);

end;

procedure TCDDrawerCommon.DrawCheckBoxSquare(ADest: TCanvas; ADestPos: TPoint;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDControlStateEx);
var
  lHalf, lSquareHalf, lSquareHeight: Integer;
begin
  lHalf := ASize.cy div 2;
  lSquareHalf := GetMeasures(TCDCHECKBOX_SQUARE_HALF_HEIGHT);
  lSquareHeight := GetMeasures(TCDCHECKBOX_SQUARE_HEIGHT);

  // the square background
  ADest.Pen.Style := psClear;
  ADest.Brush.Style := bsSolid;
  if csfPartiallyOn in AState then ADest.Brush.Color := WIN2000_LIGHTGRAY_BACKGROUND
  else ADest.Brush.Color := Palette.Window;
  ADest.Rectangle(Bounds(1, lHalf - lSquareHalf, lSquareHeight, lSquareHeight));

  // the square frame
  DrawSunkenFrame(ADest, Point(1, lHalf - lSquareHalf),
    Size(lSquareHeight, lSquareHeight));

{  // The selection inside the square
  ADest.Brush.Style := bsClear;
  ADest.Pen.Color := RGBToColor($31, $C6, $D6);
  ADest.Pen.Style := psSolid;
  if csfHasFocus in AState then
  begin
    ADest.Rectangle(
      2,
      lHalf - lSquareHalf+1,
      lSquareHeight,
      lHalf + lSquareHalf-1);
  end;}
end;

procedure TCDDrawerCommon.DrawCheckBox(ADest: TCanvas;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDControlStateEx);
var
  lColor: TColor;
  lSquareHeight, lValue3: Integer;
  lTextHeight, lTextY: Integer;
begin
  lSquareHeight := GetMeasures(TCDCHECKBOX_SQUARE_HEIGHT);
  lValue3 := DPIAdjustment(3);

  // Background
  lColor := AStateEx.ParentRGBColor;
  ADest.Brush.Color := lColor;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psClear;
  ADest.FillRect(0, 0, ASize.cx, ASize.cy);

  // The checkbox item itself
  DrawCheckBoxSquare(ADest, Point(0, 0), ASize, AState, AStateEx);

  // The Tickmark
  if (csfOn in AState) or (csfPartiallyOn in AState) then
    DrawTickmark(ADest, Point(lValue3, ASize.cy div 2 - GetMeasures(TCDCHECKBOX_SQUARE_HALF_HEIGHT)+lValue3), AState);

  // The text selection
  if csfHasFocus in AState then
    DrawFocusRect(ADest, Point(lSquareHeight+CDScale(4), 0),
      Size(ASize.cx-lSquareHeight-CDScale(4), ASize.cy));

  // Now the text
  ADest.Brush.Style := bsClear;
  ADest.Pen.Style := psClear;
  ADest.Font.Assign(AStateEx.Font);
  lTextHeight := ADest.TextHeight(cddTestStr);
  { 文字按"整个控件高度"居中，而不是按方块高度居中。方块固定 15 度量时两者
    一样；字体放大后文本比方块高，按方块居中会把文字顶到控件上边缘。 }
  lTextY := (ASize.cy - lTextHeight) div 2;
  lTextY := Max(0, lTextY - CDScale(1));

  CDTextOutSafe(ADest,lSquareHeight+CDScale(5), lTextY, AStateEx.Caption);
end;

procedure TCDDrawerCommon.DrawRadioButtonCircle(ADest: TCanvas;
  ADestPos: TPoint; ASize: TSize; AState: TCDControlState;
  AStateEx: TCDControlStateEx);
var
  lCircleHeight, lInner: Integer;
begin
  lCircleHeight := GetMeasures(TCDRADIOBUTTON_CIRCLE_HEIGHT);

  { 这里原来是一幅 11x11 的像素画，每个点都写死成 ADestPos.X+4 / +10 这样的
    坐标 —— 字体按屏幕密度放大之后圆圈还是 11 像素，看上去就是个压在文字
    左边的小黑点。改成按度量直接画椭圆，圆圈跟着 UI 缩放一起变大。 }
  ADest.Pen.Style := psSolid;
  ADest.Pen.Width := 1;
  ADest.Pen.Color := WIN2000_FRAME_DARK_GRAY;
  ADest.Brush.Style := bsSolid;
  ADest.Brush.Color := Palette.Window;
  ADest.Ellipse(ADestPos.X, ADestPos.Y,
    ADestPos.X + lCircleHeight, ADestPos.Y + lCircleHeight);

  // 内圈（选中状态）
  if csfOn in AState then
  begin
    lInner := lCircleHeight * 2 div 5;
    if lInner < 3 then lInner := 3;
    ADest.Pen.Style := psClear;
    ADest.Brush.Color := clBlack;
    ADest.Ellipse(ADestPos.X + (lCircleHeight - lInner) div 2,
      ADestPos.Y + (lCircleHeight - lInner) div 2,
      ADestPos.X + (lCircleHeight - lInner) div 2 + lInner,
      ADestPos.Y + (lCircleHeight - lInner) div 2 + lInner);
  end;

  ADest.Pen.Style := psSolid;
  ADest.Brush.Style := bsSolid;
end;

procedure TCDDrawerCommon.DrawRadioButton(ADest: TCanvas;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDControlStateEx);
var
  lColor: TColor;
  lCircleHeight, lCircleTop: Integer;
  lTextHeight, lTextY: Integer;
begin
  lCircleHeight := GetMeasures(TCDRADIOBUTTON_CIRCLE_HEIGHT);

  // Background
  lColor := AStateEx.ParentRGBColor;
  ADest.Brush.Color := lColor;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psClear;
  ADest.FillRect(0, 0, ASize.cx, ASize.cy);

  { The circle is a fixed-size glyph while the caption height follows the
    active face and DPI (on Wayland a 14pt CJK face measures 24px, far taller
    than the 15px circle). Align BOTH to the control's vertical centre line
    instead of pinning them to the same top edge: the circle ink centre and
    the text ink-box centre then coincide at ASize.cy/2 for any font size,
    DPI or face metrics, with no font-specific fudge factor.

    DrawRadioButtonCircle paints hard-coded pixel art in rows 0..10 of its
    15px measure cell; its ink centre is 5px below ADestPos.Y, NOT
    lCircleHeight/2 (7.5px). Centring the cell instead of the ink made the
    circle sit ~2.5px too high. Use the painted extent, which is a property
    of the glyph itself and independent of font, face and DPI. }
  lCircleTop := ASize.cy div 2 - lCircleHeight div 2;
  DrawRadioButtonCircle(ADest, Point(0, lCircleTop), ASize, AState, AStateEx);

  // The text selection
  if csfHasFocus in AState then
    DrawFocusRect(ADest, Point(lCircleHeight+CDScale(3), 0),
      Size(ASize.cx-lCircleHeight-CDScale(3), ASize.cy));

  // Now the text
  ADest.Brush.Style := bsClear;
  ADest.Font.Assign(AStateEx.Font);
  lTextHeight := ADest.TextHeight(cddTestStr);
  { CDTextOutSafe hands this Y to ExtTextOut as the TOP of the text cell;
    the renderer turns it into a baseline by adding the face ascent, so the
    ink box spans [lTextY, lTextY+lTextHeight]. Centering that box on the
    control centre keeps it aligned with the circle above. Allow negative
    values when the face is taller than the control. }
  lTextY := (ASize.cy - lTextHeight) div 2;
  CDTextOutSafe(ADest,lCircleHeight+CDScale(5), lTextY, AStateEx.Caption);
end;

procedure TCDDrawerCommon.DrawComboBox(ADest: TCanvas; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDEditStateEx);
var
  lBtn: TRect;
  lArrow: Integer;
begin
  { 箭头按钮以前画在编辑框的边框上（x = cx-cy，整块凸在右边），看上去像两个
    控件拼在一起。改成把按钮放进编辑框边框里面：编辑框按整宽画，按钮在内侧
    （上下各让开边框的 2px），箭头按按钮矩形居中。 }
  lBtn := Rect(ASize.CX - Min(ASize.CY, ASize.CX div 2) - 1, 2,
               ASize.CX - 2, ASize.CY - 2);
  if lBtn.Right <= lBtn.Left then
    lBtn := Rect(ASize.CX - 2, 2, ASize.CX - 2, ASize.CY - 2);

  AStateEx.RightTextMargin := ASize.CX - lBtn.Left;
  DrawEdit(ADest, ASize, AState, AStateEx);

  ADest.Brush.Color := WIN2000_BTNFACE;
  ADest.Brush.Style := bsSolid;
  ADest.FillRect(Bounds(lBtn.Left, lBtn.Top, lBtn.Right - lBtn.Left,
    lBtn.Bottom - lBtn.Top));
  if csfSunken in AStateEx.ExtraButtonState then
    DrawSunkenFrame(ADest, Point(lBtn.Left, lBtn.Top),
      Size(lBtn.Right - lBtn.Left, lBtn.Bottom - lBtn.Top))
  else
    DrawRaisedFrame(ADest, Point(lBtn.Left, lBtn.Top),
      Size(lBtn.Right - lBtn.Left, lBtn.Bottom - lBtn.Top));

  lArrow := CDScale(7);
  if lArrow < 4 then lArrow := 4;
  DrawArrow(ADest,
    Point(lBtn.Left + (lBtn.Right - lBtn.Left - lArrow) div 2,
          lBtn.Top + (lBtn.Bottom - lBtn.Top - lArrow) div 2),
    AStateEx.ExtraButtonState, lArrow);
end;

procedure TCDDrawerCommon.DrawScrollBar(ADest: TCanvas;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDPositionedCStateEx);
var
  lPos: TPoint;
  lSize: TSize;
  lArrowState: TCDControlState;
  lArrowSize: Integer;
  lArrowPos: TPoint;
  lTrough: Integer;

  { 箭头按按钮矩形居中。原实现写死 DrawArrow 的 +5 偏移、7px 大小，
    在 density>1 的屏幕上箭头贴左上角且偏小。这里用按钮短边算箭头尺寸
    （DrawArrow 默认 7px 是按 96dpi，故乘 CDUIScale），再按三角形的
    真实墨迹盒取中心 —— 三角形不是方框，按方框居中会偏上 / 偏左。 }
  procedure DrawCenteredArrow(AState: TCDControlState);
  begin
    CDArrowLayout(Rect(lPos.X, lPos.Y, lPos.X + lSize.cx, lPos.Y + lSize.cy),
      AState, CDScale(7), lArrowPos, lArrowSize);
    { csfSunken 的 +1 偏移由 DrawArrow 内部处理，此处不重复加。 }
    DrawArrow(ADest, lArrowPos, AState, lArrowSize);
  end;
begin
  // Background
  ADest.Brush.Color := WIN2000_SCROLLBAR_BACKGROUND;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := WIN2000_SCROLLBAR_BACKGROUND;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);

  // Left/Top button
  lPos := Point(0, 0);

  if csfHorizontal in AState then
    lSize := Size(GetMeasures(TCDSCROLLBAR_BUTTON_WIDTH), ASize.CY)
  else lSize := Size(ASize.CX, GetMeasures(TCDSCROLLBAR_BUTTON_WIDTH));

  ADest.Brush.Color := Palette.BtnFace;
  ADest.Brush.Style := bsSolid;
  ADest.Rectangle(Bounds(lPos.X, lPos.Y, lSize.cx, lSize.cy));
  if csfLeftArrow in AState then
  begin
    DrawSunkenFrame(ADest, lPos, lSize);
    lArrowState := [csfSunken];
  end
  else
  begin
    DrawRaisedFrame(ADest, lPos, lSize);
    lArrowState := [];
  end;

  if csfHorizontal in AState then
    DrawCenteredArrow([csfLeftArrow] + lArrowState)
  else DrawCenteredArrow([csfUpArrow] + lArrowState);

  // Right/Bottom button
  if csfHorizontal in AState then
    lPos.X := lPos.X+ASize.CX-GetMeasures(TCDSCROLLBAR_BUTTON_WIDTH)
  else
    lPos.Y := lPos.Y+ASize.CY-GetMeasures(TCDSCROLLBAR_BUTTON_WIDTH);
  ADest.Brush.Color := Palette.BtnFace;
  ADest.Brush.Style := bsSolid;
  ADest.Rectangle(Bounds(lPos.X, lPos.Y, lSize.cx, lSize.cy));
  if csfRightArrow in AState then
  begin
    DrawSunkenFrame(ADest, lPos, lSize);
    lArrowState := [csfSunken];
  end
  else
  begin
    DrawRaisedFrame(ADest, lPos, lSize);
    lArrowState := [];
  end;

  if csfHorizontal in AState then
    DrawCenteredArrow([csfRightArrow] + lArrowState)
  else DrawCenteredArrow([csfDownArrow] + lArrowState);

  // The slider
  lPos := Point(0, 0);
  if csfHorizontal in AState then
  begin
    lTrough := ASize.cx - GetMeasures(TCDSCROLLBAR_BUTTON_WIDTH) * 2;
    if lTrough < 0 then lTrough := 0;
    if AStateEx.FloatPageSize > 0 then lSize.cx := Round(
      AStateEx.FloatPageSize * lTrough);
    { FloatPageSize = PageSize / Range 可以 > 1（例如 DBGrid 的列总宽略小于
      客户区），此时按原公式算出的滑块会比滑槽还长，从按钮后面一直画到右端
      按钮上，把箭头整个盖掉 —— 表现就是"横滚动条右端箭头不见了"。命中测试
      （TCDScrollBar.MouseDown）早就有 ThumbSize > Trough 的钳位，绘制这里
      必须同步钳位，否则看到的位置和点到的位置不一致。 }
    if lSize.cx < 5 then lSize.cx := 5;
    if lSize.cx > lTrough then lSize.cx := lTrough;

    lPos.X := Round(GetMeasures(TCDSCROLLBAR_BUTTON_WIDTH)
      + AStateEx.FloatPos * (lTrough - lSize.cx));
  end
  else
  begin
    lTrough := ASize.cy - GetMeasures(TCDSCROLLBAR_BUTTON_WIDTH) * 2;
    if lTrough < 0 then lTrough := 0;
    if AStateEx.FloatPageSize > 0 then lSize.cy := Round(
      AStateEx.FloatPageSize * lTrough);
    if lSize.cy < 5 then lSize.cy := 5;
    if lSize.cy > lTrough then lSize.cy := lTrough;

    lPos.Y := Round(GetMeasures(TCDSCROLLBAR_BUTTON_WIDTH)
      + AStateEx.FloatPos * (lTrough - lSize.cy));
  end;
  ADest.Brush.Color := Palette.BtnFace;
  ADest.Brush.Style := bsSolid;
  ADest.Rectangle(Bounds(lPos.X, lPos.Y, lSize.cx, lSize.cy));
  DrawRaisedFrame(ADest, lPos, lSize);
end;

procedure TCDDrawerCommon.DrawGroupBox(ADest: TFPCustomCanvas;
  ADestPos: TPoint; ASize: TSize; AState: TCDControlState; AStateEx: TCDControlStateEx);
var
  FCaptionMiddle: integer = 0;
  lTextSize: TSize;
  lCaption: String;
begin
  { TCustomGroupBox straddles the caption with the top frame line: the line is
    drawn through the vertical middle of the glyph box. FCaptionMiddle is that
    middle, so it must come from the real text height of the active font. The
    previous code only asked a TCanvas for TextHeight and fell back to
    Font.Size div 2 elsewhere -- on the Wayland TLazCanvas that halved the
    point size instead of the pixel height (5 px for a 24 px caption), so the
    line cut through the bottom of the caption instead of its middle.
    TLazCanvas cannot measure it either: its font is a TFPEmptyFont, whose
    TextHeight raises. Ask the widgetset for the metric instead. }
  if Assigned(CDWLCaptionMiddleProc) then
    FCaptionMiddle := CDWLCaptionMiddleProc(Abs(AStateEx.Font.Height));
  if (FCaptionMiddle = 0) and (ADest is TCanvas) then
    FCaptionMiddle := (ADest as TCanvas).TextHeight(cddTestStr) div 2;
  if FCaptionMiddle = 0 then FCaptionMiddle := AStateEx.Font.Size div 2;
  if FCaptionMiddle = 0 then FCaptionMiddle := 5;

  // Background
  ADest.Brush.FPColor := AStateEx.FPParentRGBColor;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psSolid;
  ADest.Pen.FPColor := AStateEx.FPParentRGBColor;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);

  // frame
  ADest.Pen.FPColor := TColorToFPColor(WIN2000_FRAME_WHITE);
  ADest.Pen.Style := psSolid;
  ADest.Brush.Style := bsClear;
  ADest.Rectangle(Bounds(1, 1+FCaptionMiddle, ASize.cx-1, ASize.cy-1-FCaptionMiddle));
  ADest.Pen.FPColor := TColorToFPColor(WIN2000_FRAME_GRAY);
  ADest.Rectangle(Bounds(0, FCaptionMiddle, ASize.cx-1, ASize.cy-1-FCaptionMiddle));
  if ADest is TCanvas then
  begin
    (ADest as TCanvas).Pixels[0, ASize.cy-1] := WIN2000_FRAME_WHITE;
    (ADest as TCanvas).Pixels[ASize.cx-1, FCaptionMiddle] := WIN2000_FRAME_WHITE;
  end;

  // ToDo: Make the caption smaller if it is too big
  lCaption := AStateEx.Caption;
  if ADest is TCanvas then lTextSize := (ADest as TCanvas).TextExtent(lCaption)
  else lTextSize := Size(50, AStateEx.Font.Size);

  // fill the text background
  ADest.Brush.Style := bsSolid;
  ADest.Brush.FPColor := AStateEx.FPParentRGBColor;
  ADest.Pen.Style := psClear;
  ADest.Rectangle(Bounds(FCaptionMiddle, 0, lTextSize.cx+5, lTextSize.cy));

  // paint text
  ADest.Pen.Style := psClear;
  ADest.Brush.Style := bsClear;
  if ADest is TCanvas then CDTextOutSafe(ADest,FCaptionMiddle+3, 0, lCaption);
end;

procedure TCDDrawerCommon.DrawPanel(ADest: TCanvas; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDPanelStateEx);
var
  NextRectFactor: Integer = 0;
  ARect: TRect;
  lTextStyle: TTextStyle;
  lFullW, lFullH, lBevel: Integer;
begin
  lFullW := ASize.cx;
  lFullH := ASize.cy;

  ADest.Font.Assign(AStateEx.Font);

  // Background
  ADest.Brush.Color := Palette.BtnFace;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psClear;
  ADest.FillRect(0, 0, ASize.cx, ASize.cy);

  // The outter frame

  // if BevelOuter is set then draw a frame with BevelWidth
  if (AStateEx.BevelOuter <> bvNone) then
  begin
    NextRectFactor := AStateEx.BevelWidth;
    DrawFrame3d(ADest, Point(0, 0), ASize, AStateEx.BevelWidth, AStateEx.BevelOuter); // Note: Frame3D inflates ARect
  end;

  lBevel := NextRectFactor;

  ASize.cx := ASize.cx - NextRectFactor*2;
  ASize.cy := ASize.cy - NextRectFactor*2;

  // if BevelInner is set then skip the BorderWidth and draw a frame with BevelWidth
  if (AStateEx.BevelInner <> bvNone) then
    DrawFrame3d(ADest, Point(NextRectFactor, NextRectFactor), ASize, AStateEx.BevelWidth, AStateEx.BevelInner); // Note: Frame3D inflates ARect

  { 面板标题。上面那段是 Qt 时代留下的注释 —— 那时 TPanel 是原生窗口，标题
    由系统画；本后端 TPanel 自己什么都不画，标题只能在这里输出。LCL 的
    TPanel 默认左对齐、垂直居中，并向内让开 bevel 的宽度。 }
  if AStateEx.Caption <> '' then
  begin
    lTextStyle := ADest.TextStyle;
    lTextStyle.Alignment := taLeftJustify;
    lTextStyle.Layout := tlCenter;
    lTextStyle.Opaque := False;
    lTextStyle.Clipping := True;
    lTextStyle.SingleLine := True;
    ARect := Rect(lBevel + CDScale(6), lBevel,
      lFullW - lBevel, lFullH - lBevel);
    if not (csfEnabled in AState) then
    begin
      ADest.Font.Color := Palette.BtnHighlight;
      ADest.TextRect(ARect, ARect.Left + 1, ARect.Top, AStateEx.Caption, lTextStyle);
      ADest.Font.Color := Palette.BtnShadow;
    end;
    ADest.TextRect(ARect, ARect.Left, ARect.Top, AStateEx.Caption, lTextStyle);
  end;
end;

procedure TCDDrawerCommon.DrawStaticText(ADest: TCanvas;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDControlStateEx);
var
  lColor: TColor;
  lTextTop, lAccel, lCharLen, lX1, lX2, lUnderY: Integer;
  lCap: string;
begin
  // Background
  lColor := AStateEx.ParentRGBColor;
  ADest.Brush.Color := lColor;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psClear;
  ADest.FillRect(0, 0, ASize.cx, ASize.cy);

  if AStateEx.Caption = '' then Exit;

  { Popup-menu entries and combobox rows are TStaticText too, so '&' must be
    honoured here: strip the marker and underline the letter it marks. }
  lCap := AStateEx.Caption;
  lAccel := DeleteAmpersands(lCap);

  // Now the text
  ADest.Brush.Style := bsClear;
  ADest.Font.Assign(AStateEx.Font);
  { A TStaticText is not always a one-line label fitted to its caption: the
    popup-menu entries and the combobox drop-down are TStaticText controls
    stretched to the full row height. Win32 centres static text vertically
    inside its rectangle, and so does this drawer -- pinning the caption to
    y = 0 leaves the glyphs hanging under the top edge of a tall row. }
  lTextTop := (ASize.cy - ADest.TextHeight(lCap)) div 2;
  if lTextTop < 0 then
    lTextTop := 0;
  CDTextOutSafe(ADest, 0, lTextTop, lCap);

  if (lAccel > 0) and (lAccel <= Length(lCap)) then
  begin
    lCharLen := 1;
    if Byte(lCap[lAccel]) >= $F0 then lCharLen := 4
    else if Byte(lCap[lAccel]) >= $E0 then lCharLen := 3
    else if Byte(lCap[lAccel]) >= $C0 then lCharLen := 2;
    lX1 := ADest.TextWidth(Copy(lCap, 1, lAccel - 1));
    lX2 := ADest.TextWidth(Copy(lCap, 1, lAccel - 1 + lCharLen));
    lUnderY := lTextTop + ADest.TextHeight(lCap) - 2;
    ADest.Pen.Style := psSolid;
    ADest.Pen.Mode := pmCopy;
    ADest.Pen.Color := ADest.Font.Color;
    ADest.Line(lX1, lUnderY, lX2, lUnderY);
  end;
end;

procedure TCDDrawerCommon.DrawTrackBar(ADest: TCanvas;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDPositionedCStateEx);
var
  StepsCount, i: Integer;
  lTickmarkLeft, lTickmarkTop: integer; // for drawing the decorative bars
  CDBarSpacing: Integer;
  pStepWidth, lTickmarkLeftFloat: Double;
  lPoint: TPoint;
  lSize, lMeasureSize: TSize;
  lValue5, lValue11: Integer;
begin
  lValue5 := DPIAdjustment(5);
  lValue11 := DPIAdjustment(11);
  // The orientation i
  if csfHorizontal in AState then lMeasureSize := ASize
  else lMeasureSize := Size(ASize.CY, ASize.CX);

  CDBarSpacing := GetMeasures(TCDTRACKBAR_LEFT_SPACING) + GetMeasures(TCDTRACKBAR_RIGHT_SPACING);

  // Preparations
  StepsCount := AStateEx.PosCount;
  if StepsCount > 0 then pStepWidth := (lMeasureSize.cx - CDBarSpacing) / (StepsCount-1)
  else pStepWidth := 0.0;

  // Background

  ADest.Brush.Color := AStateEx.ParentRGBColor;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := AStateEx.ParentRGBColor;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);

  // Draws the frame and its inner white area
  if csfHorizontal in AState then
  begin
    lPoint := Point(GetMeasures(TCDTRACKBAR_LEFT_SPACING),
       GetMeasures(TCDTRACKBAR_TOP_SPACING));
    lSize := Size(ASize.CX - CDBarSpacing, GetMeasures(TCDTRACKBAR_FRAME_HEIGHT));
  end
  else
  begin
    lPoint := Point(GetMeasures(TCDTRACKBAR_TOP_SPACING),
       GetMeasures(TCDTRACKBAR_LEFT_SPACING));
    lSize := Size(GetMeasures(TCDTRACKBAR_FRAME_HEIGHT), ASize.CY - CDBarSpacing);
  end;
  ADest.Brush.Color := Palette.Window;
  ADest.Pen.Style := psClear;
  ADest.Rectangle(Bounds(lPoint.X, lPoint.Y, lSize.cx, lSize.cy));
  DrawSunkenFrame(ADest, lPoint, lSize);

  // Draws the tickmarks and also the slider button
  lTickmarkLeft := GetMeasures(TCDTRACKBAR_LEFT_SPACING);
  lTickmarkLeftFloat := lTickmarkLeft;
  lTickmarkTop := GetMeasures(TCDTRACKBAR_TOP_SPACING) + GetMeasures(TCDTRACKBAR_FRAME_HEIGHT)+5;
  ADest.Pen.Style := psSolid;
  for i := 0 to StepsCount - 1 do
  begin
    { DrawSlider leaves Pen.Style = psClear, so restore it for every tick;
      otherwise all ticks after the thumb become invisible. Use the live
      palette text colour: clBlack ticks vanish on the dark scheme. }
    ADest.Pen.Style := psSolid;
    ADest.Pen.Color := Palette.WindowText;
    if csfHorizontal in AState then
      ADest.Line(lTickmarkLeft, lTickmarkTop, lTickmarkLeft, lTickmarkTop+3)
    else
      ADest.Line(lTickmarkTop, lTickmarkLeft, lTickmarkTop+3, lTickmarkLeft);

    // Draw the slider
    if i = AStateEx.Position then
      DrawSlider(ADest,
        Point(lTickmarkLeft-lValue5, GetMeasures(TCDTRACKBAR_TOP_SPACING)-2),
        Size(lValue11, GetMeasures(TCDTRACKBAR_FRAME_HEIGHT)+lValue5), AState);

    lTickmarkLeftFloat := lTickmarkLeftFloat + pStepWidth;
    lTickmarkLeft := Round(lTickmarkLeftFloat);
  end;

  // Draw the focus
  if csfHasFocus in AState then
    DrawFocusRect(ADest,
      Point(1, 1),
      Size(ASize.CX - 2, ASize.CY - 2));
end;

// Felipe: Smooth=False is not supported for now
procedure TCDDrawerCommon.DrawProgressBar(ADest: TCanvas;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDProgressBarStateEx);
var
  lProgPos, lProgMult: TPoint;
  lProgSize: TSize;
  lProgWidth: Integer;
begin
  // Inside area, there is no background because the control occupies the entire area
  ADest.Brush.Color := WIN2000_BTNFACE;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psClear;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);

  // The Frame
  DrawShallowSunkenFrame(ADest, Point(0, 0), ASize);

  // Preparations to have 1 code for all orientations
  lProgSize := Size(ASize.cx-4, ASize.cy-4);
  if csfHorizontal in AState then
  begin
    lProgPos := Point(2, 2);
    lProgMult := Point(1, 0);
    lProgWidth := lProgSize.cx;
  end
  else if csfVertical in AState then
  begin
    lProgPos := Point(2, ASize.cy-2);
    lProgMult := Point(0, -1);
    lProgWidth := lProgSize.cy;
  end else if csfRightToLeft in AState then
  begin
    lProgPos := Point(ASize.cx-2, 2);
    lProgMult := Point(-1, 0);
    lProgWidth := lProgSize.cx;
  end
  else
  begin
    lProgPos := Point(2, 2);
    lProgMult := Point(0, 1);
    lProgWidth := lProgSize.cy;
  end;
  lProgWidth := Round(lProgWidth * AStateEx.PercentPosition);

  // Draws the filling
  ADest.Pen.Color := WIN2000_PROGRESSBAR_BLUE;
  ADest.Pen.Style := psSolid;
  ADest.Brush.Color := WIN2000_PROGRESSBAR_BLUE;
  ADest.Brush.Style := bsSolid;
  ADest.Rectangle(
    lProgPos.X,
    lProgPos.Y,
    lProgPos.X+lProgWidth*lProgMult.X+lProgSize.cx*Abs(lProgMult.Y),
    lProgPos.Y+lProgWidth*lProgMult.Y+lProgSize.cy*Abs(lProgMult.X));
end;

procedure TCDDrawerCommon.DrawListBox(ADest: TCanvas; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDListBoxStateEx);
var
  LineHeight, ContentH, VisCount, i, ItemY, ItemIdx: Integer;
  HasFocus, Selected: Boolean;
  TextColor, BgColor, SelBg, SelFg: TColor;
begin
  { Background. The control's own .Color (if set) takes precedence over
    the palette window colour, matching how Win2000 list boxes feel. }
  BgColor := AStateEx.RGBColor;
  if BgColor = clDefault then BgColor := Palette.Window;
  ADest.Brush.Color := BgColor;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style   := psClear;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);

  { Draw the same sunken frame used by TCDEdit. }
  DrawSunkenFrame(ADest, Point(0, 0), ASize);

  { Text + selection. AStateEx.Items / Selected are nil-safe -- the LCL
    can call us before TCDListBox.Create has finished if a paint
    arrives during construction. }
  if AStateEx.Items = nil then Exit;

  ADest.Font.Assign(AStateEx.Font);
  ADest.Brush.Style := bsClear;

  if AStateEx.ItemHeight > 0 then LineHeight := AStateEx.ItemHeight
  else
  begin
    LineHeight := ADest.TextHeight('Wg') + DPIAdjustment(2);
    if LineHeight < DPIAdjustment(14) then LineHeight := DPIAdjustment(14);
  end;

  ContentH := ASize.cy - DPIAdjustment(4);  { sunken frame top + bottom }
  VisCount := ContentH div LineHeight;
  if VisCount < 1 then VisCount := 1;
  AStateEx.FullyVisibleCount := VisCount;

  HasFocus := csfHasFocus in AState;
  TextColor := Palette.WindowText;
  if HasFocus then
  begin
    SelBg := Palette.Highlight;        { typically blue }
    SelFg := Palette.HighlightText;    { typically white }
  end
  else
  begin
    { Inactive selection: light-grey band, dark text. Has to stay
      different from BgColor so the user sees what's selected even
      when focus is on another control (matches Win32 / Qt behaviour). }
    SelBg := $C0C0C0;
    SelFg := Palette.WindowText;
  end;

  for i := 0 to VisCount do        { +1 to render the partial bottom row }
  begin
    ItemIdx := AStateEx.TopIndex + i;
    if (ItemIdx < 0) or (ItemIdx >= AStateEx.Items.Count) then Continue;
    ItemY := DPIAdjustment(2) + i * LineHeight;
    { 只画完整可见的行。最后那半行的文字会越过内框、压在边框上（用户反馈
      "列表底部文字越界"）。本想用画布裁剪解决，但本后端的 IntersectClipRect
      是空实现，ClipRect 不生效，所以直接不画不完整的行。 }
    if ItemY + LineHeight > ASize.cy - DPIAdjustment(2) then Break;

    Selected := False;
    if (AStateEx.Selected <> nil) and (ItemIdx < AStateEx.Selected.Size) then
      Selected := AStateEx.Selected[ItemIdx];

    if Selected then
    begin
      ADest.Brush.Color := SelBg;
      ADest.Brush.Style := bsSolid;
      ADest.Pen.Style   := psClear;
      ADest.FillRect(Bounds(DPIAdjustment(2), ItemY,
        ASize.cx - DPIAdjustment(4), LineHeight));
      ADest.Brush.Style := bsClear;
      ADest.Font.Color  := SelFg;
    end
    else
      ADest.Font.Color := TextColor;

    CDTextOutSafe(ADest,DPIAdjustment(4), ItemY + DPIAdjustment(1),
                  AStateEx.Items.Strings[ItemIdx]);

    { Focus rect on the current item (ItemIndex) when the listbox is
      focused. Subtle dotted-style border so users can see "this is
      where keyboard input is going". }
    if HasFocus and (ItemIdx = AStateEx.ItemIndex) then
    begin
      ADest.Pen.Color := Palette.WindowText;
      ADest.Pen.Style := psDot;
      ADest.Brush.Style := bsClear;
      ADest.Rectangle(DPIAdjustment(2), ItemY,
        ASize.cx - DPIAdjustment(4), ItemY + LineHeight);
      ADest.Pen.Style := psSolid;
    end;
  end;
end;

procedure TCDDrawerCommon.DrawCheckListBox(ADest: TCanvas; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDCheckListBoxStateEx);
var
  LineHeight, ContentH, VisCount, i, ItemY, ItemIdx, TextX: Integer;
  CheckW, CheckSquareSize, CheckSquareX, CheckSquareY: Integer;
  HasFocus, Selected, IsHeader, IsEnabled: Boolean;
  TextColor, BgColor, SelBg, SelFg: TColor;
  ItemState: TCheckBoxState;
  Pad1, Pad2, Pad4: Integer;
begin
  Pad1 := DPIAdjustment(1);
  Pad2 := DPIAdjustment(2);
  Pad4 := DPIAdjustment(4);

  BgColor := AStateEx.RGBColor;
  if BgColor = clDefault then BgColor := Palette.Window;
  ADest.Brush.Color := BgColor;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style   := psClear;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);

  DrawSunkenFrame(ADest, Point(0, 0), ASize);

  if AStateEx.Items = nil then Exit;

  ADest.Font.Assign(AStateEx.Font);
  ADest.Brush.Style := bsClear;

  if AStateEx.ItemHeight > 0 then LineHeight := AStateEx.ItemHeight
  else
  begin
    LineHeight := ADest.TextHeight('Wg') + Pad2;
    if LineHeight < DPIAdjustment(14) then LineHeight := DPIAdjustment(14);
  end;

  ContentH := ASize.cy - 2 * Pad2;
  VisCount := ContentH div LineHeight;
  if VisCount < 1 then VisCount := 1;
  AStateEx.FullyVisibleCount := VisCount;

  CheckW := AStateEx.CheckWidth;
  if CheckW <= 0 then CheckW := GetMeasures(TCDCHECKBOX_SQUARE_HEIGHT) + DPIAdjustment(6);
  CheckSquareSize := GetMeasures(TCDCHECKBOX_SQUARE_HEIGHT);

  HasFocus := csfHasFocus in AState;
  TextColor := Palette.WindowText;
  if HasFocus then
  begin
    SelBg := Palette.Highlight;
    SelFg := Palette.HighlightText;
  end
  else
  begin
    SelBg := $C0C0C0;
    SelFg := Palette.WindowText;
  end;

  for i := 0 to VisCount do
  begin
    ItemIdx := AStateEx.TopIndex + i;
    if (ItemIdx < 0) or (ItemIdx >= AStateEx.Items.Count) then Continue;
    ItemY := Pad2 + i * LineHeight;
    { 同 DrawListBox：只画完整可见的行，避免文字越出内框。 }
    if ItemY + LineHeight > ASize.cy - Pad2 then Break;

    Selected := False;
    if (AStateEx.Selected <> nil) and (ItemIdx < AStateEx.Selected.Size) then
      Selected := AStateEx.Selected[ItemIdx];

    IsHeader := (ItemIdx < Length(AStateEx.Header)) and AStateEx.Header[ItemIdx];
    IsEnabled := (ItemIdx >= Length(AStateEx.ItemEnabled)) or AStateEx.ItemEnabled[ItemIdx];
    if ItemIdx < Length(AStateEx.States) then ItemState := AStateEx.States[ItemIdx]
    else ItemState := cbUnchecked;

    if IsHeader then
    begin
      { Headers occupy the full row, no checkbox column. }
      ADest.Brush.Color := AStateEx.HeaderBackgroundColor;
      ADest.Brush.Style := bsSolid;
      ADest.Pen.Style   := psClear;
      ADest.FillRect(Bounds(Pad2, ItemY, ASize.cx - 2 * Pad2, LineHeight));
      ADest.Brush.Style := bsClear;
      ADest.Font.Color  := AStateEx.HeaderColor;
      CDTextOutSafe(ADest,Pad4, ItemY + Pad1, AStateEx.Items.Strings[ItemIdx]);
      Continue;
    end;

    if Selected then
    begin
      ADest.Brush.Color := SelBg;
      ADest.Brush.Style := bsSolid;
      ADest.Pen.Style   := psClear;
      ADest.FillRect(Bounds(Pad2 + CheckW, ItemY,
        ASize.cx - 2 * Pad2 - CheckW, LineHeight));
      ADest.Brush.Style := bsClear;
      ADest.Font.Color  := SelFg;
    end
    else
    begin
      if IsEnabled then ADest.Font.Color := TextColor
      else              ADest.Font.Color := Palette.GrayText;
    end;

    { Checkbox square at left of the row. Centred vertically within the
      row. Same look as TCDCheckBox: sunken frame + tickmark. }
    CheckSquareX := Pad4;
    CheckSquareY := ItemY + (LineHeight - CheckSquareSize) div 2;

    if IsFlatStyle then
    begin
      { 扁平样式下勾选框与 TCDCheckBox 保持一致：选中时 accent 填充，
        勾由 TCDDrawerFlat.DrawTickmark 用 FLAT_FACE 画出（白勾压 accent）。
        原来一律画白底 + sunken frame，白底上再画白勾 —— 浅色主题下勾和
        底色几乎同色，看起来"没有勾"，点它当然也像没反应。 }
      ADest.Pen.Style := psSolid;
      ADest.Brush.Style := bsSolid;
      if ItemState = cbUnchecked then
      begin
        ADest.Pen.Color := Palette.WindowFrame;   { flat: FLAT_BORDER }
        ADest.Brush.Color := Palette.Window;      { flat: FLAT_FACE }
      end
      else
      begin
        ADest.Pen.Color := Palette.Highlight;     { flat: FLAT_ACCENT }
        ADest.Brush.Color := Palette.Highlight;
      end;
      ADest.Rectangle(Bounds(CheckSquareX, CheckSquareY,
        CheckSquareSize, CheckSquareSize));
      if ItemState <> cbUnchecked then
        DrawTickmark(ADest, Point(CheckSquareX + DPIAdjustment(3),
          CheckSquareY + DPIAdjustment(3)), AState);
    end
    else
    begin
      ADest.Brush.Style := bsSolid;
      ADest.Pen.Style   := psClear;
      if ItemState = cbGrayed then ADest.Brush.Color := WIN2000_LIGHTGRAY_BACKGROUND
      else if not IsEnabled    then ADest.Brush.Color := Palette.BtnFace
      else                          ADest.Brush.Color := Palette.Window;
      ADest.Rectangle(Bounds(CheckSquareX, CheckSquareY,
        CheckSquareSize, CheckSquareSize));
      DrawSunkenFrame(ADest, Point(CheckSquareX, CheckSquareY),
        Size(CheckSquareSize, CheckSquareSize));

      if ItemState in [cbChecked, cbGrayed] then
        DrawTickmark(ADest, Point(CheckSquareX + DPIAdjustment(3),
          CheckSquareY + DPIAdjustment(3)), AState);
    end;

    ADest.Brush.Style := bsClear;
    TextX := Pad4 + CheckW;
    CDTextOutSafe(ADest,TextX, ItemY + Pad1, AStateEx.Items.Strings[ItemIdx]);

    if HasFocus and (ItemIdx = AStateEx.ItemIndex) then
    begin
      ADest.Pen.Color := Palette.WindowText;
      ADest.Pen.Style := psDot;
      ADest.Brush.Style := bsClear;
      ADest.Rectangle(Pad2 + CheckW, ItemY, ASize.cx - 2 * Pad2,
        ItemY + LineHeight);
      ADest.Pen.Style := psSolid;
    end;
  end;
end;

procedure TCDDrawerCommon.DrawStatusBar(ADest: TCanvas; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDStatusBarStateEx);
var
  Pad1, Pad2, Pad4, TopBorder: Integer;
  Panel: TStatusPanel;
  i, X, RemainingWidth, AutoCount, AutoSlice, PanelW: Integer;

  procedure DrawPanelBevel(BX, BY, BW, BH: Integer; Bevel: TStatusPanelBevel);
  begin
    case Bevel of
      pbLowered:
        begin
          ADest.Pen.Style := psSolid;
          ADest.Pen.Color := Palette.BtnShadow;
          ADest.Line(BX, BY, BX + BW - 1, BY);
          ADest.Line(BX, BY, BX, BY + BH - 1);
          ADest.Pen.Color := Palette.BtnHighlight;
          ADest.Line(BX + BW - 1, BY, BX + BW - 1, BY + BH);
          ADest.Line(BX, BY + BH - 1, BX + BW, BY + BH - 1);
        end;
      pbRaised:
        begin
          ADest.Pen.Style := psSolid;
          ADest.Pen.Color := Palette.BtnHighlight;
          ADest.Line(BX, BY, BX + BW - 1, BY);
          ADest.Line(BX, BY, BX, BY + BH - 1);
          ADest.Pen.Color := Palette.BtnShadow;
          ADest.Line(BX + BW - 1, BY, BX + BW - 1, BY + BH);
          ADest.Line(BX, BY + BH - 1, BX + BW, BY + BH - 1);
        end;
    end;
  end;

  procedure DrawPanelText(TX, TY, TW, TH: Integer;
    const AText: TCaption; AAlign: TAlignment);
  var
    TextX, TextY, TextW: Integer;
  begin
    if AText = '' then Exit;
    ADest.Brush.Style := bsClear;
    ADest.Font.Color := Palette.WindowText;
    TextW := ADest.TextWidth(AText);
    case AAlign of
      taCenter:       TextX := TX + (TW - TextW) div 2;
      taRightJustify: TextX := TX + TW - TextW - Pad4;
    else
      TextX := TX + Pad4;
    end;
    { 垂直居中：状态栏高度由用户给（常见 40+dp），按顶部对齐会顶在边线上，
      下面空一大块。Win32 的 TStatusPanel 也是垂直居中。 }
    TextY := TY + (TH - ADest.TextHeight(AText)) div 2;
    if TextY < TY + Pad1 then TextY := TY + Pad1;
    ADest.TextRect(Bounds(TX + Pad2, TY + Pad1, TW - 2 * Pad2, TH - 2 * Pad1),
                   TextX, TextY, AText);
  end;

begin
  { All padding measured in DPIAdjustment units so the bar scales with
    the DPI -- same pattern as DrawCheckBox / DrawTickmark. }
  Pad1 := DPIAdjustment(1);
  Pad2 := DPIAdjustment(2);
  Pad4 := DPIAdjustment(4);

  { Background. clDefault 先解析成 BtnFace 再交给画布：TLazCanvas 的
    Brush.Color 会把 clDefault 当成普通颜色，填出来是白色，状态栏就跟
    页面背景混在一起，看不出是条。 }
  if AStateEx.RGBColor = clDefault then
    ADest.Brush.Color := Palette.BtnFace
  else
    ADest.Brush.Color := AStateEx.RGBColor;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style   := psClear;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);

  { Sunken top edge so the bar reads as separated from the form above
    it (matches Win32 / GTK look). One DPI-adjusted line per shadow /
    highlight side. }
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := Palette.BtnShadow;
  ADest.Line(0, 0, ASize.cx, 0);
  ADest.Pen.Color := Palette.BtnHighlight;
  ADest.Line(0, Pad1, ASize.cx, Pad1);

  { 左/右/下三边。Win32 上状态栏贴着窗体底边，这三边看不见；本后端里
    它常常放在页面面板内，只有一条顶边时看起来就是一行字。 }
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := Palette.BtnShadow;
  ADest.Line(0, 0, 0, ASize.cy - 1);
  ADest.Pen.Color := Palette.BtnHighlight;
  ADest.Line(ASize.cx - 1, 0, ASize.cx - 1, ASize.cy - 1);
  ADest.Line(1, ASize.cy - 1, ASize.cx - 1, ASize.cy - 1);

  ADest.Font.Assign(AStateEx.Font);

  TopBorder := Pad2;

  if AStateEx.SimplePanel or (AStateEx.Panels = nil)
     or (AStateEx.Panels.Count = 0) then
  begin
    DrawPanelText(0, TopBorder, ASize.cx, ASize.cy - TopBorder,
      AStateEx.SimpleText, taLeftJustify);
    Exit;
  end;

  { Distribute width: panels with Width > 0 keep their width, panels
    with Width = 0 (the LCL default for the last panel) split the
    remainder evenly. Matches Win32 TStatusBar layout. }
  RemainingWidth := ASize.cx;
  AutoCount := 0;
  for i := 0 to AStateEx.Panels.Count - 1 do
  begin
    Panel := TStatusPanel(AStateEx.Panels.Items[i]);
    if Panel.Width > 0 then Dec(RemainingWidth, Panel.Width)
    else Inc(AutoCount);
  end;
  if AutoCount > 0 then
  begin
    if RemainingWidth < AutoCount then RemainingWidth := AutoCount;
    AutoSlice := RemainingWidth div AutoCount;
  end
  else
    AutoSlice := 0;

  X := 0;
  for i := 0 to AStateEx.Panels.Count - 1 do
  begin
    Panel := TStatusPanel(AStateEx.Panels.Items[i]);
    if Panel.Width > 0 then PanelW := Panel.Width
    else                    PanelW := AutoSlice;
    if i = AStateEx.Panels.Count - 1 then
      PanelW := ASize.cx - X;       { last panel absorbs rounding }
    if PanelW < 1 then PanelW := 1;

    DrawPanelBevel(X, TopBorder, PanelW, ASize.cy - TopBorder, Panel.Bevel);
    DrawPanelText (X, TopBorder, PanelW, ASize.cy - TopBorder,
                   Panel.Text, Panel.Alignment);
    Inc(X, PanelW);
  end;
end;

procedure TCDDrawerCommon.DrawListView(ADest: TCanvas;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDListViewStateEx);
begin
  // Inside area, there is no background because the control occupies the entire area
  ADest.Brush.Color := Palette.Window;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psClear;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);

  // The frame
  DrawSunkenFrame(ADest, Point(0, 0), ASize);

  // The contents depend on the view style
  case AStateEx.ViewStyle of
  vsReport: DrawReportListView(ADest, Point(0, 0), ASize, AState, AStateEx);
  end;
end;

procedure TCDDrawerCommon.DrawReportListView(ADest: TCanvas; ADestPos: TPoint;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDListViewStateEx);
var
  lColumn: TListColumn;
  i, j: Integer;
  lCurPos: TPoint;
  lItemSize: TSize;
  lItemCount: Integer;
  lCurItem: TCDListItems;
begin
  lCurPos := Point(2, 2);
  lItemCount := AStateEx.Items.GetItemCount();

  // i is an column zero-based index
  for i := AStateEx.FirstVisibleColumn to AStateEx.Columns.Count-1 do
  begin
    lColumn := AStateEx.Columns[i];
    lCurPos.Y := 2;

    // get the column width
    if lColumn.AutoSize then
    begin
      lItemSize.cx := ADest.GetTextWidth(lColumn.Caption)
        + GetMeasures(TCDLISTVIEW_COLUMN_LEFT_SPACING)
        + GetMeasures(TCDLISTVIEW_COLUMN_RIGHT_SPACING);
      if (lColumn.MinWidth > 0) and (lItemSize.cx < lColumn.MinWidth) then lItemSize.cx := lColumn.MinWidth
      else if (lColumn.MaxWidth > 0) and (lItemSize.cx > lColumn.MaxWidth) then lItemSize.cx := lColumn.MaxWidth;
    end
    else lItemSize.cx := lColumn.Width;

    // line height measure
    lItemSize.cy := ADest.TextHeight(cddTestStr)
      + GetMeasures(TCDLISTVIEW_LINE_TOP_SPACING)
      + GetMeasures(TCDLISTVIEW_LINE_BOTTOM_SPACING);

    // Draw the column header
    if AStateEx.ShowColumnHeader then
    begin
      // Foreground
      ADest.Brush.Style := bsSolid;
      ADest.Brush.Color := Palette.BtnFace; // WIN2000_BTNFACE
      ADest.Pen.Style := psClear;
      ADest.FillRect(Bounds(lCurPos.X, lCurPos.Y, lItemSize.cx, lItemSize.cy));

      // Frame
      DrawRaisedFrame(ADest, lCurPos, lItemSize);

      // The caption
      ADest.Brush.Style := bsClear;
      ADest.Pen.Style := psClear;
      CDTextOutSafe(ADest,
        lCurPos.X+GetMeasures(TCDLISTVIEW_COLUMN_TEXT_LEFT_SPACING),
        lCurPos.Y+GetMeasures(TCDLISTVIEW_LINE_TOP_SPACING),
        lColumn.Caption);

      Inc(lCurPos.Y, lItemSize.cy);
    end;

    // j is a zero-based index for lines, ignoring the header
    // Draw all items until we get out of the visible area
    for j := 0 to lItemCount-1 do
    begin
      lCurItem := nil;
      if i = 0 then lCurItem := AStateEx.Items.GetItem(j)
      else if AStateEx.Items.GetItem(j).GetItemCount >= i then
        lCurItem := AStateEx.Items.GetItem(j).GetItem(i-1);

      if lCurItem = nil then Continue;

      // Draw the item
      DrawReportListViewItem(ADest, lCurPos, lItemSize, lCurItem, AState, AStateEx);

      Inc(lCurPos.Y, lItemSize.CY);
    end;

    Inc(lCurPos.X, lItemSize.CX);
  end;
end;

procedure TCDDrawerCommon.DrawReportListViewItem(ADest: TCanvas;
  ADestPos: TPoint; ASize: TSize; ACurItem: TCDListItems; AState: TCDControlState;
  AStateEx: TCDListViewStateEx);
begin
  ADest.Brush.Style := bsClear;
  ADest.Pen.Style := psClear;
  CDTextOutSafe(ADest,
    ADestPos.X+GetMeasures(TCDLISTVIEW_COLUMN_TEXT_LEFT_SPACING),
    ADestPos.Y+GetMeasures(TCDLISTVIEW_LINE_TOP_SPACING),
    ACurItem.Caption);
end;

procedure TCDDrawerCommon.DrawToolBar(ADest: TCanvas; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDToolBarStateEx);
var
  lX, lY, lX2: Integer;
  lItemSize: TSize;
  i: Integer;
  lCurItem: TCDToolBarItem;
  lItemState: TCDControlState = [];
begin
  // Background
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := AStateEx.ParentRGBColor;
  ADest.Brush.Style := bsSolid;
  ADest.Brush.Color := AStateEx.ParentRGBColor;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);
  if AStateEx.Font <> nil then ADest.Font.Assign(AStateEx.Font);

  // Items
  lX := GetMeasures(TCDTOOLBAR_ITEM_SPACING);
  lY := GetMeasures(TCDTOOLBAR_ITEM_SPACING);
  lItemSize.CY := AStateEx.ToolBarHeight - GetMeasures(TCDTOOLBAR_ITEM_SPACING) * 2;
  for i := 0 to AStateEx.Items.Count-1 do
  begin
    lCurItem := TCDToolBarItem(AStateEx.Items[i]);

    // make space for the arrow if necessary
    if lCurItem.Kind = tikDropDownButton then
      lItemSize.CX := lCurItem.Width - GetMeasures(TCDTOOLBAR_ITEM_ARROW_RESERVED_WIDTH)
    else
      lItemSize.CX := lCurItem.Width;

    lCurItem.SubpartKind := tiskMain;
    DrawToolBarItem(ADest, lItemSize, lCurItem, lX, lY, lCurItem.State, AStateEx);

    if lCurItem.Kind = tikDropDownButton then
    begin
      lCurItem.SubpartKind := tiskArrow;
      lX2 := lX + lCurItem.Width - GetMeasures(TCDTOOLBAR_ITEM_ARROW_RESERVED_WIDTH);
      lItemSize.CX := GetMeasures(TCDTOOLBAR_ITEM_ARROW_RESERVED_WIDTH);
      DrawToolBarItem(ADest, lItemSize, lCurItem, lX2, lY, lCurItem.State, AStateEx);
    end;

    lX := lX + lCurItem.Width;
  end;
end;

procedure TCDDrawerCommon.DrawToolBarItem(ADest: TCanvas; ASize: TSize;
  ACurItem: TCDToolBarItem; AX, AY: Integer; AState: TCDControlState; AStateEx: TCDToolBarStateEx);
var
  lX, lY1, lY2: Integer;

  procedure DrawToolBarItemBorder();
  begin
    ADest.Pen.Style := psSolid;
    ADest.Pen.Color := $AFAFAF;
    ADest.Brush.Style := bsClear;
    ADest.Rectangle(Bounds(AX, AY, ASize.cx, ASize.cy));
  end;

begin
  // tikDivider is centralized, tikSeparator is left-aligned
  case ACurItem.Kind of
  tikSeparator, tikDivider:
  begin
    lX := AX;
    if ACurItem.Kind = tikDivider then
      lX := AX + ASize.CX div 2 - 1;

    lY1 := AY;
    lY2 := AY+ASize.CY;

    ADest.Pen.Style := psSolid;
    ADest.Pen.Color := $DCDEE1;
    ADest.Line(lX+1, lY1, lX+1, lY2);
    ADest.Line(lX+3, lY1, lX+3, lY2);
    ADest.Pen.Style := psSolid;
    ADest.Pen.Color := $93979E;
    ADest.Line(lX+2, lY1, lX+2, lY2);
  end;
  tikButton, tikCheckButton, tikDropDownButton:
  begin
    if ACurItem.SubpartKind = tiskArrow then
    begin
      // Centralize the arrow in the available space
      lX := AX + ASize.CX div 2 - GetMeasures(TCDTOOLBAR_ITEM_ARROW_WIDTH) div 2;
      lY1 := AY + ASize.CY div 2 - GetMeasures(TCDTOOLBAR_ITEM_ARROW_WIDTH) div 2;
      DrawArrow(ADest, Point(lX, lY1), [csfDownArrow], GetMeasures(TCDTOOLBAR_ITEM_ARROW_WIDTH));
      Exit;
    end;

    if csfSunken in AState then
    begin
      ADest.GradientFill(Bounds(AX, AY, ASize.CX, ASize.CY),
        $C4C4C4, $DBDBDB, gdVertical);
      DrawToolBarItemBorder();
    end
    else if csfMouseOver in AState then
    begin
      ADest.GradientFill(Bounds(AX, AY, ASize.CX, ASize.CY),
        $E3E3E3, $F7F7F7, gdVertical);
      DrawToolBarItemBorder();
    end;

    { LCL 的 TToolButton 是 TGraphicControl，自己不画任何像素；不在这里
      写标题的话工具栏按钮就是完全空白的。 }
    if AStateEx.ShowCaptions and (ACurItem.Caption <> '') then
    begin
      ADest.Brush.Style := bsClear;
      ADest.Font.Color := clBtnText;
      ADest.TextRect(Bounds(AX, AY, ASize.cx, ASize.cy),
        AX + (ASize.cx - ADest.TextWidth(ACurItem.Caption)) div 2,
        AY + (ASize.cy - ADest.TextHeight(ACurItem.Caption)) div 2,
        ACurItem.Caption);
    end;
  end;
  end;
end;

procedure TCDDrawerCommon.DrawCTabControl(ADest: TCanvas;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDCTabControlStateEx);
begin
  // Background
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := AStateEx.ParentRGBColor;
  ADest.Brush.Style := bsSolid;
  ADest.Brush.Color := AStateEx.ParentRGBColor;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);

  { Classic Windows fills the tab strip with the display-area color so the
    white top frame line becomes part of one continuous surface with the
    page below. Keeping the parent color here makes that isolated white
    line nearly invisible on light form backgrounds (GNOME f4f5f6), which
    reads as a missing border along the top of the control. }
  ADest.Pen.Color := AStateEx.RGBColor;
  ADest.Brush.Color := AStateEx.RGBColor;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);

  // frame
  DrawCTabControlFrame(ADest, Point(0, 0), ASize, AState, AStateEx);

  // Tabs
  ADest.Font.Assign(AStateEx.Font);
  DrawTabs(ADest, Point(0, 0), ASize, AState, AStateEx);
end;

procedure TCDDrawerCommon.DrawCTabControlFrame(ADest: TCanvas;
  ADestPos: TPoint; ASize: TSize; AState: TCDControlState;
  AStateEx: TCDCTabControlStateEx);
var
  CaptionHeight, lIndex, i: Integer;
  lWidth: Integer = 0;
  lRows: Integer = 1;
begin
  if AStateEx.TabCount = 0 then CaptionHeight := 0
  else if not (nboMultiLine in AStateEx.Options) then
    CaptionHeight := GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_HEIGHT, AState, AStateEx)
  else begin
    lIndex := AStateEx.TabIndex;
    for i := 0 to AStateEx.TabCount - ord(not(nboShowAddTabButton in AStateEx.Options)) do
    begin
      lWidth := lWidth + GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_WIDTH, AState, AStateEx);
      if lWidth > ASize.Width then
      begin
        lWidth := 0;
        Inc(lRows);
      end;
    end;
    AStateEx.TabIndex := lIndex;
    CaptionHeight := GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_HEIGHT, AState, AStateEx) * lRows;
  end;


  DrawRaisedFrame(ADest, Point(0, CaptionHeight), Size(ASize.cx, ASize.cy-CaptionHeight));
end;

procedure TCDDrawerCommon.DrawTabSheet(ADest: TCanvas; ADestPos: TPoint;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDCTabControlStateEx);
begin
  ADest.Brush.Color := AStateEx.RGBColor;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := AStateEx.RGBColor;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);
end;

procedure TCDDrawerCommon.DrawTabs(ADest: TCanvas; ADestPos: TPoint;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDCTabControlStateEx);
var
  IsPainting: Boolean = False;
  lLastTabIndex, i, lWidth, lTabH, lRight: Integer;
begin
  AStateEx.CurStartLeftPos := 0;
  AStateEx.CurStartTopPos := 0;
  if nboShowAddTabButton in AStateEx.Options then lLastTabIndex := AStateEx.Tabs.Count
  else lLastTabIndex := AStateEx.Tabs.Count - 1;

  for i := 0 to lLastTabIndex do
  begin
    if (i = AStateEx.LeftmostTabVisibleIndex) or (nboMultiLine in AStateEx.Options) then
      IsPainting := True;

    if IsPainting then
    begin
      AStateEx.CurTabIndex := i;
      lWidth := GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_WIDTH, AState, AStateEx);

      if (nboMultiLine in AStateEx.Options) and (AStateEx.CurStartLeftPos+lWidth > ADest.Width) then
      begin
        AStateEx.CurStartLeftPos := 0;
        AStateEx.CurStartTopPos:=AStateEx.CurStartTopPos+GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_HEIGHT, AState, AStateEx) ;
      end;

      DrawTab(ADest, ADestPos, ASize, AState, AStateEx);
      AStateEx.CurStartLeftPos := AStateEx.CurStartLeftPos + lWidth;
    end;
  end;

  { 标签条右边到控件右边缘这一段，要有和标签底边同一高度的页框上边线。
    以前这里只有 DrawRaisedFrame 画的白色边线，白底上看不见，整块页面就像
    没上边框。 }
  if (AStateEx.Tabs.Count > 0) and (AStateEx.CurStartLeftPos < ASize.cx) then
  begin
    lTabH := GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_HEIGHT, AState, AStateEx);
    ADest.Pen.Style := psSolid;
    ADest.Pen.Width := 1;
    ADest.Pen.Color := WIN2000_FRAME_LIGHT_GRAY;
    ADest.Line(AStateEx.CurStartLeftPos, lTabH, ASize.cx - 1, lTabH);
  end;
end;

procedure TCDDrawerCommon.DrawTab(ADest: TCanvas; ADestPos: TPoint;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDCTabControlStateEx);
var
  IsSelected, IsAddButton: Boolean;
  lTabWidth, lTabHeight, lTabTopPos: Integer;
  Points: array of TPoint;
  lCaption: String;
  lTabHeightCorrection: Integer = 0;
  lTabRightBorderExtraHeight: Integer = 0;
  lCloseButtonPos: TPoint;
begin
  IsSelected := AStateEx.TabIndex = AStateEx.CurTabIndex;
  IsAddButton := AStateEx.CurTabIndex = AStateEx.Tabs.Count;

  if not IsSelected then lTabHeightCorrection := 3;
  if IsSelected then lTabRightBorderExtraHeight := 1;

  lTabTopPos := lTabHeightCorrection+AStateEx.CurStartTopPos;
  lTabHeight := GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_HEIGHT, AState, AStateEx)-lTabHeightCorrection;
  lTabWidth := GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_WIDTH, AState, AStateEx);

  // Fill the area inside the outer border
  // And at the same time fill the white border (part of it will be erased later)
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := WIN2000_FRAME_WHITE;
  ADest.Brush.Style := bsSolid;
  ADest.Brush.Color := AStateEx.RGBColor;
  SetLength(Points, 6);
  Points[0] := Point(AStateEx.CurStartLeftPos, lTabTopPos+lTabHeight);
  Points[1] := Point(AStateEx.CurStartLeftPos, lTabTopPos+2);
  Points[2] := Point(AStateEx.CurStartLeftPos+2, lTabTopPos);
  Points[3] := Point(AStateEx.CurStartLeftPos+lTabWidth-3, lTabTopPos);
  Points[4] := Point(AStateEx.CurStartLeftPos+lTabWidth-1, lTabTopPos+2);
  Points[5] := Point(AStateEx.CurStartLeftPos+lTabWidth-1, lTabTopPos+lTabHeight);
  ADest.Polygon(Points);

  // Draw the inner border of the top and right sides,
  ADest.Pen.Style := psSolid;
  ADest.Brush.Style := bsClear;
  ADest.Pen.Color := WIN2000_FRAME_LIGHT_GRAY;
  ADest.MoveTo(AStateEx.CurStartLeftPos+1, lTabTopPos+lTabHeight-1);
  ADest.LineTo(AStateEx.CurStartLeftPos+1, lTabTopPos+2);
  ADest.LineTo(AStateEx.CurStartLeftPos+2, lTabTopPos+1);
  ADest.LineTo(AStateEx.CurStartLeftPos+lTabWidth-3, lTabTopPos+1);

  // Draw the inner border of the right side
  ADest.Pen.Color := WIN2000_FRAME_GRAY;
  ADest.MoveTo(AStateEx.CurStartLeftPos+lTabWidth-2, lTabTopPos+2);
  ADest.LineTo(AStateEx.CurStartLeftPos+lTabWidth-2, lTabTopPos+lTabHeight+lTabRightBorderExtraHeight);
  // Draw the outter border of the right side
  ADest.Pen.Color := WIN2000_FRAME_DARK_GRAY;
  ADest.MoveTo(AStateEx.CurStartLeftPos+lTabWidth-1, lTabTopPos+2);
  ADest.LineTo(AStateEx.CurStartLeftPos+lTabWidth-1, lTabTopPos+lTabHeight+lTabRightBorderExtraHeight);
  ADest.Pixels[AStateEx.CurStartLeftPos+lTabWidth-2, lTabTopPos+1] := WIN2000_FRAME_DARK_GRAY;

  if IsSelected then
  begin
    // If it is selected, add a selection frame
    DrawFocusRect(ADest, Point(AStateEx.CurStartLeftPos+3, lTabTopPos+3),
      Size(lTabWidth-8, lTabHeight-6));

    // and Clear the bottom area if selected
    ADest.Pen.Style := psSolid;
    ADest.Pen.Color := AStateEx.RGBColor;
    ADest.Line(AStateEx.CurStartLeftPos+1,  lTabTopPos+lTabHeight,
      AStateEx.CurStartLeftPos+lTabWidth-2, lTabTopPos+lTabHeight);
    ADest.Line(AStateEx.CurStartLeftPos+1,  lTabTopPos+lTabHeight+1,
      AStateEx.CurStartLeftPos+lTabWidth-2, lTabTopPos+lTabHeight+1);
  end
  else
  begin
    { 未选中的标签底下要有一条线，选中的那条没有 —— 有这条线才看得出当前
      选中哪个（选中的标签与页面连成一片）。 }
    ADest.Pen.Style := psSolid;
    ADest.Pen.Width := 1;
    ADest.Pen.Color := WIN2000_FRAME_LIGHT_GRAY;
    ADest.Line(AStateEx.CurStartLeftPos, lTabTopPos+lTabHeight,
      AStateEx.CurStartLeftPos+lTabWidth-1, lTabTopPos+lTabHeight);
  end;

  // Now the text
  if IsAddButton then lCaption := '+'
  else lCaption := AStateEx.Tabs.Strings[AStateEx.CurTabIndex];
  { 原来固定在标签左上 +5,+5。标签高了之后文字贴着上边框，这里改成在标签
    内垂直居中，左边距也跟着 UI 缩放走。 }
  CDTextOutSafe(ADest, AStateEx.CurStartLeftPos + CDScale(5),
    lTabTopPos + Max(CDScale(2), (lTabHeight - ADest.TextHeight(lCaption)) div 2),
    lCaption);

  // Now the close button
  if (not IsAddButton) and (nboShowCloseButtons in AStateEx.Options) then
  begin
    lCloseButtonPos.X := GetMeasuresEx(ADest, TCDCTABCONTROL_CLOSE_BUTTON_POS_X, AState, AStateEx);
    lCloseButtonPos.Y := GetMeasuresEx(ADest, TCDCTABCONTROL_CLOSE_BUTTON_POS_Y, AState, AStateEx);
    DrawSmallCloseButton(ADest, lCloseButtonPos);
  end;
end;

procedure TCDDrawerCommon.DrawSpinEdit(ADest: TCanvas; ADestPos: TPoint;
  ASize: TSize; AState: TCDControlState; AStateEx: TCDSpinStateEx);
begin

end;

{ ===========================================================================
  TCDDrawerFlat -- modern flat drawer (registered as dsExtra1).

  Design goals: single-pixel borders, no Win2000 double-line 3D bevels,
  light neutral faces, blue accent, rounded corners where the canvas supports
  them, and a clear hover/pressed/focus state. Kept in this unit so it can
  reuse the private text/glyph helpers above.
  TCDDrawerCommon is left byte-for-byte as the classic drawer, so switching
  back is a one-line change (DefaultStyle := dsCommon).
  =========================================================================== }

const
  { TColor is $00BBGGRR }
  FLAT_CORNER        = 3;

  { Preset flat palettes. TColor is $00BBGGRR. }
  CDFlatPresets: array[TCDFlatPaletteKind] of TCDFlatPalette = (
    { fpkLightBlue }
    (Accent:$00FF840A; AccentHover:$00FFB266; AccentPress:$00FFC799;
     Face:$00F5F0EB; FaceAlt:$00F3EBE4; HeaderBg:$00E9E4DF;
     Border:$00D8DEE5; BorderStrong:$00B0BAC6; Track:$00ECEFF3;
     Text:$00272C33; TextDisabled:$009AA4B0),
    { fpkDark }
    (Accent:$00FFA95A; AccentHover:$00FFBE7F; AccentPress:$00FFD2A8;
     Face:$002B2623; FaceAlt:$0038312D; HeaderBg:$00423A34;
     Border:$00544A43; BorderStrong:$007A6D63; Track:$00221E1B;
     Text:$00EDE9E6; TextDisabled:$00A39990),
    { fpkWarmGray }
    (Accent:$008A7A6B; AccentHover:$00A49586; AccentPress:$00BFB2A5;
     Face:$00F2F5F7; FaceAlt:$00E6EBEF; HeaderBg:$00DFE7ED;
     Border:$00CAD2D8; BorderStrong:$00A6B0B8; Track:$00E8EDF1;
     Text:$0032363A; TextDisabled:$00828C94),
    { fpkForest }
    (Accent:$005B9E2E; AccentHover:$0073B643; AccentPress:$008ECB6B;
     Face:$00F7FAF6; FaceAlt:$00EFF4ED; HeaderBg:$00ECF3EA;
     Border:$00D8E5D4; BorderStrong:$00B2C9AA; Track:$00F0F5EF;
     Text:$002B3325; TextDisabled:$0098A58F),
    { fkViolet }
    (Accent:$00D65C7B; AccentHover:$00E47C98; AccentPress:$00F0A4B9;
     Face:$00FCF8F9; FaceAlt:$00F7EEF1; HeaderBg:$00F9EEF2;
     Border:$00EAD9DE; BorderStrong:$00D6B1BD; Track:$00F9F0F3;
     Text:$00382A2F; TextDisabled:$00A38D95),
    { fpkAmber }
    (Accent:$000A73B8; AccentHover:$00208DD1; AccentPress:$004AACE8;
     Face:$00F6F9FB; FaceAlt:$00E9F0F5; HeaderBg:$00E8F2F8;
     Border:$00CADAE5; BorderStrong:$009EB7C7; Track:$00EAF1F6;
     Text:$00262D33; TextDisabled:$0084919B),
    { fpkCustom: initialised from the LightBlue preset }
    (Accent:$00FF840A; AccentHover:$00FFB266; AccentPress:$00FFC799;
     Face:$00F5F0EB; FaceAlt:$00F3EBE4; HeaderBg:$00E9E4DF;
     Border:$00D8DEE5; BorderStrong:$00B0BAC6; Track:$00ECEFF3;
     Text:$00272C33; TextDisabled:$009AA4B0)
  );

var
  { Runtime-mutable flat colours. All TCDDrawerFlat instances read these;
    change them only through SetCDFlatPalette / SetCDFlatPaletteCustom. }
  FLAT_ACCENT        : TColor = $00FF840A;
  FLAT_ACCENT_HOVER  : TColor = $00FFB266;
  FLAT_ACCENT_PRESS  : TColor = $00FFC799;
  FLAT_FACE          : TColor = $00F5F0EB;
  FLAT_FACE_ALT      : TColor = $00F3EBE4;
  { 初值必须和 CDFlatPresets[fpkLightBlue] 一致：程序启动时没有调用
    SetCDFlatPalette 就直接用这些变量，两者不一致会出现"表头/标题栏底色
    和预设对不上"的怪现象（改了预设表、启动画面却是旧色）。 }
  FLAT_HEADER_BG     : TColor = $00E9E4DF;
  FLAT_BORDER        : TColor = $00D8DEE5;
  FLAT_BORDER_STRONG : TColor = $00B0BAC6;
  FLAT_TRACK         : TColor = $00ECEFF3;
  FLAT_TEXT          : TColor = $00272C33;
  FLAT_TEXT_DISABLED : TColor = $009AA4B0;
  CDFlatPaletteKind  : TCDFlatPaletteKind = fpkLightBlue;

type
  TCDDrawerFlat = class(TCDDrawerCommon)
  public
    procedure LoadFallbackPaletteColors; override;
    function IsFlatStyle: Boolean; override;
    procedure DrawFocusRect(ADest: TFPCustomCanvas; ADestPos: TPoint; ASize: TSize); override;
    procedure DrawRaisedFrame(ADest: TCanvas; ADestPos: TPoint; ASize: TSize); override;
    procedure DrawSunkenFrame(ADest: TCanvas; ADestPos: TPoint; ASize: TSize); override;
    procedure DrawShallowSunkenFrame(ADest: TCanvas; ADestPos: TPoint; ASize: TSize); override;
    procedure DrawFrame3D(ADest: TFPCustomCanvas; ADestPos: TPoint; ASize: TSize;
      const FrameWidth: Integer; const Style: TBevelCut); override;
    procedure DrawButton(ADest: TFPCustomCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDButtonStateEx); override;
    procedure DrawButtonWithArrow(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState); override;
    procedure DrawEditBackground(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDEditStateEx); override;
    procedure DrawEditFrame(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDEditStateEx); override;
    procedure DrawCheckBoxSquare(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDControlStateEx); override;
    procedure DrawTickmark(ADest: TFPCustomCanvas; ADestPos: TPoint; AState: TCDControlState); override;
    procedure DrawRadioButtonCircle(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDControlStateEx); override;
    procedure DrawComboBox(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDEditStateEx); override;
    procedure DrawScrollBar(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDPositionedCStateEx); override;
    procedure DrawProgressBar(ADest: TCanvas; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDProgressBarStateEx); override;
    procedure DrawGroupBox(ADest: TFPCustomCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDControlStateEx); override;
    procedure DrawTab(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState; AStateEx: TCDCTabControlStateEx); override;
    procedure DrawSlider(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
      AState: TCDControlState); override;
    procedure DrawArrow(ADest: TCanvas; ADestPos: TPoint;
      ADirection: TCDControlState; ASize: Integer = 7); override;
  end;

function TCDDrawerFlat.IsFlatStyle: Boolean;
begin
  Result := True;
end;

procedure TCDDrawerFlat.LoadFallbackPaletteColors;
begin
  inherited LoadFallbackPaletteColors;
  Palette.BtnFace      := FLAT_HEADER_BG; { fixed row/column tint }
  Palette.Window       := FLAT_FACE;
  Palette.WindowText   := FLAT_TEXT;
  Palette.BtnText      := FLAT_TEXT;
  Palette.CaptionText  := FLAT_TEXT;
  Palette.MenuText     := FLAT_TEXT;
  Palette.Highlight    := FLAT_ACCENT;
  Palette.HotLight     := FLAT_ACCENT;
  Palette.MenuHighlight:= FLAT_ACCENT;
  Palette.HighlightText:= FLAT_FACE;
  Palette.ActiveBorder := FLAT_ACCENT;
  Palette.InactiveBorder:= FLAT_BORDER;
  Palette.WindowFrame  := FLAT_BORDER;
  Palette.BtnShadow    := FLAT_BORDER;
  Palette.BtnHighlight := FLAT_FACE;
  Palette.color3DDkShadow := FLAT_BORDER;
  Palette.color3DLight    := FLAT_FACE;
  Palette.ScrollBar    := FLAT_TRACK;
  Palette.AppWorkspace := FLAT_FACE_ALT;
  Palette.Form         := FLAT_FACE;
  { Extended mappings so dark/high-contrast presets stay coherent in menus,
    captions and disabled text, which TCDDrawerCommon paints itself. }
  Palette.Menu                  := FLAT_FACE;
  Palette.MenuBar               := FLAT_FACE_ALT;
  Palette.Background            := FLAT_FACE_ALT;
  Palette.ActiveCaption         := FLAT_HEADER_BG;
  Palette.InactiveCaption       := FLAT_FACE_ALT;
  Palette.GradientActiveCaption := FLAT_HEADER_BG;
  Palette.GradientInactiveCaption := FLAT_FACE_ALT;
  Palette.GrayText              := FLAT_TEXT_DISABLED;
  Palette.InactiveCaptionText   := FLAT_TEXT_DISABLED;
  Palette.InfoBk                := FLAT_FACE;
  { The hint window paints its caption with clInfoText. Leaving the
    classic dark grey here made tooltips unreadable on dark palettes. }
  Palette.InfoText              := FLAT_TEXT;
end;

procedure TCDDrawerFlat.DrawFocusRect(ADest: TFPCustomCanvas; ADestPos: TPoint; ASize: TSize);
begin
  { Single accent outline instead of the classic white+black dotted double box }
  ADest.Pen.FPColor := TColorToFPColor(FLAT_ACCENT);
  ADest.Pen.Style := psSolid;
  ADest.Brush.Style := bsClear;
  ADest.Rectangle(ADestPos.X, ADestPos.Y, ADestPos.X + ASize.CX - 1, ADestPos.Y + ASize.CY - 1);
end;

procedure TCDDrawerFlat.DrawRaisedFrame(ADest: TCanvas; ADestPos: TPoint; ASize: TSize);
begin
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := FLAT_BORDER;
  ADest.Brush.Style := bsClear;
  ADest.Rectangle(ADestPos.X, ADestPos.Y, ADestPos.X + ASize.CX - 1, ADestPos.Y + ASize.CY - 1);
end;

procedure TCDDrawerFlat.DrawSunkenFrame(ADest: TCanvas; ADestPos: TPoint; ASize: TSize);
begin
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := FLAT_BORDER;
  ADest.Brush.Style := bsClear;
  ADest.Rectangle(ADestPos.X, ADestPos.Y, ADestPos.X + ASize.CX - 1, ADestPos.Y + ASize.CY - 1);
end;

procedure TCDDrawerFlat.DrawShallowSunkenFrame(ADest: TCanvas; ADestPos: TPoint; ASize: TSize);
begin
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := FLAT_BORDER;
  ADest.Brush.Style := bsClear;
  ADest.Rectangle(ADestPos.X, ADestPos.Y, ADestPos.X + ASize.CX - 1, ADestPos.Y + ASize.CY - 1);
end;

procedure TCDDrawerFlat.DrawFrame3D(ADest: TFPCustomCanvas; ADestPos: TPoint; ASize: TSize;
  const FrameWidth: Integer; const Style: TBevelCut);
begin
  if Style = bvSpace then Exit;
  ADest.Pen.Style := psSolid;
  ADest.Pen.FPColor := TColorToFPColor(FLAT_BORDER);
  ADest.Brush.Style := bsClear;
  ADest.Rectangle(ADestPos.X, ADestPos.Y, ADestPos.X + ASize.CX - 1, ADestPos.Y + ASize.CY - 1);
end;

procedure TCDDrawerFlat.DrawButton(ADest: TFPCustomCanvas; ADestPos: TPoint; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDButtonStateEx);
var
  Str: string;
  lGlyphLeftSpacing, lGlyphExtra: Integer;
  lTextOutPos: TPoint;
  lGlyphCaptionHeight, lGlyphW, lGlyphH: Integer;
  AccelPos, AccelXLeft, AccelXRight, AccelYTop: Integer;
  lFace, lBorder: TColor;
begin
  lGlyphLeftSpacing := 0;
  lGlyphExtra := 0;

  { Flat face + single border, state-driven colour only -- no 3D bevel }
  if not (csfEnabled in AState) then
  begin
    lFace := FLAT_FACE_ALT;
    lBorder := FLAT_BORDER;
  end
  else if csfSunken in AState then
  begin
    lFace := FLAT_ACCENT_PRESS;
    lBorder := FLAT_ACCENT;
  end
  else if csfMouseOver in AState then
  begin
    lFace := FLAT_ACCENT_HOVER;
    lBorder := FLAT_ACCENT;
  end
  else
  begin
    lFace := FLAT_FACE;
    lBorder := FLAT_BORDER;
  end;

  { Pure flat: fill the face, then draw ONE uniform 1px border with lines.
    Avoid Rectangle() here -- on the custom-drawn FPCanvas its right/bottom
    edges land one pixel outside the control and left a dark strip on the
    right edge. FillRect + explicit lines keep every pixel inside. }
  ADest.Brush.Style := bsSolid;
  ADest.Brush.FPColor := TColorToFPColor(lFace);
  ADest.FillRect(0, 0, ASize.cx, ASize.cy);
  ADest.Pen.Style := psSolid;
  ADest.Pen.FPColor := TColorToFPColor(lBorder);
  ADest.Line(0, 0, ASize.cx - 1, 0);
  ADest.Line(0, 0, 0, ASize.cy - 1);
  ADest.Line(0, ASize.cy - 1, ASize.cx - 1, ASize.cy - 1);
  ADest.Line(ASize.cx - 1, 0, ASize.cx - 1, ASize.cy - 1);

  { Inner hover ring: flat buttons have no bevel, so the fill/border shift
    alone is subtle. Keyboard focus intentionally draws nothing here. }
  if (ASize.cx > 6) and (ASize.cy > 6) then
    if (csfMouseOver in AState) and (csfEnabled in AState)
      and not (csfSunken in AState) then
    begin
      ADest.Pen.Style := psSolid;
      ADest.Pen.FPColor := TColorToFPColor(FLAT_ACCENT);
      ADest.Line(2, 2, ASize.cx - 3, 2);
      ADest.Line(2, 2, 2, ASize.cy - 3);
      ADest.Line(2, ASize.cy - 3, ASize.cx - 3, ASize.cy - 3);
      ADest.Line(ASize.cx - 3, 2, ASize.cx - 3, ASize.cy - 3);
    end;

  if ADest is TCanvas then
  begin
    ADest.Font.Assign(AStateEx.Font);
    { The control font colour is resolved from clBtnText at creation time and
      stays dark even after a dark palette is applied. Force the caption onto
      the live flat palette so text remains legible on every scheme. }
    if csfEnabled in AState then
      TCanvas(ADest).Font.Color := FLAT_TEXT
    else
      TCanvas(ADest).Font.Color := FLAT_TEXT_DISABLED;
    Str := AStateEx.Caption;
    AccelPos := DeleteAmpersands(Str);
    if AStateEx.Glyph.Empty then
    begin
      lGlyphW := 0;
      lGlyphH := 0;
    end
    else
    begin
      lGlyphW := AStateEx.Glyph.Width;
      lGlyphH := AStateEx.Glyph.Height;
      if (lGlyphH > 0) and (lGlyphH > ASize.cy - 4) then
      begin
        lGlyphW := Max(1, (lGlyphW * (ASize.cy - 4)) div lGlyphH);
        lGlyphH := ASize.cy - 4;
      end;
    end;
    lGlyphCaptionHeight := Max(TCanvas(ADest).TextHeight(Str), lGlyphH);
    lTextOutPos.X := (ASize.cx - TCanvas(ADest).TextWidth(Str) - lGlyphW) div 2;
    lTextOutPos.Y := (ASize.cy - lGlyphCaptionHeight) div 2;
    lTextOutPos.X := Max(lTextOutPos.X, 5);
    lTextOutPos.Y := Max(lTextOutPos.Y, 5);

    if not AStateEx.Glyph.Empty then
    begin
      if csfSunken in AState then lGlyphExtra := 1;
      DrawGlyphTransparent(TCanvas(ADest),
        Rect(lTextOutPos.X + lGlyphExtra, lTextOutPos.Y + lGlyphExtra,
             lTextOutPos.X + lGlyphExtra + lGlyphW,
             lTextOutPos.Y + lGlyphExtra + lGlyphH), AStateEx.Glyph);
      lGlyphLeftSpacing := lGlyphW + 5;
    end;

    lTextOutPos.X := lTextOutPos.X + lGlyphLeftSpacing;
    lTextOutPos.Y := (ASize.cy - TCanvas(ADest).TextHeight(Str)) div 2;
    ADest.Brush.Style := bsClear;
    ADest.Pen.Style := psSolid;
    if csfEnabled in AState then
    begin
      if csfSunken in AState then
      begin
        Inc(lTextOutPos.X);
        Inc(lTextOutPos.Y);
      end;
      CDTextOutSafe(ADest, lTextOutPos.X, lTextOutPos.Y, Str)
    end
    else
    begin
      TCanvas(ADest).Font.Color := FLAT_FACE;
      Inc(lTextOutPos.X);
      Inc(lTextOutPos.Y);
      TCanvas(ADest).TextOut(lTextOutPos.X, lTextOutPos.Y, Str);
      TCanvas(ADest).Font.Color := FLAT_TEXT_DISABLED;
      Dec(lTextOutPos.X);
      Dec(lTextOutPos.Y);
      CDTextOutSafe(ADest, lTextOutPos.X, lTextOutPos.Y, Str);
    end;
    if AccelPos > 0 then
    begin
      AccelXLeft  := lTextOutPos.X + TCanvas(ADest).TextWidth(Copy(Str, 1, AccelPos - 1));
      AccelXRight := lTextOutPos.X + TCanvas(ADest).TextWidth(Copy(Str, 1, AccelPos));
      AccelYTop   := lTextOutPos.Y + TCanvas(ADest).TextHeight(Str) - 3;
      ADest.Pen.Style := psSolid;
      if csfEnabled in AState then
        ADest.Pen.FPColor := TColorToFPColor(TCanvas(ADest).Font.Color)
      else
        ADest.Pen.FPColor := TColorToFPColor(FLAT_TEXT_DISABLED);
      ADest.Line(AccelXLeft, AccelYTop, AccelXRight, AccelYTop);
    end;
  end;
end;

procedure TCDDrawerFlat.DrawButtonWithArrow(ADest: TCanvas; ADestPos: TPoint;
  ASize: TSize; AState: TCDControlState);
var
  lFace: TColor;
begin
  if not (csfEnabled in AState) then lFace := FLAT_FACE_ALT
  else if (csfSunken in AState) or (csfMouseOver in AState) then lFace := FLAT_ACCENT_PRESS
  else lFace := FLAT_FACE;
  ADest.Brush.Color := lFace;
  ADest.Brush.Style := bsSolid;
  ADest.FillRect(Bounds(ADestPos.X, ADestPos.Y, ASize.CX, ASize.CY));
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := FLAT_BORDER;
  ADest.Brush.Style := bsClear;
  ADest.Rectangle(ADestPos.X, ADestPos.Y, ADestPos.X + ASize.CX - 1, ADestPos.Y + ASize.CY - 1);
  DrawArrow(ADest, Point(ADestPos.X + ASize.CY div 4, ADestPos.Y + ASize.CY * 3 div 8), AState, ASize.CY div 2);
end;

procedure TCDDrawerFlat.DrawEditBackground(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDEditStateEx);
begin
  ADest.Brush.Color := FLAT_FACE;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psClear;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);
end;

procedure TCDDrawerFlat.DrawEditFrame(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDEditStateEx);
begin
  ADest.Pen.Style := psSolid;
  if (csfHasFocus in AState) and (csfEnabled in AState) then
    ADest.Pen.Color := FLAT_ACCENT
  else
    ADest.Pen.Color := FLAT_BORDER;
  ADest.Brush.Style := bsClear;
  ADest.Rectangle(0, 0, ASize.cx - 1, ASize.cy - 1);
end;

procedure TCDDrawerFlat.DrawCheckBoxSquare(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDControlStateEx);
var
  lHalf, lSquareHalf, lSquareHeight: Integer;
  lFace, lBorder: TColor;
begin
  lHalf := ASize.cy div 2;
  lSquareHalf := GetMeasures(TCDCHECKBOX_SQUARE_HALF_HEIGHT);
  lSquareHeight := GetMeasures(TCDCHECKBOX_SQUARE_HEIGHT);

  if (csfOn in AState) or (csfPartiallyOn in AState) then
  begin
    lFace := FLAT_ACCENT;
    lBorder := FLAT_ACCENT;
  end
  else
  begin
    lFace := FLAT_FACE;
    lBorder := FLAT_BORDER;
  end;
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := lBorder;
  ADest.Brush.Style := bsSolid;
  ADest.Brush.Color := lFace;
  ADest.Rectangle(Bounds(1, lHalf - lSquareHalf, lSquareHeight, lSquareHeight));
end;

procedure TCDDrawerFlat.DrawTickmark(ADest: TFPCustomCanvas; ADestPos: TPoint; AState: TCDControlState);
var
  i, lSpacing5, lFirstLinesEnd, lSecondLinesEnd: Integer;
begin
  { White tick on the accent-filled checkbox, dark tick otherwise }
  if csfPartiallyOn in AState then
    ADest.Pen.FPColor := TColorToFPColor(FLAT_FACE)
  else
    ADest.Pen.FPColor := TColorToFPColor(FLAT_FACE);
  ADest.Pen.Style := psSolid;

  if Screen.PixelsPerInch <= 125 then
  begin
    for i := 0 to 3 do
      ADest.Line(ADestPos.X+1+i, ADestPos.Y+2+i, ADestPos.X+1+i, ADestPos.Y+5+i);
    for i := 4 to 8 do
      ADest.Line(ADestPos.X+1+i, ADestPos.Y+2+6-i, ADestPos.X+1+i, ADestPos.Y+5+6-i);
    Exit;
  end;

  lSpacing5 := DPIAdjustment(5);
  lFirstLinesEnd := DPIAdjustment(4)-1;
  lSecondLinesEnd := DPIAdjustment(9)-1;
  for i := 0 to lFirstLinesEnd do
    ADest.Line(ADestPos.X+2+i, ADestPos.Y+2+i, ADestPos.X+2+i, ADestPos.Y+lSpacing5+i);
  for i := lFirstLinesEnd+1 to lSecondLinesEnd do
    ADest.Line(ADestPos.X+2+i, ADestPos.Y+2+lFirstLinesEnd*2-i,
      ADestPos.X+2+i, ADestPos.Y+2+lFirstLinesEnd*2+lSpacing5-i);
end;

procedure TCDDrawerFlat.DrawRadioButtonCircle(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDControlStateEx);
var
  lCircleThird, lCircleHeight: Integer;
begin
  lCircleHeight := GetMeasures(TCDRADIOBUTTON_CIRCLE_HEIGHT);
  lCircleThird := lCircleHeight div 3;

  ADest.Pen.Style := psSolid;
  if csfOn in AState then ADest.Pen.Color := FLAT_ACCENT
  else ADest.Pen.Color := FLAT_BORDER;
  ADest.Brush.Style := bsClear;
  ADest.Ellipse(ADestPos.X+1, ADestPos.Y, ADestPos.X+lCircleHeight-1, ADestPos.Y+lCircleHeight-2);

  if csfOn in AState then
  begin
    ADest.Pen.Style := psClear;
    ADest.Brush.Style := bsSolid;
    ADest.Brush.Color := FLAT_ACCENT;
    ADest.Ellipse(ADestPos.X+lCircleThird, ADestPos.Y+lCircleThird-1,
      ADestPos.X+lCircleHeight-lCircleThird, ADestPos.Y+lCircleHeight-lCircleThird-1);
  end;
end;

procedure TCDDrawerFlat.DrawComboBox(ADest: TCanvas; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDEditStateEx);
begin
  AStateEx.RightTextMargin := ASize.CY;
  DrawEdit(ADest, ASize, AState, AStateEx);
  DrawButtonWithArrow(ADest, Point(ASize.CX - ASize.CY, 0), Size(ASize.CY, ASize.CY),
    AStateEx.ExtraButtonState);
end;

procedure TCDDrawerFlat.DrawScrollBar(ADest: TCanvas; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDPositionedCStateEx);
var
  lThumb: TRect;
  lArrowState: TCDControlState;
  lArrowPos: TPoint;
  lArrowSize: Integer;
  lBtnW, lTrough, lThumbLen: Integer;

  { 画一个箭头按钮。ARect 是绝对坐标的按钮矩形；箭头由 CDArrowLayout 按
    三角形墨迹盒居中并钳在按钮内 —— 老代码按"方框"居中，三角形就整体偏上
    （上/下箭头）或偏左（左/右箭头），而且滚动条比 CDScale(17) 窄时右/下边
    会露到控件外面。 }
  procedure DrawArrowButton(const ARect: TRect; ADirection: TCDControlState;
    APressed: Boolean);
  begin
    ADest.Brush.Color := FLAT_FACE;
    ADest.Brush.Style := bsSolid;
    ADest.Pen.Style := psSolid;
    ADest.Pen.Color := FLAT_BORDER;
    ADest.Rectangle(ARect);
    if APressed then lArrowState := [csfSunken] else lArrowState := [];
    CDArrowLayout(ARect, ADirection + lArrowState, CDScale(7),
      lArrowPos, lArrowSize);
    DrawArrow(ADest, lArrowPos, ADirection + lArrowState, lArrowSize);
  end;

begin
  ADest.Brush.Color := FLAT_TRACK;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psClear;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);

  lBtnW := GetMeasures(TCDSCROLLBAR_BUTTON_WIDTH);

  if csfHorizontal in AState then
  begin
    DrawArrowButton(Rect(0, 0, Min(lBtnW, ASize.CX), ASize.CY),
      [csfLeftArrow], csfLeftArrow in AState);
    DrawArrowButton(Rect(Max(0, ASize.CX - lBtnW), 0, ASize.CX, ASize.CY),
      [csfRightArrow], csfRightArrow in AState);
  end
  else
  begin
    DrawArrowButton(Rect(0, 0, ASize.CX, Min(lBtnW, ASize.CY)),
      [csfUpArrow], csfLeftArrow in AState);
    DrawArrowButton(Rect(0, Max(0, ASize.CY - lBtnW), ASize.CX, ASize.CY),
      [csfDownArrow], csfRightArrow in AState);
  end;

  { Thumb: 一段 accent 色的实心块。长度和位置都要按滑槽钳位 —— FloatPageSize
    可以 > 1（DBGrid 列总宽略小于客户区），不钳位时滑块会比滑槽还长，从按钮
    后面一直画到另一端，把箭头整个盖掉。 }
  if csfHorizontal in AState then
  begin
    lTrough := ASize.CX - lBtnW * 2;
    if lTrough < 0 then lTrough := 0;
    if AStateEx.FloatPageSize > 0 then
      lThumbLen := Round(AStateEx.FloatPageSize * lTrough)
    else
      lThumbLen := lBtnW;
    if lThumbLen < CDScale(3) then lThumbLen := CDScale(3);
    if lThumbLen > lTrough then lThumbLen := lTrough;
    lThumb.Left := lBtnW + Round(AStateEx.FloatPos * (lTrough - lThumbLen)) + 2;
    lThumb.Top := 3;
    lThumb.Right := lBtnW + Round(AStateEx.FloatPos * (lTrough - lThumbLen))
      + lThumbLen - 2;
    lThumb.Bottom := ASize.CY - 3;
  end
  else
  begin
    lTrough := ASize.CY - lBtnW * 2;
    if lTrough < 0 then lTrough := 0;
    if AStateEx.FloatPageSize > 0 then
      lThumbLen := Round(AStateEx.FloatPageSize * lTrough)
    else
      lThumbLen := lBtnW;
    if lThumbLen < CDScale(3) then lThumbLen := CDScale(3);
    if lThumbLen > lTrough then lThumbLen := lTrough;
    lThumb.Top := lBtnW + Round(AStateEx.FloatPos * (lTrough - lThumbLen)) + 2;
    lThumb.Left := 3;
    lThumb.Bottom := lBtnW + Round(AStateEx.FloatPos * (lTrough - lThumbLen))
      + lThumbLen - 2;
    lThumb.Right := ASize.CX - 3;
  end;
  if (lThumb.Right <= lThumb.Left) or (lThumb.Bottom <= lThumb.Top) then Exit;
  ADest.Brush.Color := FLAT_BORDER_STRONG;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psClear;
  ADest.Rectangle(lThumb);
end;

procedure TCDDrawerFlat.DrawProgressBar(ADest: TCanvas; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDProgressBarStateEx);
var
  lProgPos, lProgMult: TPoint;
  lProgSize: TSize;
  lProgWidth: Integer;
begin
  ADest.Brush.Color := FLAT_TRACK;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psClear;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);

  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := FLAT_BORDER;
  ADest.Brush.Style := bsClear;
  ADest.Rectangle(0, 0, ASize.cx - 1, ASize.cy - 1);

  lProgSize := Size(ASize.cx-4, ASize.cy-4);
  if csfHorizontal in AState then
  begin
    lProgPos := Point(2, 2);
    lProgMult := Point(1, 0);
    lProgWidth := lProgSize.cx;
  end
  else if csfVertical in AState then
  begin
    lProgPos := Point(2, ASize.cy-2);
    lProgMult := Point(0, -1);
    lProgWidth := lProgSize.cy;
  end
  else if csfRightToLeft in AState then
  begin
    lProgPos := Point(ASize.cx-2, 2);
    lProgMult := Point(-1, 0);
    lProgWidth := lProgSize.cx;
  end
  else
  begin
    lProgPos := Point(2, 2);
    lProgMult := Point(0, 1);
    lProgWidth := lProgSize.cy;
  end;
  lProgWidth := Round(lProgWidth * AStateEx.PercentPosition);

  ADest.Pen.Color := FLAT_ACCENT;
  ADest.Brush.Color := FLAT_ACCENT;
  ADest.Brush.Style := bsSolid;
  ADest.Rectangle(
    lProgPos.X,
    lProgPos.Y,
    lProgPos.X+lProgWidth*lProgMult.X+lProgSize.cx*Abs(lProgMult.Y),
    lProgPos.Y+lProgWidth*lProgMult.Y+lProgSize.cy*Abs(lProgMult.X));
end;

procedure TCDDrawerFlat.DrawGroupBox(ADest: TFPCustomCanvas; ADestPos: TPoint; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDControlStateEx);
var
  FCaptionMiddle: Integer = 0;
  lTextSize: TSize;
  lCaption: String;
begin
  if Assigned(CDWLCaptionMiddleProc) then
    FCaptionMiddle := CDWLCaptionMiddleProc(Abs(AStateEx.Font.Height));
  if (FCaptionMiddle = 0) and (ADest is TCanvas) then
    FCaptionMiddle := (ADest as TCanvas).TextHeight(cddTestStr) div 2;
  if FCaptionMiddle = 0 then FCaptionMiddle := AStateEx.Font.Size div 2;
  if FCaptionMiddle = 0 then FCaptionMiddle := 5;

  ADest.Brush.FPColor := AStateEx.FPParentRGBColor;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psClear;
  ADest.Rectangle(0, 0, ASize.cx, ASize.cy);

  { Single neutral border with caption gap }
  ADest.Pen.FPColor := TColorToFPColor(FLAT_BORDER);
  ADest.Pen.Style := psSolid;
  ADest.Brush.Style := bsClear;
  ADest.Rectangle(0, FCaptionMiddle, ASize.cx - 1, ASize.cy - 1);
  ADest.Pen.Style := psClear;
  ADest.Brush.FPColor := AStateEx.FPParentRGBColor;
  ADest.Brush.Style := bsSolid;
  ADest.Rectangle(Bounds(FCaptionMiddle, FCaptionMiddle, 0, 0));

  lCaption := AStateEx.Caption;
  if ADest is TCanvas then lTextSize := (ADest as TCanvas).TextExtent(lCaption)
  else lTextSize := Size(50, AStateEx.Font.Size);

  { Clear out the border where the caption sits }
  ADest.Brush.FPColor := AStateEx.FPParentRGBColor;
  ADest.Brush.Style := bsSolid;
  ADest.Pen.Style := psClear;
  ADest.Rectangle(Bounds(FCaptionMiddle, 0, lTextSize.cx + 6, FCaptionMiddle + 1));

  ADest.Brush.Style := bsClear;
  if ADest is TCanvas then
  begin
    { The caption colour must follow the live flat palette, not the
      control font colour frozen at creation time. }
    TCanvas(ADest).Font.Assign(AStateEx.Font);
    TCanvas(ADest).Font.Color := AStateEx.Font.Color;
    CDTextOutSafe(ADest, FCaptionMiddle+3, 0, lCaption);
  end;
end;

procedure TCDDrawerFlat.DrawTab(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
  AState: TCDControlState; AStateEx: TCDCTabControlStateEx);
var
  IsSelected, IsAddButton: Boolean;
  lTabHeight, lTabWidth, lTabTopPos, lTabBottom: Integer;
  lCaption: String;
  lCloseButtonPos: TPoint;
begin
  IsSelected := AStateEx.TabIndex = AStateEx.CurTabIndex;
  IsAddButton := AStateEx.CurTabIndex = AStateEx.Tabs.Count;

  lTabTopPos := AStateEx.CurStartTopPos + 2;
  lTabHeight := GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_HEIGHT, AState, AStateEx) - 2;
  lTabWidth := GetMeasuresEx(ADest, TCDCTABCONTROL_TAB_WIDTH, AState, AStateEx);
  lTabBottom := lTabTopPos + lTabHeight;

  { Flat tab surface }
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := FLAT_BORDER;
  if IsSelected then ADest.Brush.Color := FLAT_FACE
  else if csfMouseOver in AState then ADest.Brush.Color := FLAT_FACE_ALT
  else ADest.Brush.Color := FLAT_FACE_ALT;
  ADest.Brush.Style := bsSolid;
  ADest.Rectangle(AStateEx.CurStartLeftPos, lTabTopPos,
    AStateEx.CurStartLeftPos + lTabWidth - 1, lTabBottom);

  { Selected tab: accent underline }
  if IsSelected then
  begin
    ADest.Pen.Style := psClear;
    ADest.Brush.Color := FLAT_ACCENT;
    ADest.Brush.Style := bsSolid;
    ADest.Rectangle(AStateEx.CurStartLeftPos, lTabBottom - 2,
      AStateEx.CurStartLeftPos + lTabWidth - 1, lTabBottom);
  end;

  if IsAddButton then lCaption := '+'
  else lCaption := AStateEx.Tabs.Strings[AStateEx.CurTabIndex];
  ADest.Brush.Style := bsClear;
  ADest.Font.Assign(AStateEx.Font);
  if IsSelected then ADest.Font.Color := FLAT_ACCENT
  else ADest.Font.Color := FLAT_TEXT;
  CDTextOutSafe(ADest, AStateEx.CurStartLeftPos+5, lTabTopPos+4, lCaption);

  if (not IsAddButton) and (nboShowCloseButtons in AStateEx.Options) then
  begin
    lCloseButtonPos.X := GetMeasuresEx(ADest, TCDCTABCONTROL_CLOSE_BUTTON_POS_X, AState, AStateEx);
    lCloseButtonPos.Y := GetMeasuresEx(ADest, TCDCTABCONTROL_CLOSE_BUTTON_POS_Y, AState, AStateEx);
    DrawSmallCloseButton(ADest, lCloseButtonPos);
  end;
end;

procedure TCDDrawerFlat.DrawSlider(ADest: TCanvas; ADestPos: TPoint; ASize: TSize;
  AState: TCDControlState);
var
  lThick, lCenter, lTop, lBottom, lTriH, lTriHalf, lCross: Integer;
  lPoints: array[0..2] of TPoint;
begin
  { Flat equivalent of the classic trackbar thumb: a bold accent stem that
    runs across the track plus a filled triangle pointing at the ticks.
    Horizontal bar -> vertical line + downward triangle (the shape used by
    the reference design); vertical bar -> rotated 90 degrees.
    Dimensions are derived from the ASize passed by DrawTrackBar (11 x 22)
    so the thumb fills the track width like the reference image, instead of
    the previous 2px stem / 6px triangle which read as too small. }
  lCross := Max(7, Min(ASize.cx, ASize.cy));
  lThick := Max(6, lCross - 1);
  lTriH := Max(8, lCross - 1);
  lTriHalf := lThick div 2;
  ADest.Pen.Style := psClear;
  ADest.Brush.Style := bsSolid;
  ADest.Brush.Color := FLAT_ACCENT;

  if csfHorizontal in AState then
  begin
    lCenter := ADestPos.X + ASize.cx div 2;
    lTop := ADestPos.Y;
    lBottom := ADestPos.Y + ASize.cy;
    ADest.Rectangle(Bounds(lCenter - lThick div 2, lTop,
      lThick, Max(1, lBottom - lTop - lTriH)));
    lTriHalf := Min(lTriHalf, Max(2, lThick div 2));
    lPoints[0] := Point(lCenter - lTriHalf, lBottom - lTriH);
    lPoints[1] := Point(lCenter + lTriHalf, lBottom - lTriH);
    lPoints[2] := Point(lCenter, lBottom);
  end
  else
  begin
    lCenter := ADestPos.Y + ASize.cy div 2;
    lTop := ADestPos.X;
    lBottom := ADestPos.X + ASize.cx;
    ADest.Rectangle(Bounds(lTop, lCenter - lThick div 2,
      Max(1, lBottom - lTop - lTriH), lThick));
    lTriHalf := Min(lTriHalf, Max(2, lThick div 2));
    lPoints[0] := Point(lBottom - lTriH, lCenter - lTriHalf);
    lPoints[1] := Point(lBottom - lTriH, lCenter + lTriHalf);
    lPoints[2] := Point(lBottom, lCenter);
  end;
  ADest.Polygon(lPoints);
end;

procedure TCDDrawerFlat.DrawArrow(ADest: TCanvas; ADestPos: TPoint;
  ADirection: TCDControlState; ASize: Integer = 7);
var
  lPoints: array[0..2] of TPoint;
  lPos: TPoint;
  lSize, lSizeHalf: Integer;
begin
  { Same geometry as the common drawer, but a soft dark ink instead of pure
    black -- keeps scrollbar/combobox arrows consistent with the flat look. }
  lPos := ADestPos;
  lSize := ASize - 1;
  lSizeHalf := ASize div 2;
  if csfSunken in ADirection then lPos := Point(lPos.X+1, lPos.Y+1);
  if csfLeftArrow in ADirection then
  begin
    lPoints[0] := Point(lPos.X,           lPos.Y+lSizeHalf);
    lPoints[1] := Point(lPos.X+lSizeHalf, lPos.Y+lSize);
    lPoints[2] := Point(lPos.X+lSizeHalf, lPos.Y);
  end
  else if csfRightArrow in ADirection then
  begin
    lPoints[0] := Point(lPos.X+1,           lPos.Y);
    lPoints[1] := Point(lPos.X+1,           lPos.Y+lSize);
    lPoints[2] := Point(lPos.X+1+lSizeHalf, lPos.Y+lSizeHalf);
  end
  else if csfUpArrow in ADirection then
  begin
    lPoints[0] := Point(lPos.X+lSizeHalf, lPos.Y);
    lPoints[1] := Point(lPos.X,           lPos.Y+lSizeHalf);
    lPoints[2] := Point(lPos.X+lSize,     lPos.Y+lSizeHalf);
  end
  else
  begin
    lPoints[0] := Point(lPos.X,           lPos.Y+1);
    lPoints[1] := Point(lPos.X+lSize,     lPos.Y+1);
    lPoints[2] := Point(lPos.X+lSizeHalf, lPos.Y+1+lSizeHalf);
  end;
  ADest.Brush.Style := bsSolid;
  ADest.Brush.Color := FLAT_TEXT;
  ADest.Pen.Style := psSolid;
  ADest.Pen.Color := FLAT_TEXT;
  ADest.Polygon(lPoints);
end;

{ TCDListViewDrawerCommon }

{ ---------- Runtime style / palette switching ---------- }

{ A runtime palette change must re-create every cached control image: the
  framebuffer backends re-run LCL paint only for a TCDWinControl whose
  InvalidateCount is non-zero. Invalidating the form alone leaves every child
  blitting its old bitmap with the previous palette. }
procedure CDInvalidateWinControlTree(AControl: TWinControl);
var
  i: Integer;
begin
  if AControl = nil then Exit;
  AControl.Invalidate;
  for i := 0 to AControl.ControlCount - 1 do
    if AControl.Controls[i] is TWinControl then
      CDInvalidateWinControlTree(TWinControl(AControl.Controls[i]));
end;

procedure CDInvalidateAllWindows;
var
  i: Integer;
begin
  for i := 0 to Screen.CustomFormCount - 1 do
    CDInvalidateWinControlTree(Screen.CustomForms[i]);
  { The widgetset tree is a different tree from the LCL tree; the backend
    needs its own invalidation pass for nested controls. }
  if Assigned(CDForceRepaintProc) then CDForceRepaintProc();
end;

procedure CDRefreshAllDrawers;
var
  i: Integer;
  lDrawer: TCDDrawer;
begin
  for i := Ord(Low(TCDDrawStyle)) to Ord(High(TCDDrawStyle)) do
  begin
    lDrawer := GetDrawer(TCDDrawStyle(i));
    if lDrawer <> nil then
    begin
      lDrawer.LoadPalette;
      lDrawer.FallbackPalette.Assign(lDrawer.Palette);
    end;
  end;
  CDInvalidateAllWindows;
end;

function CDFlatPaletteOf(AKind: TCDFlatPaletteKind): TCDFlatPalette;
begin
  Result := CDFlatPresets[AKind];
end;

procedure CDApplyFlatPalette(const APalette: TCDFlatPalette);
begin
  FLAT_ACCENT        := APalette.Accent;
  FLAT_ACCENT_HOVER  := APalette.AccentHover;
  FLAT_ACCENT_PRESS  := APalette.AccentPress;
  FLAT_FACE          := APalette.Face;
  FLAT_FACE_ALT      := APalette.FaceAlt;
  FLAT_HEADER_BG     := APalette.HeaderBg;
  FLAT_BORDER        := APalette.Border;
  FLAT_BORDER_STRONG := APalette.BorderStrong;
  FLAT_TRACK         := APalette.Track;
  FLAT_TEXT          := APalette.Text;
  FLAT_TEXT_DISABLED := APalette.TextDisabled;
end;

procedure SetCDFlatPalette(APalette: TCDFlatPaletteKind);
begin
  if (APalette = fpkCustom) or (APalette = CDFlatPaletteKind) then Exit;
  CDFlatPaletteKind := APalette;
  CDApplyFlatPalette(CDFlatPresets[APalette]);
  CDRefreshAllDrawers;
end;

procedure SetCDFlatPaletteCustom(const APalette: TCDFlatPalette);
begin
  CDApplyFlatPalette(APalette);
  CDFlatPaletteKind := fpkCustom;
  CDRefreshAllDrawers;
end;

function GetCDFlatPaletteKind: TCDFlatPaletteKind;
begin
  Result := CDFlatPaletteKind;
end;

function GetCDFlatPalette: TCDFlatPalette;
begin
  Result.Accent        := FLAT_ACCENT;
  Result.AccentHover   := FLAT_ACCENT_HOVER;
  Result.AccentPress   := FLAT_ACCENT_PRESS;
  Result.Face          := FLAT_FACE;
  Result.FaceAlt       := FLAT_FACE_ALT;
  Result.HeaderBg      := FLAT_HEADER_BG;
  Result.Border        := FLAT_BORDER;
  Result.BorderStrong  := FLAT_BORDER_STRONG;
  Result.Track         := FLAT_TRACK;
  Result.Text          := FLAT_TEXT;
  Result.TextDisabled  := FLAT_TEXT_DISABLED;
end;

procedure SetCDDefaultStyle(AStyle: TCDDrawStyle);
begin
  if (AStyle = dsDefault) or (GetDrawer(AStyle) = nil) then Exit;
  if DefaultStyle = AStyle then Exit;
  DefaultStyle := AStyle;
  CDRefreshAllDrawers;
end;

function GetCDDefaultStyle: TCDDrawStyle;
begin
  Result := DefaultStyle;
end;

initialization
  RegisterDrawer(TCDDrawerCommon.Create, dsCommon);
  RegisterDrawer(TCDDrawerFlat.Create, dsExtra1);
  DefaultStyle := dsExtra1;
end.

