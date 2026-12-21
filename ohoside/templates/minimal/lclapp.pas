{ lclapp.pas - 最小 LCL 应用骨架（OpenHarmony）

  「项目 → 新建项目 → OHOS 应用（空白）」生成的就是这份主单元：
  它是一个 OHOS 骨架，只做 Surface 尺寸、事件管线和 C ABI 导出。

  应用界面在 appform.pas + appform.lfm 这个标准 Lazarus 窗体里。
  新建应用时替换 appform 单元（或增加自己的 lfm 窗体）即可，骨架不改。
  需要参考完整示例（SQLite CRUD / 报表 / 窗口管理）请改用「OHOS 示例应用」。

  编译产物是共享库 liblclapp.so，由 ArkTS 壳通过 NAPI 桥接加载。
  C ABI 与 ArkTS 侧约定，不要改名：

    OHOS_LCL_Start(window, width, height) : Integer
    OHOS_LCL_Resize(width, height)        : Integer
    OHOS_LCL_Pointer(action, id, x, y)    : Integer
    OHOS_LCL_Stop                         : Integer
    OHOS_LCL_SetFilesDir(dir)             : Integer  (应用沙箱目录，ArkTS 传入)
    OHOS_LCL_SetKeyboardHook(proc)        : Integer  (native -> 显示/收起输入法)
    OHOS_LCL_SetDensity(density)          : Integer  (px per dp)
    OHOS_LCL_Text(utf8, len)              : Integer  (输入法：提交文本)
    OHOS_LCL_Key(keycode)                 : Integer  (输入法：退格/删除)

  NAPI 回调只把事件放进队列；所有 LCL 调用都在同一个 Pascal 线程里执行，
  由 TCDWidgetSet.AppProcessMessages 通过 ohoscore.pas 的
  OHOSProcessExternalEvents 钩子排空队列。
}
library lclapp;

{$mode objfpc}{$H+}
{$packrecords c}

uses
  cthreads,
  Classes, SysUtils, Types,
  ohoscore, customdrawn_ohosproc, customdrawnint,
  Interfaces, Forms, StdCtrls, Controls, ExtCtrls, Graphics, Dialogs,
  { 应用界面：标准 Lazarus 窗体（appform.pas + appform.lfm）。
    TMainForm 只是承载它的 OHOS 骨架，界面改动都发生在 appform 里。 }
  appform,
  { Printer 全局必须是有效对象：LCL/LazReport 里有裸访问 Printer 的代码，
    Apple/OHOS 上 Printer=nil 会直接 SIGSEGV。该单元在 initialization
    里装一个空实现。删掉它会导致运行时闪退。 }
  ohosnullprinter;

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
  ACT_DENSITY = 20;
  ACT_RESIZE = 100;

  KEY_BACKSPACE = 8;
  KEY_ENTER     = 13;
  KEY_DELETE    = 46;
  { HarmonyOS KeyCode：Tab（Shift+Tab 以负值表示）、空格、回车。 }
  KEY_TAB       = 2049;
  KEY_SPACE     = 2050;
  KEY_ENTER_OS  = 2054;

