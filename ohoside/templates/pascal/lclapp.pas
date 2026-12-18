{ lclapp.pas - 最小 LCL 应用骨架（OpenHarmony）

  「项目 → 新建项目 → OHOS 应用（空白）」生成的就是这份主单元：
  一个空白窗体 + OHOS 后端要求的事件管线，除此之外没有任何业务代码。

  在这里加自己的控件即可（按钮、编辑框、网格……）。需要参考完整示例
  （SQLite CRUD / 报表 / 窗口管理）请改用「OHOS 示例应用」。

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
  ACT_RESIZE = 100;

  KEY_BACKSPACE = 8;
  KEY_ENTER     = 13;
  KEY_DELETE    = 46;

type
  { 空白主窗体。加控件的地方就在这里。 }
  TMainForm = class(TForm)
  private
    FHint: TLabel;
    procedure DoLayout;
    procedure FormResize(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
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
  { 覆盖层最近一次报告的光标/选区（UTF-16 码元下标，-1 = 未知）。 }
  GOverlaySelStart: Integer = -1;
  GOverlaySelEnd: Integer = -1;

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

procedure HandleKey(AKey: LongInt);
begin
  case AKey of
    KEY_BACKSPACE: BackspaceActiveText;
    KEY_DELETE: DeleteActiveText;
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
    StartCol := EndCol;
  end;
  if LineCount < 1 then LineCount := 1;
  if StartLine >= LineCount then StartLine := LineCount - 1;
  if EndLine >= LineCount then EndLine := LineCount - 1;
  if StartLine < 0 then StartLine := 0;
  if EndLine < 0 then EndLine := 0;

  if (StartLine = EndLine) and (StartCol <> EndCol) then
  begin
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

  FHint := TLabel.Create(Self);
  FHint.Parent := Self;
  FHint.Alignment := taCenter;
  FHint.Layout := tlCenter;
  FHint.AutoSize := False;
  FHint.Caption := 'Hello, OpenHarmony!' + LineEnding +
    '在这里添加你自己的控件';

  OnResize := @FormResize;
  DoLayout;
end;

procedure TMainForm.FormResize(Sender: TObject);
begin
  DoLayout;
end;

procedure TMainForm.DoLayout;
var
  S: Integer;
begin
  if FHint = nil then Exit;
  { 字体按设备密度缩放：GDensity 是 px/dp × 100（真机常见 150~300）。
    不缩放的话 1080p 屏上字号只有几个像素。
    另外 LCL 的 Font.Size 是磅不是像素：96dpi 下 1pt = 4/3 px，所以还要
    乘 3/4，否则文字会比系统状态栏那行"没有 SIM 卡"大三分之一。 }
  S := GDensity;
  if S < 100 then S := 100;
  FHint.Font.Size := (16 * S * 3) div 400;
  if FHint.Font.Size < 6 then FHint.Font.Size := 6;
  FHint.SetBounds(0, 0, ClientWidth, ClientHeight);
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
            if CDWidgetSet <> nil then
              CDWidgetSet.OHOSHandlePointer(E^.Action, 0, E^.X, E^.Y);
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
          ACT_INPUTDONE:
            begin
              GActiveText := nil;
              GOverlaySelStart := -1;
              GOverlaySelEnd := -1;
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
begin
  if ADensity >= 1 then
    GDensity := Round(ADensity * 100)
  else
    GDensity := 100;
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
  OHOS_LCL_InputDone,
  OHOS_LCL_Text,
  OHOS_LCL_Key;

initialization
  InitCriticalSection(GEventLock);

finalization
  DoneCriticalSection(GEventLock);
  FreeAndNil(GEventList);

end.
