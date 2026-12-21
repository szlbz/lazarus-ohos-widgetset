{ lclapp.pas - LCL demo application for OpenHarmony.

  SQLite CRUD demo: TEdit / TComboBox / TMemo / TDBGrid + SQLite3.

  Built as a shared library (liblclapp.so) loaded by the NAPI bridge.
  The C ABI:

    OHOS_LCL_Start(window, width, height) : Integer
    OHOS_LCL_Resize(width, height)        : Integer
    OHOS_LCL_Pointer(action, id, x, y)    : Integer
    OHOS_LCL_Stop                         : Integer
    OHOS_LCL_SetFilesDir(dir)             : Integer   (app sandbox dir from ArkTS)
    OHOS_LCL_SetKeyboardHook(proc)        : Integer   (native -> show/hide IME)
    OHOS_LCL_Text(utf8, len)              : Integer   (IME: committed text)
    OHOS_LCL_Key(keycode)                 : Integer   (IME: backspace/enter/...)

  NAPI callbacks only enqueue events; all LCL calls run on one Pascal
  thread. The widgetset drains our queue from TCDWidgetSet.AppProcessMessages
  through the OHOSProcessExternalEvents hook in ohoscore.pas.
}
library lclapp;

{$mode objfpc}{$H+}
{$packrecords c}

uses
  cthreads,
  Classes, SysUtils, Types,
  ohoscore, customdrawn_ohosproc, customdrawnint,
  Interfaces, Forms, StdCtrls, Controls, ExtCtrls, Graphics, Dialogs,
  Grids, DB, BufDataset, DBGrids,
  controlwall,
  ohosnullprinter,
  LR_Class, LR_View, LR_Desgn,
  lr_e_fclpdf, lr_e_ofd,
  ohos_savehook,
  sqlite3min;

const
  { keep in sync with ohoscore.pas }
  ACT_DOWN   = 0;
  ACT_MOVE   = 1;
  ACT_UP     = 2;
  ACT_TEXT   = 10;
  ACT_KEY    = 11;
  ACT_SETTEXT = 12;
  ACT_INPUTDONE = 13;
  ACT_SETSEL = 14;
  ACT_CLIPOP = 16;
  ACT_RESIZE = 100;

  { 内置示例报表（QF_Lazreport 的原生 XML 格式）。不依赖外部文件，
    预览和设计两个入口共用同一份报表对象。 }
  DemoReportXML =
    '<?xml version="1.0" encoding="utf-8"?>' + LineEnding +
    '<CONFIG><LazReport>' +
    '<Version Value="27"/><Title Value="LCL OHOS 示例报表"/>' +
    '<Subject Value=""/><KeyWords Value=""/><Comments Value=""/>' +
    '<ReportCreateDate Value="2026-12-05 00:00:00"/>' +
    '<ReportLastChange Value="2026-12-05 00:00:00"/>' +
    '<Pages><PrintToDefault Value="False"/><DoublePass Value="False"/>' +
    '<SelectedPrinter Value=""/><PageCount Value="1"/><Page1>' +
    '<Name Value="Page1"/><ClassName Value="TfrPageReport"/>' +
    '<Visible Value="True"/><Width Value="595"/><Height Value="842"/>' +
    '<Script Value=""/><PgSize Value="9"/>' +
    '<Margins><left Value="36"/><Top Value="36"/>' +
    '<Right Value="36"/><Bottom Value="36"/></Margins>' +
    '<Orientation Value="poPortrait"/><UseMargins Value="True"/>' +
    '<PrintToPrevPage Value="False"/><ColCount Value="0"/>' +
    '<ColGap Value="0"/><LayoutOrder Value="loColumns"/>' +
    '<ObjectCount Value="2"/>' +
    '<Object1><Name Value="ReportTitle1"/>' +
    '<ClassName Value="TfrBandView"/><Visible Value="True"/>' +
    '<Typ Value="gtBand"/><StreamMode Value="0"/>' +
    '<Size><Left Value="0"/><Top Value="40"/>' +
    '<Width Value="523"/><Height Value="40"/></Size>' +
    '<Flags Value="48"/><Data><Script Value=""/></Data>' +
    '<Tag Value=""/><FURLInfo Value=""/>' +
    '<BandType Value="btReportTitle"/><Condition Value=""/>' +
    '<DatasetStr Value=""/></Object1>' +
    '<Object2><Name Value="Memo1"/>' +
    '<ClassName Value="TfrMemoView"/><Visible Value="True"/>' +
    '<Typ Value="gtMemo"/><StreamMode Value="0"/>' +
    '<Size><Left Value="36"/><Top Value="44"/>' +
    '<Width Value="480"/><Height Value="34"/></Size>' +
    '<Flags Value="3"/><FillColor Value="clNone"/>' +
    '<Frames><FrameColor Value="clBlack"/>' +
    '<FrameStyle Value="frsSolid"/><FrameWidth Value="1"/>' +
    '<FrameBorders Value=""/></Frames>' +
    '<Data><Format Value="556"/><FormatStr Value=""/>' +
    '<Memo Value="LCL OHOS 报表预览示例"/><Script Value=""/>' +
    '<OnClick Value=""/><OnMouseEnter Value=""/>' +
    '<OnMouseLeave Value=""/><DetailReport Value=""/></Data>' +
    '<Tag Value=""/><FURLInfo Value=""/>' +
    '<Font><Name Value="Arial"/><Size Value="14"/>' +
    '<Color Value="clBlack"/><Charset Value="0"/>' +
    '<Style Value="fsBold"/></Font>' +
    '<Alignment Value="taCenter"/><Layout Value="tlTop"/>' +
    '<Angle Value="0"/><Justify Value="False"/>' +
    '<Cursor Value="-21"/></Object2>' +
    '</Page1></Pages></LazReport></CONFIG>';

  KEY_BACKSPACE = 8;
  KEY_ENTER     = 13;
  KEY_DELETE    = 46;
  { HarmonyOS KeyCode：Tab（Shift+Tab 以负值表示）、空格、回车。 }
  KEY_TAB       = 2049;
  KEY_SPACE     = 2050;
  KEY_ENTER_OS  = 2054;