type
  { OHOS 骨架主窗体：只负责 Surface 尺寸、事件管线和 C ABI。
    界面放在 appform.pas / appform.lfm 的标准 LCL 窗体里，由本类嵌入承载。 }
  TMainForm = class(TForm)
  private
    FAppForm: TAppForm;
    procedure FormResize(Sender: TObject);
    procedure ActiveControlChanged(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetDensity(ADensity: Integer);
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
  GForm: TMainForm = nil;
  GFilesDir: string = '';
  GKeyboardHook: TKeyboardProc = nil;
  { px per dp × 100, handed over by ArkTS. }
  GDensity: Integer = 300;
  { IME 文本当前应该插到哪里：由 TEdit/TMemo 的 OnEnter/OnExit 维护。 }
  GActiveText: TCustomEdit = nil;
  { 覆盖层当前是否已按 GActiveText 弹出，避免焦点重复通知时反复重建。 }
  GOverlayShown: Boolean = False;
  { 覆盖层最近一次报告的光标/选区（UTF-16 码元下标，-1 = 未知）。 }
  GOverlaySelStart: Integer = -1;
  GOverlaySelEnd: Integer = -1;
  { 剪贴板文本与选区记账（0 基、按字符）。控件自身的 SelStart/SelLength 会
    被覆盖层回推改写，多行控件也设不进可视化选区，复制/剪切/粘贴统一用这份。 }
  GClipText: string = '';
  GClipSelStart: Integer = 0;
  GClipSelLen: Integer = 0;
  { 最近一次推给覆盖层的文本/选区（UTF-16 码元），用于去重。 }
  GLastPushText: string = '';
  GLastPushSelStart: Integer = -2;
  GLastPushSelEnd: Integer = -2;

{ ------------------------------------------------------------------ }
{ 事件队列                                                           }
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
{ 文本编辑辅助（UTF-8 感知）                                         }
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
        { 焦点在非文本控件（Button1 等）上时没有覆盖层，但 Tab 仍要能把
          焦点移到下一个 TabStop 控件，所以不依赖 GActiveText。 }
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
  ArkTS 下标是 UTF-16 码元，TCDEdit 的 CaretPos/SelStart 是字符下标，
  中文必须转换；TMemo 的插入点是 (列, 行)，只能通过 CaretPos 设置。 }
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
    { 单行控件的 StartCol/EndCol 必须原样保留：早先这里有一句
      StartCol := EndCol，把选区起点压成终点，Shift+方向键/拖选回推的
      选区全变成"光标在末尾、无选区"，高亮永远画不出来。 }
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
    { 先设锚点与长度，再把插入点放到选区末端。SetSelLength 在长度为 0 时会把
      CaretPos.X 拉回锚点，所以顺序不能反，最后必须显式设一次 CaretPos。 }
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
  { 记账选区（0 基、按字符）：多行控件的可视化选区不可靠，复制/剪切/粘贴
    都按这份区间切字符串。 }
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

function GetFilesDir: string;
begin
  EnterCriticalSection(GEventLock);
  try
    Result := GFilesDir;
  finally
    LeaveCriticalSection(GEventLock);
  end;
end;

{ ------------------------------------------------------------------ }
{ 主窗体                                                             }
{ ------------------------------------------------------------------ }

constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Caption := 'OHOS 空白应用';

  { OHOS 后端按 XComponent 的 Surface 像素尺寸绘制，窗体开成一样大，
    blit 就是 1:1，文字不会糊。 }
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

  { 载入标准 LCL 窗体：界面由 appform.lfm 布局，宿主只做承载。
    新建应用时替换 appform.pas / appform.lfm 即可，这里不用改。 }
  FAppForm := TAppForm.Create(Self);
  FAppForm.BorderStyle := bsNone;
  FAppForm.Parent := Self;
  FAppForm.Align := alClient;
  FAppForm.SetDensity(GDensity);
  FAppForm.Show;

  OnResize := @FormResize;
  Screen.OnActiveControlChange := @ActiveControlChanged;
end;

procedure TMainForm.SetDensity(ADensity: Integer);
begin
  if FAppForm <> nil then
    FAppForm.SetDensity(ADensity);
end;

procedure TMainForm.FormResize(Sender: TObject);
begin
  { 子窗体 Align=alClient，会随宿主一起缩放；此处无需再手工布局。 }
end;

{ ------------------------------------------------------------------ }
{ 文本控件焦点 -> 软键盘覆盖层                                       }
{ ------------------------------------------------------------------ }

{ 覆盖层现在是"点击穿透"的：鼠标事件由 LCL 自己处理（点击定位、拖选都在
  LCL 里）。但覆盖层仍持有自己的一份文本和插入点 —— 不同步回去，用户在
  LCL 里点/选之后再打字，字符会插到覆盖层的旧位置；剪贴板也会按旧选区复制。
  want=2 就是这条反向通道：x/y 是 UTF-16 码元下标的 (selStart, selEnd)，
  text 是 LCL 当前的完整文本。 }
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
  C: TControl;
  F: TCustomForm;
  WI: TOHOSWindowInfo;
  X, Y: Integer;
begin
  Result := False;
  if GActiveText = nil then Exit;
  C := GActiveText;
  F := GetParentForm(C, False);
  X := 0;
  Y := 0;
  while (C <> nil) and (C <> F) do
  begin
    Inc(X, C.Left);
    Inc(Y, C.Top);
    C := C.Parent;
  end;
  if (F <> nil) and F.HandleAllocated then
  begin
    WI := TOHOSWindowInfo(Pointer(F.Handle));
    if WI <> nil then
    begin
      Inc(X, WI.DrawLeft);
      Inc(Y, WI.DrawTop);
    end;
  end;
  Result := (AX >= X) and (AX < X + GActiveText.Width) and
            (AY >= Y) and (AY < Y + GActiveText.Height);
end;

{ 骨架自动跟踪 Screen.ActiveControl：任何 TEdit/TMemo 获得焦点时通知 ArkTS
  侧把它上方的透明文本覆盖层移过来（GKeyboardHook），失焦时收起。这样
  appform.lfm 里新拖进来的编辑框不用手绑 OnEnter/OnExit 也能输入。 }
procedure SyncActiveTextOverlay;
var
  C: TControl;
  F: TCustomForm;
  WI: TOHOSWindowInfo;
  X, Y, FH: Integer;
  Multi: LongInt;
  S: AnsiString;
begin
  C := Screen.ActiveControl;
  { CustomDrawn 的文本控件内部还有一个注入的 TCDIntfEdit：焦点会先给
    外层 TEdit/TMemo，紧接着又切到注入控件。注入控件的 Parent 才是
    LCL 的文本控件，必须按外层识别，否则后一次焦点通知会把刚弹出的
    覆盖层又收起来。 }
  if (C <> nil) and (not (C is TCustomEdit)) and (C.Parent is TCustomEdit) then
    C := C.Parent;
  if (C <> nil) and (C is TCustomEdit) then
  begin
    if GActiveText <> TCustomEdit(C) then
    begin
      GActiveText := TCustomEdit(C);
      GOverlaySelStart := -1;
      GOverlaySelEnd := -1;
      GOverlayShown := False;
      { 剪贴板选区记账跟着新控件初始化。 }
      GClipSelStart := GActiveText.SelStart;
      GClipSelLen := GActiveText.SelLength;
      if GClipSelStart < 0 then GClipSelStart := 0;
      if GClipSelLen < 0 then GClipSelLen := 0;
      GLastPushText := '';
      GLastPushSelStart := -2;
      GLastPushSelEnd := -2;
    end;
    if GOverlayShown or (GKeyboardHook = nil) then Exit;
    { 控件在它所在窗体（可能是内嵌的 TAppForm）里的像素偏移 }
    F := GetParentForm(C, False);
    X := 0;
    Y := 0;
    while (C <> nil) and (C <> F) do
    begin
      Inc(X, C.Left);
      Inc(Y, C.Top);
      C := C.Parent;
    end;
    { 内嵌窗体的内容在 surface 上的落点是该窗口的 DrawLeft/DrawTop，
      组合时偏移过同样的量，覆盖层必须和它对齐。 }
    if (F <> nil) and F.HandleAllocated then
    begin
      WI := TOHOSWindowInfo(Pointer(F.Handle));
      if WI <> nil then
      begin
        Inc(X, WI.DrawLeft);
        Inc(Y, WI.DrawTop);
      end;
    end;
    Multi := Ord(GActiveText is TCustomMemo);
    S := AnsiString(GActiveText.Text);
    { 字号（物理像素）：控件自身没设就沿 Parent 链找第一个设了字体的祖先，
      都没有时退回 16px。覆盖层虽不可见，字号仍会影响它内部光标/选区布局。 }
    FH := Abs(GActiveText.Font.Height);
    C := GActiveText.Parent;
    while (FH = 0) and (C <> nil) do
    begin
      FH := Abs(C.Font.Height);
      C := C.Parent;
    end;
    if FH <= 0 then FH := 16;
    GOverlayShown := True;
    GLastPushText := '';
    GLastPushSelStart := -2;
    GLastPushSelEnd := -2;
    GKeyboardHook(1, X, Y, GActiveText.Width, GActiveText.Height,
      FH, Multi, PAnsiChar(S));
    { 覆盖层打开后把真实选区推过去：否则它会默认把光标放到末尾，紧接着
      回推一次 (end,end)，把刚定位好的插入点/选区冲掉。 }
    PushOverlayState;
  end
  else
  begin
    if GActiveText = nil then Exit;
    GActiveText := nil;
    GOverlayShown := False;
    GOverlaySelStart := -1;
    GOverlaySelEnd := -1;
    if GKeyboardHook <> nil then
      GKeyboardHook(0, 0, 0, 0, 0, 0, 0, nil);
  end;