type
  TDemoForm = class(TForm)
  private
    FHead: TLabel;
    FLblName, FLblCity, FLblNote: TLabel;
    FNameEdit: TEdit;
    FCityCombo: TComboBox;
    FNoteMemo: TMemo;
    FBtnAdd, FBtnSave, FBtnDel, FBtnRefresh, FBtnWall: TButton;
    FBtnReportPreview, FBtnReportDesign: TButton;
    FBtnWinDemo: TButton;
    FBtnDiag: TButton;  { 弹窗/提示验证入口：MessageDlg + InputBox + Hint }
    { 窗口管理演示窗体：bsSizeable 无模式窗口，用来验证 OHOS 后端的
      标题栏拖动 / 边框缩放 / 关闭按钮 / 点击置顶。 }
    FWinDemo: TForm;
    FWinDemoLbl: TLabel;
    FReport: TfrReport;
    FGrid: TDBGrid;
    FStatus: TLabel;
    FDB: TSQLiteDB;
    { 表格不再手工填字符串：TBufDataSet 当数据集中转站，TDataSource 把游标
      接到 TDBGrid 上。表格画什么、选中哪一行都由数据集的当前记录决定。 }
    FData: TBufDataSet;
    FDS: TDataSource;
    { TDBGrid 首列是行指示器（dgIndicator），数据列是 Columns[0..3]。 }
    FColID, FColName, FColCity, FColNote: TColumn;
    { RefreshGrid 期间禁止 AfterScroll 回填表单：重建数据集会让游标乱跳，
      反过来把旧行数据塞回输入框。 }
    FRefreshing: Boolean;
    procedure DoLayout;
    procedure SetupGridColumns;
    { 数据层 }
    procedure OpenDatabase;
    procedure InitDataset;
    procedure RefreshGrid(const ASelectID: Int64 = -1);
    procedure LoadRowToFields;
    procedure ClearFields;
    procedure SetNote(const AText: string);
    function CurrentID: Int64;
    { 事件 }
    procedure FormResize(Sender: TObject);
    procedure BtnAddClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
    procedure BtnDelClick(Sender: TObject);
    procedure BtnRefreshClick(Sender: TObject);
    procedure BtnWallClick(Sender: TObject);
    procedure BtnReportPreviewClick(Sender: TObject);
    procedure BtnReportDesignClick(Sender: TObject);
    procedure BtnWinDemoClick(Sender: TObject);
    procedure BtnDiagClick(Sender: TObject);  { 弹窗/提示链验证 }
    procedure WinDemoClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure WallClosed(Sender: TObject);
    procedure DataAfterScroll(DataSet: TDataSet);
    procedure GridDrawColumnCell(Sender: TObject; const ARect: TRect;
      ACol: Integer; AColumn: TColumn; AState: TGridDrawState);
    procedure GridMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure EditEnter(Sender: TObject);
    procedure EditExit(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

  TQueuedEvent = record
    Action: LongInt;
    Key: LongInt;
    X, Y: Single;
    Text: string;
    { 覆盖层（ArkTS TextInput/TextArea）的选区，单位是 UTF-16 码元。
      -1 表示"这次没有携带选区信息"。 }
    SelStart, SelEnd: Integer;
  end;

  { native 侧的软键盘回调：want=1 时给出控件在屏幕上的矩形（物理像素）、
    字号（物理像素）和当前文本，want=0 表示收起。 }
  TKeyboardProc = procedure(AWant, AX, AY, AW, AH, AFont, AMulti: LongInt;
    AText: PAnsiChar); cdecl;

var
  GEventList: TList = nil;
  GEventLock: TRTLCriticalSection;
  GThreadID: TThreadID = 0;
  GForm: TDemoForm = nil;
  GFilesDir: string = '';
  GKeyboardHook: TKeyboardProc = nil;
  { px per dp × 100, handed over by ArkTS.  真机 densityPixels=1.5 这类小数
    必须保留：早先用 Round(1.5)=2 会把整套 UI 放大 33%，在 1920x1080 上
    表现为文字控件偏大、一屏放不下、控件互相挤压。定点 150 表示 1.5px/dp。
    Falls back to 300 (3.0, a typical phone). }
  GDensity: Integer = 300;

{ 集合里所有字号都按 dp 写，但 LCL 的 Font.Size 是磅（pt）：96dpi 下
  1pt = 4/3 px。直接写 N * S div 100 会把字放大 33%，比系统状态栏那行
  "没有 SIM 卡"明显偏大。这里按 dp -> pt 换算，3/4 系数即来于此。 }
function FontPt(ADp: Integer): Integer;
var
  D: Integer;
begin
  D := GDensity;
  if D < 100 then D := 100;
  Result := (ADp * D * 3) div 400;
  if Result < 6 then Result := 6;
end;

var
  { IME 文本当前应该插到哪里：由 TEdit/TMemo 的 OnEnter/OnExit 维护。 }
  GActiveText: TCustomEdit = nil;
  { 覆盖层最近一次报告的光标/选区（UTF-16 码元下标，-1 = 未知）。
    文本变化与选区变化是两个独立事件，且到达顺序不保证，所以这里记住
    最新值：ACT_SETTEXT 写完文本后用同一份位置恢复插入点。 }
  GOverlaySelStart: Integer = -1;
  GOverlaySelEnd: Integer = -1;
  { 覆盖层当前是否已按 GActiveText 弹出，避免重复重建。 }
  GOverlayShown: Boolean = False;
  { 剪贴板文本与选区记账（0 基、按字符）。控件自身的 SelStart/SelLength 会
    被覆盖层回推改写，多行控件也设不进可视化选区，复制/剪切/粘贴统一用这份。 }
  GClipText: string = '';
  GClipSelStart: Integer = 0;
  GClipSelLen: Integer = 0;
  { 最近一次推给覆盖层的文本/选区（UTF-16 码元），用于去重。 }
  GLastPushText: string = '';
  GLastPushSelStart: Integer = -2;
  GLastPushSelEnd: Integer = -2;

procedure PushOverlayState; forward;

{ ------------------------------------------------------------------ }
{ 事件队列                                                            }
{ ------------------------------------------------------------------ }

procedure Enqueue(const E: TQueuedEvent); forward;

procedure QueuePointer(AAction: LongInt; AX, AY: Single);
var
  E: TQueuedEvent;
begin
  E.Action := AAction;
  E.X := AX;
  E.Y := AY;
  E.Key := 0;
  E.Text := '';
  Enqueue(E);
end;

procedure Enqueue(const E: TQueuedEvent);
var
  P: ^TQueuedEvent;
begin
  New(P);
  P^ := E;
  EnterCriticalSection(GEventLock);
  try
    if GEventList = nil then GEventList := TList.Create;
    GEventList.Add(P);
  finally
    LeaveCriticalSection(GEventLock);
  end;
end;

{ ------------------------------------------------------------------ }
{ 文本编辑辅助（UTF-8 感知）                                          }
{ ------------------------------------------------------------------ }

{ 去掉 s 末尾一个 UTF-8 字符后的长度 }
function PrevCharPos(const S: string; APos: Integer): Integer;
begin
  Result := APos - 1;
  while (Result > 0) and ((Ord(S[Result + 1]) and $C0) = $80) do
    Dec(Result);
end;

procedure InsertIntoActiveText(const AText: string);
begin
  if GActiveText = nil then Exit;
  GActiveText.SelText := AText;
  GActiveText.Invalidate;
end;

procedure BackspaceActiveText;
var
  P: Integer;
  S: string;
begin
  if GActiveText = nil then Exit;
  if GActiveText.SelLength > 0 then
  begin
    GActiveText.SelText := '';
  end
  else
  begin
    P := GActiveText.SelStart;
    if P > 0 then
    begin
      S := GActiveText.Text;
      GActiveText.Text := Copy(S, 1, PrevCharPos(S, P) - 1) + Copy(S, P + 1, Length(S));
      GActiveText.SelStart := PrevCharPos(S, P);
    end;
  end;
  GActiveText.Invalidate;
end;

procedure DeleteActiveText;
var
  P: Integer;
  S: string;
begin
  if GActiveText = nil then Exit;
  if GActiveText.SelLength > 0 then
  begin
    GActiveText.SelText := '';
  end
  else
  begin
    P := GActiveText.SelStart;
    S := GActiveText.Text;
    if P < Length(S) then
    begin
      GActiveText.Text := Copy(S, 1, P) + Copy(S, P + 2, Length(S));
      GActiveText.SelStart := P;
    end;
  end;
  GActiveText.Invalidate;
end;

{ UTF-16 码元下标 -> 字符（码点）下标。代理对（U+10000 以上）只算一个字符，
  和 CharCount(Text) 的口径一致，剪贴板才能按字符下标切字符串。 }
function OverlayOffsetToChars(const U: UnicodeString; AOff: Integer): Integer;
var
  I, N: Integer;
begin
  N := Length(U);
  if AOff < 0 then AOff := 0;
  if AOff > N then AOff := N;
  Result := 0;
  for I := 1 to AOff do
    if (U[I] < #$D800) or (U[I] > #$DFFF) then
      Inc(Result);
end;

{ UTF-8 字符（码点）数。按首字节判长，不引 LazUTF8。 }
function CharCount(const S: string): Integer;
var
  I, N: Integer;
  B: Byte;
begin
  Result := 0;
  I := 1;
  N := Length(S);
  while I <= N do
  begin
    B := Byte(S[I]);
    if B < $80 then
      Inc(I)
    else if (B and $E0) = $C0 then
      Inc(I, 2)
    else if (B and $F0) = $E0 then
      Inc(I, 3)
    else
      Inc(I, 4);
    Inc(Result);
  end;
end;

{ 多行编辑框某一行行首在全文里的字符偏移（SelStart 用的就是这个口径）。 }
function MemoLineOffset(AMemo: TCustomMemo; ALine: Integer): Integer;
var
  i: Integer;
begin
  Result := 0;
  if AMemo = nil then Exit;
  if ALine > AMemo.Lines.Count - 1 then ALine := AMemo.Lines.Count - 1;
  for i := 0 to ALine - 1 do
    Inc(Result, CharCount(AMemo.Lines.Strings[i]) + 1);
end;

{ 第 AIndex 个字符（1 基）的字节起点；AIndex 超出末尾时返回 Length(S)+1。 }
function CharBytePos(const S: string; AIndex: Integer): Integer;
var
  I, N: Integer;
  B: Byte;
begin
  N := Length(S);
  Result := 1;
  I := 1;
  while (I < AIndex) and (Result <= N) do
  begin
    B := Byte(S[Result]);
    if B < $80 then
      Inc(Result)
    else if (B and $E0) = $C0 then
      Inc(Result, 2)
    else if (B and $F0) = $E0 then
      Inc(Result, 3)
    else
      Inc(Result, 4);
    Inc(I);
  end;
  if Result > N then Result := N + 1;
end;

{ 从第 AStart 个字符（1 基）起取 ACount 个字符。多字节字符不会被切半个。 }
function CharsCopy(const S: string; AStart, ACount: Integer): string;
var
  lFrom, lTo: Integer;
begin
  Result := '';
  if (ACount <= 0) or (S = '') then Exit;
  if AStart < 1 then AStart := 1;
  if ACount > Length(S) then ACount := Length(S) + 1;
  lFrom := CharBytePos(S, AStart);
  lTo := CharBytePos(S, AStart + ACount);
  Result := Copy(S, lFrom, lTo - lFrom);
end;

{ 整体换文本。TMemo 在 CustomDrawn 上直接赋 Text 不刷新，必须走 Lines。 }
procedure ReplaceEditText(ACtl: TCustomEdit; const ANewText: string);
begin
  if ACtl is TCustomMemo then
  begin
    TCustomMemo(ACtl).Lines.BeginUpdate;
    try
      TCustomMemo(ACtl).Lines.Text := ANewText;
    finally
      TCustomMemo(ACtl).Lines.EndUpdate;
    end;
  end
  else
    ACtl.Text := ANewText;
  ACtl.Invalidate;
end;

{ 把插入点放到"第 AIndex 个字符之后"。TMemo 只能按 (列, 行) 设，所以拿
  Lines 逐行累加长度换算。 }
procedure SetCaretByCharIndex(ACtl: TCustomEdit; AIndex: Integer);
var
  lMemo: TCustomMemo;
  lLine, lChars, lCnt, lBreak: Integer;
  lText: string;
begin
  if AIndex < 0 then AIndex := 0;
  if not (ACtl is TCustomMemo) then
  begin
    ACtl.CaretPos := Point(AIndex, 0);
    ACtl.SelStart := AIndex;
    ACtl.SelLength := 0;
    Exit;
  end;
  lMemo := TCustomMemo(ACtl);
  if lMemo.Lines.Count = 0 then
  begin
    ACtl.CaretPos := Point(0, 0);
    Exit;
  end;
  lBreak := CharCount(LineEnding);
  lChars := 0;
  for lLine := 0 to lMemo.Lines.Count - 1 do
  begin
    lText := lMemo.Lines[lLine];
    lCnt := CharCount(lText);
    if AIndex <= lChars + lCnt then
    begin
      ACtl.CaretPos := Point(AIndex - lChars, lLine);
      Exit;
    end;
    Inc(lChars, lCnt + lBreak);
  end;
  ACtl.CaretPos := Point(CharCount(lMemo.Lines[lMemo.Lines.Count - 1]),
    lMemo.Lines.Count - 1);
end;

{ UTF-8 字符下标（LCL 的 CaretPos/SelStart 用的单位）-> UTF-16 码元下标
  （ArkUI 的 API 用的单位）。中文 1 换 1，增补平面字符算 2。 }
function U16IndexAtChars(const S: string; AChars: Integer): Integer;
var
  I, N, LChars: Integer;
  B: Byte;
begin
  Result := 0;
  if AChars <= 0 then Exit;
  I := 1;
  N := Length(S);
  LChars := 0;
  while (I <= N) and (LChars < AChars) do
  begin
    B := Byte(S[I]);
    if B < $80 then
      Inc(I)
    else if (B and $E0) = $C0 then
      Inc(I, 2)
    else if (B and $F0) = $E0 then
      Inc(I, 3)
    else
    begin
      Inc(I, 4);
      Inc(Result);
    end;
    Inc(Result);
    Inc(LChars);
  end;
end;

{ 覆盖层对鼠标/键盘穿透，LCL 侧的定位、拖选、替换都要回推给 ArkTS 覆盖层：
  want=2 的 x/y 是 UTF-16 码元下标的 (selStart, selEnd)，text 是完整文本。 }
procedure PushOverlayState;
var
  S: string;
  lSelStart, lSelLen, lStart16, lEnd16: Integer;
begin
  if (GKeyboardHook = nil) or (GActiveText = nil) or (not GOverlayShown) then Exit;

  S := GActiveText.Text;
  if GActiveText is TCustomMemo then
  begin
    lSelStart := GClipSelStart;
    lSelLen := GClipSelLen;
  end
  else
  begin
    lSelStart := GActiveText.SelStart;
    lSelLen := GActiveText.SelLength;
  end;
  if lSelStart < 0 then lSelStart := 0;
  if lSelLen < 0 then
  begin
    Dec(lSelStart, lSelLen);
    lSelLen := -lSelLen;
    if lSelStart < 0 then lSelStart := 0;
  end;

  lStart16 := U16IndexAtChars(S, lSelStart);
  lEnd16 := U16IndexAtChars(S, lSelStart + lSelLen);

  if (S = GLastPushText) and (lStart16 = GLastPushSelStart)
     and (lEnd16 = GLastPushSelEnd) then Exit;

  GLastPushText := S;
  GLastPushSelStart := lStart16;
  GLastPushSelEnd := lEnd16;
  GKeyboardHook(2, lStart16, lEnd16, 0, 0, 0, 0, PAnsiChar(AnsiString(S)));
end;

{ 复制/剪切/粘贴/全选在 LCL 这侧做：文本归 LCL 所有，按字符（UTF-8）切字符串
  不会切坏多字节汉字；选区用 GClipSelStart/GClipSelLen 记账（0 基、按字符）。 }
procedure DoClipOp(AOp: Integer);
var
  lText, lPre, lPost: string;
  lCount, lStart, lLen: Integer;
begin
  if GActiveText = nil then Exit;

  lText := GActiveText.Text;
  lCount := CharCount(lText);
  lStart := GClipSelStart;
  lLen := GClipSelLen;
  if lStart < 0 then lStart := 0;
  if lStart > lCount then lStart := lCount;
  if lLen < 0 then lLen := 0;
  if lStart + lLen > lCount then lLen := lCount - lStart;

  case AOp of
    0: { 全选 }
      begin
        GClipSelStart := 0;
        GClipSelLen := lCount;
        GActiveText.SelStart := 0;
        GActiveText.SelLength := lCount;
      end;
    1: { 复制 }
      begin
        if lLen = 0 then Exit;
        GClipText := CharsCopy(lText, lStart + 1, lLen);
      end;
    2: { 剪切 }
      begin
        if lLen = 0 then Exit;
        GClipText := CharsCopy(lText, lStart + 1, lLen);
        lPre := CharsCopy(lText, 1, lStart);
        lPost := CharsCopy(lText, lStart + lLen + 1, MaxInt);
        ReplaceEditText(GActiveText, lPre + lPost);
        GClipSelStart := lStart;
        GClipSelLen := 0;
        SetCaretByCharIndex(GActiveText, lStart);
      end;
    3: { 粘贴：有选区就替换，没有就插在插入点 }
      begin
        if GClipText = '' then Exit;
        lPre := CharsCopy(lText, 1, lStart);
        lPost := CharsCopy(lText, lStart + lLen + 1, MaxInt);
        ReplaceEditText(GActiveText, lPre + GClipText + lPost);
        GClipSelStart := lStart + CharCount(GClipText);
        GClipSelLen := 0;
        SetCaretByCharIndex(GActiveText, GClipSelStart);
      end;
  end;
  if AOp >= 2 then
  begin
    GActiveText.SelLength := 0;
    if GActiveText is TCustomMemo then
      GActiveText.SelStart := GClipSelStart
    else
      GActiveText.SelStart := lStart;
    SetCaretByCharIndex(GActiveText, GClipSelStart);
  end;
  GActiveText.Invalidate;
  GLastPushText := '';
  GLastPushSelStart := -2;
  GLastPushSelEnd := -2;
  PushOverlayState;
end;

function NextTabControl(AForm: TCustomForm; ACurrent: TWinControl;
  AForward: Boolean): TWinControl;
var
  I, CurOrder, BestOrder: Integer;
  C: TControl;
  W: TWinControl;
  List: array of TWinControl;
begin
  Result := nil;
  if (AForm = nil) or (ACurrent = nil) then Exit;
  SetLength(List, 0);
  for I := 0 to AForm.ControlCount - 1 do
  begin
    C := AForm.Controls[I];
    if (C is TWinControl) and C.Visible and C.Enabled
       and TWinControl(C).TabStop then
    begin
      SetLength(List, Length(List) + 1);
      List[High(List)] := TWinControl(C);
    end;
  end;
  CurOrder := ACurrent.TabOrder;
  BestOrder := -1;
  W := nil;
  for I := 0 to High(List) do
  begin
    if List[I] = ACurrent then Continue;
    if AForward then
    begin
      if (List[I].TabOrder > CurOrder)
         and ((W = nil) or (List[I].TabOrder < BestOrder)) then
      begin
        W := List[I];
        BestOrder := W.TabOrder;
      end;
    end
    else
    begin
      if (List[I].TabOrder < CurOrder)
         and ((W = nil) or (List[I].TabOrder > BestOrder)) then
      begin
        W := List[I];
        BestOrder := W.TabOrder;
      end;
    end;
  end;
  if W <> nil then Exit(W);
  { 到头了：绕回最前/最后 }
  for I := 0 to High(List) do
  begin
    if List[I] = ACurrent then Continue;
    if W = nil then
    begin
      W := List[I];
      BestOrder := W.TabOrder;
    end
    else if (AForward and (List[I].TabOrder < BestOrder))
         or ((not AForward) and (List[I].TabOrder > BestOrder)) then
    begin
      W := List[I];
      BestOrder := W.TabOrder;
    end;
  end;
  Result := W;
end;

{ 当前有键盘焦点的 LCL 控件：CustomDrawn 的文本控件内部还有一个注入的
  TCDIntfEdit，焦点会落在它身上，按 Parent 归并回外层的 TEdit/TMemo。 }
function CurrentFocusControl: TControl;
var
  C: TControl;
begin
  C := Screen.ActiveControl;
  if (C <> nil) and (not (C is TCustomEdit)) and (C.Parent is TCustomEdit) then
    C := C.Parent;
  Result := C;
end;

procedure HandleKey(AKey: LongInt);
var
  F: TCustomForm;
  Cur: TControl;
  Next: TWinControl;
begin
  case AKey of
    KEY_BACKSPACE: BackspaceActiveText;
    KEY_DELETE: DeleteActiveText;
    KEY_TAB, -KEY_TAB:
      begin
        { 焦点在非文本控件（按钮等）上时没有覆盖层，但 Tab 仍要能把焦点
          移到下一个 TabStop 控件，所以不依赖 GActiveText。 }
        Cur := CurrentFocusControl;
        if Cur is TWinControl then
        begin
          F := GetParentForm(Cur, False);
          if F <> nil then
          begin
            Next := NextTabControl(F, TWinControl(Cur), AKey = KEY_TAB);
            if Next <> nil then
              Next.SetFocus;
          end;
        end;
      end;
    KEY_SPACE, KEY_ENTER_OS:
      begin
        Cur := CurrentFocusControl;
        if (Cur is TButton) and TButton(Cur).Enabled then
          TButton(Cur).Click;
      end;
  end;
end;

{ 把 UTF-16 码元下标换算成 (行, 列) 的"字符"下标。 }
procedure OverlayOffsetToPos(const U: UnicodeString; AOff: Integer;
  out ALine, ACol: Integer);
var
  I, N: Integer;
begin
  N := Length(U);
  if AOff < 0 then AOff := 0;
  if AOff > N then AOff := N;
  ALine := 0;
  ACol := 0;
  for I := 1 to AOff do
  begin
    if (U[I] = #10) or (U[I] = #13) then
    begin
      Inc(ALine);
      ACol := 0;
    end
    else
      Inc(ACol);
  end;
end;

{ 覆盖层 -> LCL 控件的光标/选区同步。

  之前这里只有一个问题：ACT_SETTEXT 每次写完文本都无条件把 SelStart 设到
  末尾。覆盖层（透明 TextInput）把整串文本回传，于是不管用户按方向键、Home/
  End，还是在文本中间点一下，插入点都被拽回末尾 —— 表现为"光标不能移动"。

  现在 ArkTS 侧通过 onTextSelectionChange 把 (selectionStart, selectionEnd)
  一起送回来。两个坑：
  1. ArkTS 的下标是 UTF-16 码元，而 TCDEdit 的 CaretPos/SelStart 是"字符"
     下标（内部用 UTF8Copy 切字符串），中文必须转换，否则位置全错。
  2. TMemo 的插入点是 (列, 行)，只能通过 CaretPos 设置；单行 TEdit 永远
     只有第 0 行。 }
procedure ApplyOverlaySelection(ASelStart16, ASelEnd16: Integer);
var
  U: UnicodeString;
  StartLine, StartCol, EndLine, EndCol, LineCount: Integer;
  lMemo: TCustomMemo;
  lSA, lEA: Integer;
begin
  if GActiveText = nil then Exit;

  U := UTF8Decode(GActiveText.Text);
  OverlayOffsetToPos(U, ASelStart16, StartLine, StartCol);
  OverlayOffsetToPos(U, ASelEnd16, EndLine, EndCol);

  if GActiveText is TCustomMemo then
    LineCount := TCustomMemo(GActiveText).Lines.Count
  else
  begin
    LineCount := 1;
    StartLine := 0;
    EndLine := 0;
    { 单行控件的 StartCol/EndCol 必须原样保留：不能把选区起点压成终点。 }
  end;
  if LineCount < 1 then LineCount := 1;
  if StartLine >= LineCount then StartLine := LineCount - 1;
  if EndLine >= LineCount then EndLine := LineCount - 1;
  if StartLine < 0 then StartLine := 0;
  if EndLine < 0 then EndLine := 0;

  if GActiveText is TCustomMemo then
  begin
    { 多行控件的 SelStart 是全文字符偏移，不是行内列号；按行首偏移换算。 }
    lMemo := TCustomMemo(GActiveText);
    lSA := MemoLineOffset(lMemo, StartLine) + StartCol;
    lEA := MemoLineOffset(lMemo, EndLine) + EndCol;
    if lSA <= lEA then
    begin
      GActiveText.SelStart := lSA;
      GActiveText.SelLength := lEA - lSA;
    end
    else
    begin
      GActiveText.SelStart := lEA;
      GActiveText.SelLength := lSA - lEA;
    end;
    GActiveText.CaretPos := Point(EndCol, EndLine);
  end
  else if (StartLine = EndLine) and (StartCol <> EndCol) then
  begin
    { 同一行内有选区：先设锚点与长度，再把插入点放到选区末端。
      注意 SetSelLength 在长度为 0 时会把 CaretPos.X 拉回锚点，所以
      顺序不能反，最后必须显式设一次 CaretPos。 }
    if StartCol < EndCol then
    begin
      GActiveText.SelStart := StartCol;
      GActiveText.SelLength := EndCol - StartCol;
      GActiveText.CaretPos := Point(EndCol, EndLine);
    end
    else
    begin
      GActiveText.SelStart := EndCol;
      GActiveText.SelLength := StartCol - EndCol;
      GActiveText.CaretPos := Point(StartCol, EndLine);
    end;
  end
  else
  begin
    GActiveText.SelLength := 0;
    GActiveText.SelStart := EndCol;
    GActiveText.CaretPos := Point(EndCol, EndLine);
  end;
  GActiveText.Invalidate;
  { 记账选区（0 基、按字符）：复制/剪切/粘贴都按这份区间切字符串。 }
  if ASelStart16 <= ASelEnd16 then
  begin
    GClipSelStart := OverlayOffsetToChars(U, ASelStart16);
    GClipSelLen := OverlayOffsetToChars(U, ASelEnd16) - GClipSelStart;
  end
  else
  begin
    GClipSelStart := OverlayOffsetToChars(U, ASelEnd16);
    GClipSelLen := OverlayOffsetToChars(U, ASelStart16) - GClipSelStart;
  end;
  { 这是覆盖层自己报过来的位置，回推缓存直接对齐，免得推回时来回弹。 }
  GLastPushText := GActiveText.Text;
  GLastPushSelStart := ASelStart16;
  GLastPushSelEnd := ASelEnd16;
end;

{ ------------------------------------------------------------------ }
{ 数据库                                                              }
{ ------------------------------------------------------------------ }

function GetFilesDir: string;
begin
  EnterCriticalSection(GEventLock);
  try
    Result := GFilesDir;
  finally
    LeaveCriticalSection(GEventLock);
  end;
end;

function DemoDBPath: string;
var
  Waited: Integer;
  Dir: string;
begin
  { ArkTS hands us the sandbox dir through OHOS_LCL_SetFilesDir, which can
    arrive a few milliseconds after the surface is created (the Pascal form
    is built on its own thread).  Without the real dir SQLite would have to
    fall back to /data/local/tmp, which the app cannot write. }
  Waited := 0;
  Dir := GetFilesDir;
  while (Dir = '') and (Waited < 2000) do
  begin
    Sleep(20);
    Inc(Waited, 20);
    Dir := GetFilesDir;
  end;
  if Dir = '' then
    Result := '/data/local/tmp/lclcrud.db'
  else
    Result := IncludeTrailingPathDelimiter(Dir) + 'lclcrud.db';
end;

procedure TDemoForm.OpenDatabase;
begin
  FDB := TSQLiteDB.Create(DemoDBPath);
  FDB.Exec('PRAGMA journal_mode=DELETE');
  FDB.Exec(
    'CREATE TABLE IF NOT EXISTS person (' +
    '  id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    '  name TEXT NOT NULL,' +
    '  city TEXT,' +
    '  note TEXT)');
end;

{ 数据集只建一次：FieldDefs 定好字段名/类型/中文标题，CreateDataSet 之后
  这 4 个 TField 就一直存在，TDBGrid 的列可以随时绑定。之后每次刷新只做
  EmptyDataSet + 追加记录，不重建结构 —— 重建会让 TDBGrid 重新链接所有列，
  在 CustomDrawn 上会白屏一帧。 }
procedure TDemoForm.InitDataset;
begin
  FData := TBufDataSet.Create(Self);
  FData.FieldDefs.Add('ID', ftLargeint);
  FData.FieldDefs.Add('NAME', ftString, 64);
  FData.FieldDefs.Add('CITY', ftString, 64);
  FData.FieldDefs.Add('NOTE', ftString, 255);
  FData.CreateDataSet;
  FData.FieldByName('ID').DisplayLabel := 'ID';
  FData.FieldByName('NAME').DisplayLabel := '姓名';
  FData.FieldByName('CITY').DisplayLabel := '城市';
  FData.FieldByName('NOTE').DisplayLabel := '备注';
  FData.AfterScroll := @DataAfterScroll;

  FDS := TDataSource.Create(Self);
  FDS.DataSet := FData;
end;

function TDemoForm.CurrentID: Int64;
begin
  if (FData <> nil) and FData.Active and (not FData.IsEmpty) then
    Result := FData.FieldByName('ID').AsLargeInt
  else
    Result := -1;
end;

{ TMemo.Text 在 CustomDrawn 上没有生效（赋了值画面不变），直接操作 Lines
  才是可靠的写法。 }
procedure TDemoForm.SetNote(const AText: string);
begin
  FNoteMemo.Lines.BeginUpdate;
  try
    FNoteMemo.Lines.Clear;
    if AText <> '' then
      FNoteMemo.Lines.Add(AText);
  finally
    FNoteMemo.Lines.EndUpdate;
  end;
  FNoteMemo.Invalidate;
end;

procedure TDemoForm.ClearFields;
begin
  FNameEdit.Text := '';
  FCityCombo.ItemIndex := 0;
  SetNote('');
end;

{ 单元格只能画单行：把备注里的换行压成空格，否则整格会显示成空白。 }
function OneLine(const S: string): string;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] in [#10, #13] then
      Result[I] := ' ';
end;

{ 用代码构造示例报表：页 + 两个 Memo。QF_Lazreport 的 LoadFromStream
  期望二进制 FRF，不能直接用 XML 文本流加载，否则构造阶段抛异常白屏。 }
procedure BuildDemoReport(AReport: TfrReport);
var
  P: TfrPage;
  M: TfrMemoView;
begin
  if AReport.Pages.Count = 0 then
    P := AReport.Pages.Add
  else
    P := AReport.Pages[0];

  M := TfrMemoView.Create(P);
  M.Left := 36; M.Top := 40; M.Width := 480; M.Height := 40;
  M.Memo.Add('LCL OHOS Report Preview Demo');
  M.Font.Name := 'Arial';
  M.Font.Size := 16;
  M.Font.Style := [fsBold];
  M.Alignment := taCenter;
  M.CalcGaps;
  P.Objects.Add(M);

  M := TfrMemoView.Create(P);
  M.Left := 36; M.Top := 100; M.Width := 480; M.Height := 30;
  M.Memo.Add('Report objects built in code. Preview and designer share this report.');
  M.Font.Name := 'Arial';
  M.Font.Size := 11;
  M.Alignment := taCenter;
  M.CalcGaps;
  P.Objects.Add(M);
end;

{ 表单内容跟着数据集当前记录走，键盘 / 鼠标 / 程序移动游标都走这里。 }
procedure TDemoForm.LoadRowToFields;
var
  Idx: Integer;
begin
  if FRefreshing or (FData = nil) or (not FData.Active) or FData.IsEmpty then Exit;
  FNameEdit.Text := FData.FieldByName('NAME').AsString;
  { 注入型 ComboBox 只改 ItemIndex 不会重绘，必须显式刷一次。先复位再赋值，
    保证 setter 一定跑一次。 }
  Idx := FCityCombo.Items.IndexOf(FData.FieldByName('CITY').AsString);
  if FCityCombo.ItemIndex = Idx then
    FCityCombo.ItemIndex := -1;
  FCityCombo.ItemIndex := Idx;
  FCityCombo.Invalidate;
  SetNote(OneLine(FData.FieldByName('NOTE').AsString));
end;

procedure TDemoForm.RefreshGrid(const ASelectID: Int64);
var
  stmt: Psqlite3_stmt;
  rc: LongInt;
begin
  FRefreshing := True;
  try
    FData.DisableControls;
    try
      { TBufDataSet 没有 EmptyDataSet，Close/Open 就是清空全部记录：FieldDefs
        是外部给的，重开会沿用同一套字段，TDBGrid 的列绑定不受影响。 }
      FData.Close;
      FData.Open;

      stmt := nil;
      rc := sqlite3_prepare_v2(FDB.Handle,
        'SELECT id, name, city, IFNULL(note, '''') FROM person ORDER BY id', -1, stmt, nil);
      if rc <> SQLITE_OK then
      begin
        FStatus.Caption := '查询失败: ' + FDB.ErrorMessage;
        Exit;
      end;
      try
        while sqlite3_step(stmt) = SQLITE_ROW do
        begin
          FData.Append;
          FData.FieldByName('ID').AsLargeInt := sqlite3_column_int64(stmt, 0);
          FData.FieldByName('NAME').AsString :=
            string(AnsiString(sqlite3_column_text(stmt, 1)));
          FData.FieldByName('CITY').AsString :=
            string(AnsiString(sqlite3_column_text(stmt, 2)));
          FData.FieldByName('NOTE').AsString :=
            string(AnsiString(sqlite3_column_text(stmt, 3)));
          FData.Post;
        end;
      finally
        sqlite3_finalize(stmt);
      end;

      FData.First;
      { 刷新后回到刚才那一行：按 ID 找，找不到就停在第一条。 }
      if (ASelectID >= 0) and (not FData.IsEmpty) then
      begin
        while (not FData.Eof) and (FData.FieldByName('ID').AsLargeInt <> ASelectID) do
          FData.Next;
        if FData.Eof then
          FData.First;
      end;
    finally
      FData.EnableControls;
    end;
  finally
    FRefreshing := False;
  end;

  FGrid.Invalidate;
  if not FData.IsEmpty then
    LoadRowToFields
  else
    ClearFields;
  FStatus.Caption := Format('共 %d 条记录', [FData.RecordCount]);
end;

{ ------------------------------------------------------------------ }
{ 窗体                                                                }
{ ------------------------------------------------------------------ }

constructor TDemoForm.Create(AOwner: TComponent);
var
  I: Integer;
  Cities: array[0..5] of string;
begin
  inherited Create(AOwner);
  Caption := 'LCL SQLite CRUD';

  { OHOS 后端按 XComponent 的 Surface 像素尺寸绘制（TOHOSWindowInfo.Present），
    所以窗体直接开成一样大，blit 就是 1:1，文字不会糊。 }
  BorderStyle := bsNone;
  if (OHOSWindowWidth > 0) and (OHOSWindowHeight > 0) then
  begin
    Width := Integer(OHOSWindowWidth);
    Height := Integer(OHOSWindowHeight);
  end
  else
  begin
    Width := 1153;
    Height := 1684;
  end;

  OpenDatabase;
  InitDataset;

  FHead := TLabel.Create(Self);
  FHead.Parent := Self;
  FHead.Alignment := taCenter;
  FHead.Layout := tlCenter;
  FHead.Caption := 'SQLite 增删改查';

  FLblName := TLabel.Create(Self);
  FLblName.Parent := Self;
  FLblName.Caption := '姓名';

  FLblCity := TLabel.Create(Self);
  FLblCity.Parent := Self;
  FLblCity.Caption := '城市';

  FLblNote := TLabel.Create(Self);
  FLblNote.Parent := Self;
  FLblNote.Caption := '备注';

  FNameEdit := TEdit.Create(Self);
  FNameEdit.Parent := Self;
  FNameEdit.Text := '';
  { AutoSelect 默认 True：控件一拿到焦点就全选，蓝色选块会盖在 LCL 自绘的
    文字上，看起来像是覆盖层错位。关掉它。 }
  FNameEdit.AutoSelect := False;
  FNameEdit.OnEnter := @EditEnter;
  FNameEdit.OnExit := @EditExit;

  FCityCombo := TComboBox.Create(Self);
  FCityCombo.Parent := Self;
  { csDropDownList：只读，只能从列表里选。下拉列表由 widgetset 负责画出来
    （见 lcl/interfaces/ohos/customdrawnwsstdctrls.pas 的 TCDDropDownList），
    程序这边不需要任何配合代码。 }
  FCityCombo.Style := csDropDownList;
  { 窗体自己按 dp 布局，高度是算好给的，不要让 AutoSize 再按字号改一遍。 }
  FCityCombo.AutoSize := False;
  Cities[0] := '北京';
  Cities[1] := '上海';
  Cities[2] := '广州';
  Cities[3] := '深圳';
  Cities[4] := '成都';
  Cities[5] := '西安';
  for I := 0 to High(Cities) do
    FCityCombo.Items.Add(Cities[I]);
  FCityCombo.ItemIndex := 0;

  FNoteMemo := TMemo.Create(Self);
  FNoteMemo.Parent := Self;
  FNoteMemo.Lines.Clear;
  FNoteMemo.OnEnter := @EditEnter;
  FNoteMemo.OnExit := @EditExit;

  FBtnAdd := TButton.Create(Self);
  FBtnAdd.Parent := Self;
  FBtnAdd.Caption := '新增';
  FBtnAdd.OnClick := @BtnAddClick;

  FBtnSave := TButton.Create(Self);
  FBtnSave.Parent := Self;
  FBtnSave.Caption := '保存修改';
  FBtnSave.OnClick := @BtnSaveClick;

  FBtnDel := TButton.Create(Self);
  FBtnDel.Parent := Self;
  FBtnDel.Caption := '删除';
  FBtnDel.OnClick := @BtnDelClick;

  FBtnRefresh := TButton.Create(Self);
  FBtnRefresh.Parent := Self;
  FBtnRefresh.Caption := '刷新';
  FBtnRefresh.OnClick := @BtnRefreshClick;

  FBtnWall := TButton.Create(Self);
  FBtnWall.Parent := Self;
  FBtnWall.Caption := '控件';
  FBtnWall.OnClick := @BtnWallClick;

  FBtnReportPreview := TButton.Create(Self);
  FBtnReportPreview.Parent := Self;
  FBtnReportPreview.Caption := '报表预览';
  FBtnReportPreview.OnClick := @BtnReportPreviewClick;

  FBtnReportDesign := TButton.Create(Self);
  FBtnReportDesign.Parent := Self;
  FBtnReportDesign.Caption := '报表设计';
  FBtnReportDesign.OnClick := @BtnReportDesignClick;

  FBtnWinDemo := TButton.Create(Self);
  FBtnWinDemo.Parent := Self;
  FBtnWinDemo.Caption := '窗口';
  FBtnWinDemo.OnClick := @BtnWinDemoClick;

  { 弹窗/提示链验证入口：点击依次弹 MessageDlg、InputBox；悬停验证 Hint。
    Hint 必须开 ShowHint 且不设 ParentShowHint。 }
  FBtnDiag := TButton.Create(Self);
  FBtnDiag.Parent := Self;
  FBtnDiag.Caption := '提示';
  FBtnDiag.OnClick := @BtnDiagClick;
  FBtnDiag.ShowHint := True;
  FBtnDiag.Hint := '这是悬停提示测试：弹窗与 Hint 链路审计';

  { 报表对象用代码直接构造。QF_Lazreport 的 LoadFromStream 只接受二进制
    FRF（XML 要走 TLrXMLConfig），手写 XML 会被当成 FRF 解析而抛异常，
    在窗体构造阶段中断会让整个应用白屏。这里建一个页 + 两个 Memo，
    预览和报表设计共用一个报表对象。 }
  FReport := TfrReport.Create(Self);
  BuildDemoReport(FReport);

  { TDBGrid 是纯 LCL 控件（TCustomGrid 后代），绘制全部走 CustomDrawn 的
    画布，不需要 widgetset 提供原生表格。列宽、行高、标题、滚动条都由
    TDBGrid 自己管，比 TStringGrid 手工填字符串省事得多。
    dgRowSelect：整行选中、单元格不可就地编辑（编辑走左边的表单按钮）；
    dgIndicator：最左边多一列行指示器，所以数据列从 Columns[0] 起算。 }
  FGrid := TDBGrid.Create(Self);
  FGrid.Parent := Self;
  FGrid.Options := [dgTitles, dgIndicator, dgRowSelect, dgColLines, dgRowLines,
    dgColumnResize, dgTabs, dgAlwaysShowSelection];
  FGrid.Color := clWhite;
  FGrid.FixedColor := $00F0F0F0;
  FGrid.DataSource := FDS;
  FGrid.OnMouseDown := @GridMouseDown;
  FGrid.DefaultDrawing := False;
  FGrid.OnDrawColumnCell := @GridDrawColumnCell;
  SetupGridColumns;

  FStatus := TLabel.Create(Self);
  FStatus.Parent := Self;
  FStatus.Caption := '就绪';

  { 纯代码建窗体时 Align 不可靠（TControl.SetAlign 只打标记，依赖父控件
    调 AlignControls），所以统一用显式 SetBounds + OnResize。 }
  OnResize := @FormResize;
  DoLayout;

  { 只在表为空时灌演示数据：幂等，避免重复启动时再插一遍。 }
  if FDB.ScalarInt('SELECT COUNT(*) FROM person') = 0 then
  begin
    FDB.ExecParams('INSERT INTO person(name, city, note) VALUES(?, ?, ?)',
      ['张三', '北京', '第一条演示数据']);
    FDB.ExecParams('INSERT INTO person(name, city, note) VALUES(?, ?, ?)',
      ['李四', '上海', '第二条演示数据']);
    FDB.ExecParams('INSERT INTO person(name, city, note) VALUES(?, ?, ?)',
      ['王五', '深圳', '第三条演示数据']);
  end;
  RefreshGrid(-1);
end;

destructor TDemoForm.Destroy;
begin
  FreeAndNil(FDB);
  inherited Destroy;
end;

procedure TDemoForm.FormResize(Sender: TObject);
begin
  if (FGrid = nil) or (FNameEdit = nil) then Exit;
  DoLayout;
end;

{ 显式建列而不是让 TDBGrid 自动生成：自动列要等数据集链接完成才出现，
  而 DoLayout 在窗体构造期间就要设列宽。 }
procedure TDemoForm.SetupGridColumns;

  function AddCol(const AField, ATitle: string; AWidth: Integer): TColumn;
  begin
    Result := FGrid.Columns.Add;
    Result.FieldName := AField;
    Result.Title.Caption := ATitle;
    Result.Width := AWidth;
  end;

begin
  FGrid.Columns.Clear;
  FColID := AddCol('ID', 'ID', 56);
  FColName := AddCol('NAME', '姓名', 110);
  FColCity := AddCol('CITY', '城市', 90);
  FColNote := AddCol('NOTE', '备注', 220);
end;

procedure TDemoForm.DoLayout;
var
  S, Wdp, Hdp: Integer;
  PadH, HeadH, StatusH, RowH, Gap, LblW, MemoH, BtnH: Integer;
  Y, BtnW, GridTop, GridH: Integer;
  LeftW, RightX, RightW: Integer;
begin
  { The surface is in physical pixels; laying out in raw pixels gives ~5dp
    text.  Everything below is expressed in dp and multiplied by S/100.
    S is density×100 (e.g. 150 for 1.5px/dp) so fractional densities survive. }
  S := GDensity;
  if S < 100 then S := 100;
  Wdp := (ClientWidth * 100) div S;
  Hdp := (ClientHeight * 100) div S;

  PadH := 16;
  HeadH := 56;
  StatusH := 44;
  RowH := 58;
  Gap := 12;
  LblW := 72;
  MemoH := 140;
  BtnH := 56;

  if Assigned(FHead) then
  begin
    FHead.Font.Size := FontPt(18);
    FHead.SetBounds(0, PadH * S div 100, Wdp * S div 100, HeadH * S div 100);
  end;

  { Gallery entry point: top right corner, clear of the title. }
  if Assigned(FBtnWall) then
  begin
    FBtnWall.Font.Size := FontPt(13);
    FBtnWall.SetBounds((Wdp - 88) * S div 100, (PadH + 6) * S div 100, 80 * S div 100, 40 * S div 100);
  end;
  { 弹窗/提示测试按钮，放在窗口演示按钮左边。 }
  if Assigned(FBtnDiag) then
  begin
    FBtnDiag.Font.Size := FontPt(12);
    FBtnDiag.SetBounds((Wdp - 430) * S div 100, (PadH + 6) * S div 100,
      80 * S div 100, 40 * S div 100);
  end;
  { 窗口管理演示入口，放在报表预览左边。 }
  if Assigned(FBtnWinDemo) then
  begin
    FBtnWinDemo.Font.Size := FontPt(12);
    FBtnWinDemo.SetBounds((Wdp - 344) * S div 100, (PadH + 6) * S div 100,
      82 * S div 100, 40 * S div 100);
  end;
  if Assigned(FBtnReportPreview) then
  begin
    FBtnReportPreview.Font.Size := FontPt(12);
    FBtnReportPreview.SetBounds((Wdp - 258) * S div 100, (PadH + 6) * S div 100,
      82 * S div 100, 40 * S div 100);
  end;
  if Assigned(FBtnReportDesign) then
  begin
    FBtnReportDesign.Font.Size := FontPt(12);
    FBtnReportDesign.SetBounds((Wdp - 172) * S div 100, (PadH + 6) * S div 100,
      82 * S div 100, 40 * S div 100);
  end;

  { Wide window (PC mode / landscape): form on the left, grid on the right. }
  if Wdp >= 600 then
  begin
    LeftW := 360;
    if LeftW > (Wdp - 3 * PadH) div 2 then LeftW := (Wdp - 3 * PadH) div 2;
    RightX := PadH + LeftW + Gap;
    RightW := Wdp - PadH - RightX;

    Y := PadH + HeadH + 8;

    FLblName.Font.Size := FontPt(13);
    FLblName.SetBounds(PadH * S div 100, (Y + 14) * S div 100, LblW * S div 100, RowH * S div 100);
    FNameEdit.Font.Size := FontPt(15);
    FNameEdit.SetBounds((PadH + LblW) * S div 100, Y * S div 100, (LeftW - LblW) * S div 100, RowH * S div 100);
    Inc(Y, RowH + Gap);

    FLblCity.Font.Size := FontPt(13);
    FLblCity.SetBounds(PadH * S div 100, (Y + 14) * S div 100, LblW * S div 100, RowH * S div 100);
    FCityCombo.Font.Size := FontPt(15);
    FCityCombo.SetBounds((PadH + LblW) * S div 100, Y * S div 100, (LeftW - LblW) * S div 100, RowH * S div 100);
    Inc(Y, RowH + Gap);

    FLblNote.Font.Size := FontPt(13);
    FLblNote.SetBounds(PadH * S div 100, (Y + 14) * S div 100, LblW * S div 100, RowH * S div 100);
    FNoteMemo.Font.Size := FontPt(14);
    FNoteMemo.SetBounds((PadH + LblW) * S div 100, Y * S div 100, (LeftW - LblW) * S div 100, MemoH * S div 100);
    Inc(Y, MemoH + Gap + 4);

    { 2x2 buttons under the fields }
    BtnW := (LeftW - 8) div 2;
    FBtnAdd.Font.Size := FontPt(13);
    FBtnAdd.SetBounds(PadH * S div 100, Y * S div 100, BtnW * S div 100, BtnH * S div 100);
    FBtnSave.Font.Size := FontPt(13);
    FBtnSave.SetBounds((PadH + BtnW + 8) * S div 100, Y * S div 100, BtnW * S div 100, BtnH * S div 100);
    Inc(Y, BtnH + 8);
    FBtnDel.Font.Size := FontPt(13);
    FBtnDel.SetBounds(PadH * S div 100, Y * S div 100, BtnW * S div 100, BtnH * S div 100);
    FBtnRefresh.Font.Size := FontPt(13);
    FBtnRefresh.SetBounds((PadH + BtnW + 8) * S div 100, Y * S div 100, BtnW * S div 100, BtnH * S div 100);

    GridTop := PadH + HeadH + 8;
    GridH := Hdp - GridTop - PadH - StatusH;
    if GridH < 120 then GridH := 120;
    FGrid.Font.Size := FontPt(12);
    FGrid.TitleFont.Size := FontPt(12);
    FGrid.TitleFont.Style := [fsBold];
    FGrid.SetBounds(RightX * S div 100, GridTop * S div 100, RightW * S div 100, GridH * S div 100);
    FColID.Width := 56 * S div 100;
    FColName.Width := 110 * S div 100;
    FColCity.Width := 90 * S div 100;
    { 备注列吃掉所有余量：列宽总和一旦大于客户区，表格就横向滚动，末列文字被
      右边界裁掉。姓名/城市两列因此收窄，把宽度让给备注。 }
    FColNote.Width := FGrid.ClientWidth - 256 * S div 100 - 4 - 24;
    if FColNote.Width < 80 * S div 100 then FColNote.Width := 80 * S div 100;
  end
  else
  begin
    Y := PadH + HeadH + 8;

    FLblName.Font.Size := FontPt(13);
    FLblName.SetBounds(PadH * S div 100, (Y + 14) * S div 100, LblW * S div 100, RowH * S div 100);
    FNameEdit.Font.Size := FontPt(15);
    FNameEdit.SetBounds((PadH + LblW) * S div 100, Y * S div 100, (Wdp - 2 * PadH - LblW) * S div 100, RowH * S div 100);
    Inc(Y, RowH + Gap);

    FLblCity.Font.Size := FontPt(13);
    FLblCity.SetBounds(PadH * S div 100, (Y + 14) * S div 100, LblW * S div 100, RowH * S div 100);
    FCityCombo.Font.Size := FontPt(15);
    FCityCombo.SetBounds((PadH + LblW) * S div 100, Y * S div 100, (Wdp - 2 * PadH - LblW) * S div 100, RowH * S div 100);
    Inc(Y, RowH + Gap);

    FLblNote.Font.Size := FontPt(13);
    FLblNote.SetBounds(PadH * S div 100, (Y + 14) * S div 100, LblW * S div 100, RowH * S div 100);
    FNoteMemo.Font.Size := FontPt(14);
    FNoteMemo.SetBounds((PadH + LblW) * S div 100, Y * S div 100, (Wdp - 2 * PadH - LblW) * S div 100, MemoH * S div 100);
    Inc(Y, MemoH + Gap + 4);

    BtnW := (Wdp - 2 * PadH - 3 * 8) div 4;
    FBtnAdd.Font.Size := FontPt(13);
    FBtnAdd.SetBounds(PadH * S div 100, Y * S div 100, BtnW * S div 100, BtnH * S div 100);
    FBtnSave.Font.Size := FontPt(13);
    FBtnSave.SetBounds((PadH + BtnW + 8) * S div 100, Y * S div 100, BtnW * S div 100, BtnH * S div 100);
    FBtnDel.Font.Size := FontPt(13);
    FBtnDel.SetBounds((PadH + 2 * (BtnW + 8)) * S div 100, Y * S div 100, BtnW * S div 100, BtnH * S div 100);
    FBtnRefresh.Font.Size := FontPt(13);
    FBtnRefresh.SetBounds((PadH + 3 * (BtnW + 8)) * S div 100, Y * S div 100, BtnW * S div 100, BtnH * S div 100);
    Inc(Y, BtnH + Gap + 4);

    GridTop := Y;
    GridH := Hdp - GridTop - PadH - StatusH;
    if GridH < 120 then GridH := 120;
    FGrid.Font.Size := FontPt(12);
    FGrid.TitleFont.Size := FontPt(12);
    FGrid.TitleFont.Style := [fsBold];
    FGrid.SetBounds(PadH * S div 100, GridTop * S div 100, (Wdp - 2 * PadH) * S div 100, GridH * S div 100);
    FColID.Width := 56 * S div 100;
    FColName.Width := 90 * S div 100;
    FColCity.Width := 80 * S div 100;
    FColNote.Width := FGrid.ClientWidth - 226 * S div 100 - 4 - 24;
    if FColNote.Width < 80 * S div 100 then FColNote.Width := 80 * S div 100;
  end;

  FStatus.Font.Size := FontPt(11);
  FStatus.SetBounds(PadH * S div 100, (Hdp - PadH - StatusH) * S div 100, (Wdp - 2 * PadH) * S div 100, StatusH * S div 100);

  { 画廊是主窗体内的全屏面板，跟着窗体一起改尺寸。 }
  ResizeWallForm(ClientWidth, ClientHeight);
end;

{ 数据集游标一动就回填表单。TDBGrid 自己会把选中行跟着游标画，所以鼠标、键盘
  导航、程序里 First/Next 三条路都自动保持一致。 }
procedure TDemoForm.DataAfterScroll(DataSet: TDataSet);
begin
  if FRefreshing then Exit;
  LoadRowToFields;
end;

{ 全列自绘（FGrid.DefaultDrawing = False）。

  TDBGrid 默认的单元格绘制在这个后端上会出两个问题：

  1) 画"当前记录"那一行时会挪动 FDataLink.ActiveRecord 去取数据，取完画布上
     的 TextStyle.Layout 被留在 tlBottom，之后同一行的文字贴着单元格底边画，
     被行线切掉一半，看起来像重影；
  2) 数据行之外的空白区域里还会冒出一行"幽灵文字"（越界行的字段回落成第一条
     的值，而且就画在最后一条记录下面）。

  两个都从默认路径来，所以干脆不让它默认绘制：背景和文字都自己填、自己定位，
  越界的行只清底不写字。 }
procedure TDemoForm.GridDrawColumnCell(Sender: TObject; const ARect: TRect;
  ACol: Integer; AColumn: TColumn; AState: TGridDrawState);
var
  S: string;
  RowH, TxtY: Integer;
  R: TRect;
begin
  if (AColumn = nil) or (AColumn.Field = nil) then Exit;
  if gdFixed in AState then Exit;

  RowH := ARect.Bottom - ARect.Top;
  if gdSelected in AState then
  begin
    FGrid.Canvas.Brush.Color := clHighlight;
    FGrid.Canvas.Font.Color := clHighlightText;
  end
  else
  begin
    FGrid.Canvas.Brush.Color := clWhite;
    FGrid.Canvas.Font.Color := clBlack;
  end;
  FGrid.Canvas.Brush.Style := bsSolid;
  FGrid.Canvas.FillRect(ARect);

  if (FData.RecNo >= 1) and (FData.RecNo <= FData.RecordCount) then
  begin
    if AColumn.FieldName = 'NOTE' then
      S := OneLine(AColumn.Field.AsString)
    else
      S := AColumn.Field.AsString;
    TxtY := ARect.Top + (RowH - FGrid.Canvas.TextHeight(S)) div 2;
    if TxtY < ARect.Top then TxtY := ARect.Top;
    FGrid.Canvas.TextOut(ARect.Left + 4, TxtY, S);
  end;

  { 最后一条记录下面那一整片是空白区，顺手刷成表格底色：幽灵文字就在那儿。 }
  if (AColumn.FieldName = 'NOTE') and (FData.RecNo = FData.RecordCount) then
  begin
    R := Rect(ARect.Left, ARect.Top + RowH, ARect.Right, FGrid.ClientHeight);
    if R.Bottom > R.Top then
    begin
      FGrid.Canvas.Brush.Color := clWhite;
      FGrid.Canvas.FillRect(R);
    end;
  end;
end;

procedure TDemoForm.GridMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  C, R: Integer;
  NewRec: Integer;
begin
  if Button <> mbLeft then Exit;
  { TCustomGrid.MouseDown 先 SetFocus，拿不到焦点就直接 return —— 这个后端里
    焦点是鼠标路由（CallbackMouseDown）在消息之后才补上的，所以第一次点击
    表格自己什么都不做。这里自己把游标挪到点中的那一行，行为与原生一致。
    视觉行 0 是标题行，记录号从 1 开始，正好对上 TBufDataSet.RecNo。 }
  FGrid.MouseToCell(X, Y, C, R);
  if (R < 1) or FData.IsEmpty then Exit;
  NewRec := R;
  if NewRec > FData.RecordCount then NewRec := FData.RecordCount;
  if NewRec <> FData.RecNo then
    FData.RecNo := NewRec;
end;

procedure TDemoForm.BtnAddClick(Sender: TObject);
var
  NewID: Int64;
  AName: string;
begin
  { 名字留空时自动起一个，演示里点“新增”不该被拦下来。 }
  AName := Trim(FNameEdit.Text);
  if AName = '' then
    AName := '新记录' + IntToStr(FDB.ScalarInt('SELECT COUNT(*) FROM person') + 1);
  try
    FDB.ExecParams('INSERT INTO person(name, city, note) VALUES(?, ?, ?)',
      [AName, FCityCombo.Items[FCityCombo.ItemIndex], FNoteMemo.Text]);
    NewID := FDB.LastInsertRowID;
    RefreshGrid(NewID);
    FStatus.Caption := Format('已新增 ID=%d', [NewID]);
  except
    on E: Exception do
      FStatus.Caption := '新增失败: ' + E.Message;
  end;
end;

procedure TDemoForm.BtnSaveClick(Sender: TObject);
var
  ID: Int64;
begin
  ID := CurrentID;
  if ID < 0 then
  begin
    FStatus.Caption := '请先在表格里选中一行';
    Exit;
  end;
  try
    FDB.ExecParams('UPDATE person SET name = ?, city = ?, note = ? WHERE id = ?',
      [FNameEdit.Text, FCityCombo.Items[FCityCombo.ItemIndex], FNoteMemo.Text,
       IntToStr(ID)]);
    RefreshGrid(ID);
    FStatus.Caption := Format('已保存 ID=%d（影响 %d 行）', [ID, FDB.Changes]);
  except
    on E: Exception do
      FStatus.Caption := '保存失败: ' + E.Message;
  end;
end;

procedure TDemoForm.BtnDelClick(Sender: TObject);
var
  ID: Int64;
begin
  ID := CurrentID;
  if ID < 0 then
  begin
    { 状态栏那行字不明显；没选行就点删除时用标准提示框，同时也作为
      ShowMessage / 模态对话框在这套后端上是否可用的验证入口。 }
    FStatus.Caption := '请先在表格里选中一行';
    ShowMessage('请先在表格里选中一行');
    Exit;
  end;
  try
    FDB.ExecParams('DELETE FROM person WHERE id = ?', [IntToStr(ID)]);
    RefreshGrid(-1);
    { 删完把焦点落到剩下的第一条，表格和输入框才对得上；没有记录了就清空。 }
    if not FData.IsEmpty then
    begin
      FData.First;
      LoadRowToFields;
    end
    else
      ClearFields;
    FStatus.Caption := Format('已删除 ID=%d，剩余 %d 条', [ID, FData.RecordCount]);
  except
    on E: Exception do
      FStatus.Caption := '删除失败: ' + E.Message;
  end;
end;

procedure TDemoForm.BtnRefreshClick(Sender: TObject);
begin
  RefreshGrid(-1);
  FStatus.Caption := '已刷新：' + FStatus.Caption;
end;

procedure TDemoForm.WallClosed(Sender: TObject);
begin
  FStatus.Caption := '控件画廊已关闭';
end;

procedure TDemoForm.BtnReportPreviewClick(Sender: TObject);
begin
  FStatus.Caption := '报表预览已打开';
  { 预览工具条上的 PDF / OFD 按钮把文件写进沙箱 files 目录；宿主没设过就退回应用配置目录。 }
  frPreviewExportDir := GetFilesDir;
  FReport.ShowReport;
end;

procedure TDemoForm.BtnReportDesignClick(Sender: TObject);
begin
  FStatus.Caption := '报表设计已打开';
  FReport.DesignReport;
end;

{ 依次验证 MessageDlg（标准模态提示框）和 InputBox（输入提示框）。 }
procedure TDemoForm.BtnDiagClick(Sender: TObject);
var
  S: string;
  R: Integer;
begin
  R := MessageDlg('审计提示：MessageDlg 三按钮框', mtConfirmation,
    [mbYes, mbNo, mbCancel], 0);
  SetNote(Format('MessageDlg 返回 %d', [R]));
  S := InputBox('审计提示', 'InputBox 输入测试', '默认值');
  SetNote('InputBox=' + S);
end;

procedure TDemoForm.BtnWinDemoClick(Sender: TObject);
begin
  { 窗口管理演示：一个 bsSizeable 的无模式窗口。OHOS 后端会给它画标题栏
    （拖动移动）、可缩放的边框带和关闭按钮；点主窗体时主窗体拿回焦点，
    点它时它回到最上层。 }
  if FWinDemo = nil then
  begin
    FWinDemo := TForm.CreateNew(nil);
    FWinDemo.Caption := '可拖动窗口';
    FWinDemo.BorderStyle := bsSizeable;
    FWinDemo.SetBounds(260, 160, 640, 420);
    FWinDemoLbl := TLabel.Create(FWinDemo);
    FWinDemoLbl.Parent := FWinDemo;
    FWinDemoLbl.Caption := '拖标题栏移动，拖边框缩放，× 关闭';
    FWinDemoLbl.SetBounds(24, 60, 560, 28);
    FWinDemoLbl.Font.Size := FontPt(12);
    FWinDemo.OnClose := @WinDemoClose;
    FWinDemo.Show;
    { OHOS 后端的非模态 Show 句柄是延迟创建的（要在空闲时的自动尺寸流程里
      才补建），第一帧会拿创建前的几何画框。这里强制先建句柄并重新断言
      几何，保证窗口第一帧就落在请求的位置上。 }
    if not FWinDemo.HandleAllocated then
      FWinDemo.HandleNeeded;
    FWinDemo.SetBounds(260, 160, 640, 420);
  end
  else
    FWinDemo.Show;
  FStatus.Caption := '已打开可拖动窗口';
end;

procedure TDemoForm.WinDemoClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  CloseAction := caFree;
  FWinDemo := nil;
  FWinDemoLbl := nil;
  FStatus.Caption := '可拖动窗口已关闭';
end;

procedure TDemoForm.BtnWallClick(Sender: TObject);
begin
  { 画廊是覆盖在主窗体上的子面板，用户点它自己的"返回"按钮关掉，
    主窗体这边只能靠回调知道，否则状态栏会一直停在"已打开控件画廊"。 }
  WallClosedNotify := @WallClosed;
  ShowWallForm(Self, GDensity);
  FStatus.Caption := '已打开控件画廊';
end;

{ 控件相对窗体的矩形（逐层累加 Parent 偏移）。 }
function BoundsInForm(ACtl: TControl): TRect;
var
  lX, lY: Integer;
  lCtl: TControl;
begin
  lX := 0;
  lY := 0;
  lCtl := ACtl;
  while (lCtl <> nil) and not (lCtl is TCustomForm) do
  begin
    Inc(lX, lCtl.Left);
    Inc(lY, lCtl.Top);
    lCtl := lCtl.Parent;
  end;
  Result := Rect(lX, lY, lX + ACtl.Width, lY + ACtl.Height);
end;

{ 把覆盖层摆到当前 GActiveText 上，并立刻回推真实选区（ArkUI 默认会把插入点
  放到末尾，回推一次 (end,end) 会把刚定位好的光标冲掉）。 }
procedure ShowOverlayForActiveText;
var
  R: TRect;
  IsMemo: Boolean;
  S: AnsiString;
begin
  if (GKeyboardHook = nil) or (GActiveText = nil) or GOverlayShown then Exit;
  R := BoundsInForm(GActiveText);
  IsMemo := GActiveText is TCustomMemo;
  S := AnsiString(GActiveText.Text);
  GOverlayShown := True;
  GLastPushText := '';
  GLastPushSelStart := -2;
  GLastPushSelEnd := -2;
  GKeyboardHook(1,
    R.Left,
    R.Top,
    R.Right - R.Left,
    R.Bottom - R.Top,
    Abs(GActiveText.Font.Height),
    Ord(IsMemo),
    PAnsiChar(S));
  PushOverlayState;
end;

procedure TDemoForm.EditEnter(Sender: TObject);
begin
  if Sender is TCustomEdit then
    GActiveText := TCustomEdit(Sender)
  else
    GActiveText := nil;
  { 换控件时旧控件的选区信息必须作废，否则第一次输入的插入点会用上一个
    控件的位置。 }
  GOverlaySelStart := -1;
  GOverlaySelEnd := -1;
  GOverlayShown := False;
  if GActiveText <> nil then
  begin
    GClipSelStart := GActiveText.SelStart;
    GClipSelLen := GActiveText.SelLength;
    if GClipSelStart < 0 then GClipSelStart := 0;
    if GClipSelLen < 0 then GClipSelLen := 0;
  end
  else
  begin
    GClipSelStart := 0;
    GClipSelLen := 0;
  end;
  GLastPushText := '';
  GLastPushSelStart := -2;
  GLastPushSelEnd := -2;
  ShowOverlayForActiveText;
end;

procedure TDemoForm.EditExit(Sender: TObject);
begin
  if GActiveText = TCustomEdit(Sender) then
  begin
    GActiveText := nil;
    GOverlayShown := False;
    GOverlaySelStart := -1;
    GOverlaySelEnd := -1;
    GClipSelStart := 0;
    GClipSelLen := 0;
    if GKeyboardHook <> nil then
      GKeyboardHook(0, 0, 0, 0, 0, 0, 0, nil);
  end;
end;

{ 让覆盖层跟上当前焦点。不用 Screen.OnActiveControlChange：一次点击里它
  会连发好几次，覆盖层刚开就被后面那次关掉。改为事件处理完后按
  Screen.ActiveControl 对齐。 }
procedure SyncOverlayToFocus;
var
  lCtl: TControl;
  lEdit: TCustomEdit;
begin
  if GForm = nil then Exit;
  lCtl := Screen.ActiveControl;
  lEdit := nil;
  if lCtl is TCustomEdit then
    lEdit := TCustomEdit(lCtl)
  else if (lCtl <> nil) and (lCtl.Parent <> nil)
    and (lCtl.Parent is TCustomEdit) then
    lEdit := TCustomEdit(lCtl.Parent);

  if lEdit <> nil then
  begin
    if GActiveText <> lEdit then
      GForm.EditEnter(lEdit);
  end
  else if GActiveText <> nil then
    GForm.EditExit(GActiveText);
end;

{ 鼠标操作（点击定位、拖选）后，把控件当前的选区记进剪贴板记账。 }
procedure SyncSelFromControl;
begin
  if GActiveText = nil then Exit;
  GClipSelStart := GActiveText.SelStart;
  GClipSelLen := GActiveText.SelLength;
  if GClipSelStart < 0 then GClipSelStart := 0;
  if GClipSelLen < 0 then GClipSelLen := 0;
end;

{ 指针坐标（surface 像素）是否落在当前编辑框内。 }
function IsPointOnActiveText(AX, AY: Single): Boolean;
var
  R: TRect;
begin
  Result := False;
  if GActiveText = nil then Exit;
  R := BoundsInForm(GActiveText);
  Result := (AX >= R.Left) and (AX < R.Right) and
            (AY >= R.Top) and (AY < R.Bottom);
end;

{ ------------------------------------------------------------------ }
{ 事件泵                                                              }
{ ------------------------------------------------------------------ }

procedure DrainEvents;
var
  I: Integer;
  E: ^TQueuedEvent;
  W, H: LongInt;
  lBatch: TList;
begin
  { 取事件要在锁里，分发一定要在锁外。

    分发会一路跑回 LCL：按钮 OnClick → Execute → ShowModal → 模态循环 →
    AppProcessMessages → 又进 DrainEvents。原来整段都夹在 EnterCriticalSection
    里，重入这个临界区就死锁：对话框刚画出来，LCL 线程就停在 EnterCriticalSection
    上，ArkTS 的 UI 线程随后也卡在同一把锁（QueuePointer 里），系统直接判
    "没有响应" —— 确定/取消当然点不动，整屏也再没有反应。

    改成把待处理事件整体搬到本地列表（这一步很快），放锁之后再逐条分发。 }
  if GEventList = nil then Exit;
  lBatch := TList.Create;
  try
    EnterCriticalSection(GEventLock);
    try
      for I := 0 to GEventList.Count - 1 do
        lBatch.Add(GEventList[I]);
      GEventList.Clear;
    finally
      LeaveCriticalSection(GEventLock);
    end;

    for I := 0 to lBatch.Count - 1 do
    begin
      E := Pointer(lBatch[I]);
      try
        case E^.Action of
          ACT_RESIZE:
            begin
              W := Round(E^.X);
              H := Round(E^.Y);
              OHOSWindowWidth := W;
              OHOSWindowHeight := H;
              if (CDWidgetSet <> nil) then
                CDWidgetSet.OHOSResizeWindows(W, H);
            end;
          ACT_DOWN, ACT_MOVE, ACT_UP:
            begin
              { 回车（IME 完成）后覆盖层已收起但 LCL 焦点仍留在原编辑框：
                再点到这个编辑框时重开覆盖层。 }
              if (E^.Action = ACT_DOWN) and (GActiveText <> nil)
                 and (not GOverlayShown)
                 and IsPointOnActiveText(E^.X, E^.Y) then
                ShowOverlayForActiveText;
              { 三种动作都要转发。之前只转发 DOWN，TButton 永远等不到抬起，
                点击因此完全失效。 }
              if CDWidgetSet <> nil then
                CDWidgetSet.OHOSHandlePointer(E^.Action, 0, E^.X, E^.Y);
              SyncOverlayToFocus;
              SyncSelFromControl;
              { 覆盖层对鼠标穿透：插入点/拖选都在 LCL 改完，回推给覆盖层。 }
              PushOverlayState;
            end;
          ACT_TEXT:
            InsertIntoActiveText(E^.Text);
          ACT_KEY:
            begin
              HandleKey(E^.Key);
              SyncOverlayToFocus;
              PushOverlayState;
            end;
          { ArkTS 覆盖层每次编辑都把整串文本送回来 }
          ACT_SETTEXT:
            if GActiveText <> nil then
            begin
              if GActiveText.Text <> E^.Text then
                GActiveText.Text := E^.Text;
              { 不要再无条件 SelStart := Length(Text)：那正是"光标跳回末尾、
                方向键/鼠标点击都失效"的原因。位置由覆盖层报告。 }
              if GOverlaySelStart >= 0 then
                ApplyOverlaySelection(GOverlaySelStart, GOverlaySelEnd)
              else
                GActiveText.SelStart := Length(GActiveText.Text);
              GActiveText.Invalidate;
            end;
          ACT_CLIPOP:
            DoClipOp(E^.Key);
          ACT_SETSEL:
            begin
              GOverlaySelStart := E^.SelStart;
              GOverlaySelEnd := E^.SelEnd;
              if GActiveText <> nil then
                ApplyOverlaySelection(E^.SelStart, E^.SelEnd);
            end;
          ACT_INPUTDONE:
            begin
              { 只收起覆盖层，不清 GActiveText：LCL 焦点仍在编辑框上，
                之后的 Tab/焦点切换与再次点击重开都依赖它。 }
              GOverlayShown := False;
              GOverlaySelStart := -1;
              GOverlaySelEnd := -1;
              GLastPushText := '';
              GLastPushSelStart := -2;
              GLastPushSelEnd := -2;
              if GKeyboardHook <> nil then
                GKeyboardHook(0, 0, 0, 0, 0, 0, 0, nil);
            end;
        end;
      finally
        Dispose(E);
      end;
    end;
  finally
    lBatch.Free;
  end;
end;

function LCLThreadMain(Parameter: Pointer): PtrInt;
  {$if defined(CPUX86_64)}register{$else}stdcall{$endif};
begin
  Result := 0;
  try
    { LCL 只有在 Application.Scaled = True 时才会按 LFM 的 DesignTimePPI 缩放窗体。Lazarus 生成的 .lpr 模板都有这一句，自己写入口时容易漏掉。 }
    Application.Scaled := True;
    Application.Initialize;
    Application.CreateForm(TDemoForm, GForm);
    Application.Run;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'LCL exception: ', E.ClassName, ': ', E.Message);
      { stderr of a library goes nowhere on OHOS, so surface it in hilog too. }
      OHOSLogMsg('LclApp', 'exception: ' + E.ClassName + ': ' + E.Message);
    end;
  end;
end;

function OHOS_LCL_Start(AWindow: Pointer; AWidth, AHeight: LongInt): LongInt; cdecl;
begin
  Result := -1;
  if (AWidth <= 0) or (AHeight <= 0) then Exit;
  OHOSNativeWindow := AWindow;
  OHOSWindowWidth := AWidth;
  OHOSWindowHeight := AHeight;
  OHOSProcessExternalEvents := @DrainEvents;
  if GThreadID = 0 then
    GThreadID := BeginThread(@LCLThreadMain, nil);
  Result := 0;
end;

function OHOS_LCL_Resize(AWidth, AHeight: LongInt): LongInt; cdecl;
begin
  Result := -1;
  if (AWidth <= 0) or (AHeight <= 0) then Exit;
  QueuePointer(ACT_RESIZE, AWidth, AHeight);
  Result := 0;
end;

function OHOS_LCL_Pointer(AAction, AId: LongInt; AX, AY: Single): LongInt; cdecl;
begin
  QueuePointer(AAction, AX, AY);
  Result := 0;
end;

function OHOS_LCL_Stop: LongInt; cdecl;
begin
  if CDWidgetSet <> nil then
    CDWidgetSet.AppTerminate;
  Result := 0;
end;

function OHOS_LCL_SetFilesDir(ADir: PAnsiChar): LongInt; cdecl;
begin
  EnterCriticalSection(GEventLock);
  try
    if ADir = nil then
      GFilesDir := ''
    else
      GFilesDir := string(AnsiString(ADir));
  finally
    LeaveCriticalSection(GEventLock);
  end;
  Result := 0;
end;

function OHOS_LCL_SetKeyboardHook(AProc: Pointer): LongInt; cdecl;
begin
  GKeyboardHook := TKeyboardProc(AProc);
  Result := 0;
end;

{ ArkTS 注册“报表已导出”回调：native 只传文件名，由 ArkTS 弹保存面板。 }
function OHOS_LCL_SetSaveHook(AProc: Pointer): LongInt; cdecl;
begin
  SetSaveHook(TSaveHookProc(AProc));
  Result := 0;
end;

function OHOS_LCL_SetDensity(ADensity: Double): LongInt; cdecl;
begin
  { 存 ×100 定点，保留 1.5 这类小数密度。返回给 ArkTS 的仍是整数 px/dp，
    用四舍五入，仅供显示/日志用，不参与任何布局计算。 }
  if ADensity >= 1 then
    GDensity := Round(ADensity * 100)
  else
    GDensity := 100;
  { 后端也记一份：CD 自带的对话框（颜色/字体/文件）是按 96dpi 的像素写死的，
    必须按密度整体放大，否则在手机上只是一小块。后端用 Double，无取整问题。 }
  OHOSSetUIDensity(ADensity);
  Result := Round(ADensity);
end;

function OHOS_LCL_Text(AText: PAnsiChar; ALen: LongInt): LongInt; cdecl;
var
  E: TQueuedEvent;
begin
  Result := 0;
  if (AText = nil) or (ALen <= 0) then Exit;
  FillChar(E, SizeOf(E), 0);
  E.Action := ACT_TEXT;
  SetLength(E.Text, ALen);
  Move(AText^, E.Text[1], ALen);
  Enqueue(E);
end;

function OHOS_LCL_SetText(AText: PAnsiChar; ALen: LongInt): LongInt; cdecl;
var
  E: TQueuedEvent;
begin
  Result := 0;
  FillChar(E, SizeOf(E), 0);
  E.Action := ACT_SETTEXT;
  if (AText <> nil) and (ALen > 0) then
  begin
    SetLength(E.Text, ALen);
    Move(AText^, E.Text[1], ALen);
  end;
  Enqueue(E);
end;

function OHOS_LCL_InputDone: LongInt; cdecl;
var
  E: TQueuedEvent;
begin
  FillChar(E, SizeOf(E), 0);
  E.Action := ACT_INPUTDONE;
  Enqueue(E);
  Result := 0;
end;

function OHOS_LCL_ClipOp(AOp: LongInt): LongInt; cdecl;
var
  E: TQueuedEvent;
begin
  FillChar(E, SizeOf(E), 0);
  E.Action := ACT_CLIPOP;
  E.Key := AOp;
  Enqueue(E);
  Result := 0;
end;

{ 覆盖层报告的光标/选区（UTF-16 码元下标，来自 onTextSelectionChange）。 }
function OHOS_LCL_SetSel(ASelStart, ASelEnd: LongInt): LongInt; cdecl;
var
  E: TQueuedEvent;
begin
  FillChar(E, SizeOf(E), 0);
  E.Action := ACT_SETSEL;
  E.SelStart := ASelStart;
  E.SelEnd := ASelEnd;
  Enqueue(E);
  Result := 0;
end;

function OHOS_LCL_Key(AKey: LongInt): LongInt; cdecl;
var
  E: TQueuedEvent;
begin
  FillChar(E, SizeOf(E), 0);
  E.Action := ACT_KEY;
  E.Key := AKey;
  Enqueue(E);
  Result := 0;
end;

exports
  OHOS_LCL_Start,
  OHOS_LCL_Resize,
  OHOS_LCL_Pointer,
  OHOS_LCL_Stop,
  OHOS_LCL_SetFilesDir,
  OHOS_LCL_SetKeyboardHook,
  OHOS_LCL_SetSaveHook,
  OHOS_LCL_SetDensity,
  OHOS_LCL_SetText,
  OHOS_LCL_SetSel,
  OHOS_LCL_ClipOp,
  OHOS_LCL_InputDone,
  OHOS_LCL_Text,
  OHOS_LCL_Key;

initialization
  InitCriticalSection(GEventLock);

finalization
  DoneCriticalSection(GEventLock);
  FreeAndNil(GEventList);

end.