end;

procedure TMainForm.ActiveControlChanged(Sender: TObject);
begin
  SyncActiveTextOverlay;
end;

{ ------------------------------------------------------------------ }
{ 剪贴板（Ctrl+A/C/X/V）                                             }
{ ------------------------------------------------------------------ }

{ 复制/剪切/粘贴/全选在 LCL 这侧做：文本归 LCL 所有，按字符（UTF-8）切字符串
  不会切坏多字节汉字；选区用 GClipSelStart/GClipSelLen 记账（0 基、按字符），
  单行/多行同一套写法。平台剪贴板在该设备上拒绝写入，跨应用粘贴本来也不可用。 }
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
  { 剪切/粘贴后控件自身的选区状态清零：ReplaceEditText 绕过了后端的
    DoDeleteSelection，不清理的话下一次粘贴会按旧选区替换错区间。 }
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
  { 覆盖层那份文本/选区也得跟着改，否则下一次输入会按旧文本/旧选区覆盖回来。 }
  GLastPushText := '';
  GLastPushSelStart := -2;
  GLastPushSelEnd := -2;
  PushOverlayState;
end;

{ ------------------------------------------------------------------ }
{ 事件分发                                                           }
{ ------------------------------------------------------------------ }

procedure DrainEvents;
var
  I: Integer;
  E: ^TQueuedEvent;
  W, H: LongInt;
  lBatch: TList;
begin
  { 取事件要在锁里，分发一定要在锁外：分发会跑回 LCL（模态循环里再次
    AppProcessMessages -> DrainEvents），整段夹在临界区里会死锁。 }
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
                SyncActiveTextOverlay;
              if CDWidgetSet <> nil then
                CDWidgetSet.OHOSHandlePointer(E^.Action, 0, E^.X, E^.Y);
              SyncSelFromControl;
              { 覆盖层对鼠标穿透：插入点/拖选都在 LCL 改完，回推给覆盖层。 }
              PushOverlayState;
            end;
          ACT_DENSITY:
            if GForm <> nil then
              GForm.SetDensity(E^.Key);
          ACT_TEXT:
            InsertIntoActiveText(E^.Text);
          ACT_KEY:
            HandleKey(E^.Key);
          ACT_SETTEXT:
            if GActiveText <> nil then
            begin
              if GActiveText.Text <> E^.Text then
                GActiveText.Text := E^.Text;
              if GOverlaySelStart >= 0 then
                ApplyOverlaySelection(GOverlaySelStart, GOverlaySelEnd)
              else
                GActiveText.SelStart := Length(GActiveText.Text);
              GActiveText.Invalidate;
            end;
          ACT_SETSEL:
            begin
              GOverlaySelStart := E^.SelStart;
              GOverlaySelEnd := E^.SelEnd;
              if GActiveText <> nil then
                ApplyOverlaySelection(E^.SelStart, E^.SelEnd);
            end;
          ACT_CLIPOP:
            DoClipOp(E^.Key);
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
    Application.CreateForm(TMainForm, GForm);
    Application.Run;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'LCL exception: ', E.ClassName, ': ', E.Message);
      OHOSLogMsg('LclApp', 'exception: ' + E.ClassName + ': ' + E.Message);
    end;
  end;
end;

{ ------------------------------------------------------------------ }
{ C ABI                                                              }
{ ------------------------------------------------------------------ }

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

function OHOS_LCL_SetSaveHook(AProc: Pointer): LongInt; cdecl;
begin
  { 空白工程没有保存逻辑；保留导出，匹配 NAPI 桥接中的符号引用。 }
  Result := 0;
end;

function OHOS_LCL_SetDensity(ADensity: Double): LongInt; cdecl;
var
  E: TQueuedEvent;
begin
  if ADensity >= 1 then
    GDensity := Round(ADensity * 100)
  else
    GDensity := 100;
  OHOSSetUIDensity(ADensity);
  { 密度回调来自 ArkTS 线程，界面更新必须排进 LCL 线程的事件队列。 }
  FillChar(E, SizeOf(E), 0);
  E.Action := ACT_DENSITY;
  E.Key := GDensity;
  Enqueue(E);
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
