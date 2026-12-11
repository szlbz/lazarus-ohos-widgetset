unit controlwall;

{ A control gallery for the OHOS (CustomDrawn) backend.

  Purpose: show, on one screen, every visual control the widgetset claims to
  support, and report the last event each of them fired.  That makes both the
  rendering and the interaction status visible at a glance instead of needing
  one build per control.

  Navigation uses plain TPanels and TButtons on purpose: if a container control
  (TPageControl, TScrollBox) is broken, the gallery must still be reachable.

  It is a TPanel hosted by the main form, NOT a second TForm.  This backend has
  a single XComponent surface and no window compositor: a second form gets its
  own offscreen image which then has to be composited by hand, and that path
  interleaves badly with the base window's partial-buffer flushing (the gallery
  came out as fragments with the demo's controls poking through).  A child
  panel is drawn by the one and only RenderForm pass, so it just works. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls,
  Buttons, Spin, Grids, CheckLst, Calendar, ColorBox, Dialogs, Menus, LCLType,
  LCLIntf, TypInfo,
  { LazVirtualTreeView（Lazarus 版 VirtualTreeView）：纯 LCL 控件，
    TLazVirtualStringTree 派生自 TCustomControl，绘制全走 LCL 画布。 }
  laz.VirtualTrees,
  ohoscore
  ;

{ 画廊页面的真实可用区：设备客户区 1910×860px、1.5px/dp，扣掉导航栏 DP(46)
    与状态栏 DP(28) 之后，页面约 1270dp 宽、500dp 高。两列布局四个 x 在这里
    统一定义，别在各页里散着写 —— 右列标题以前漏了左移，直接画到左列控件的
    名字位置上了。 }
const
  Col1Cap = 8;      { 左列标题 }
  Col1Ctl = 152;    { 左列控件 }
  Col2Cap = 440;    { 右列标题 }
  Col2Ctl = 596;    { 右列控件 }
  ColCtlW = 280;    { 两列控件宽度 }

type
  TWallForm = class(TPanel)
  private
    FScale: Integer;
    { 构造子控件时的字体基准缩放（×100）。构造期 FScale=300，之后宿主把真实
      density 传进来（如 1.5→150）。页面控件的字体只在构造时按 DP() 设过一次，
      不会随 DoLayout 更新，必须按 FScale/FBaseScale 重算，否则停在 36pt 而布局
      已缩到 1.5 倍，文字会大出 2 倍。 }
    FBaseScale: Integer;
    FStatus: TLabel;
    FBack: TButton;
    { 九个页面。一页塞十几个控件时，每行只剩 40dp 出头，字一大就互相压住；
      拆开之后每个控件都能拿到 92dp 以上的行高。第 9 页专门展示
      LazVirtualTreeView（TLazVirtualStringTree）。 }
    FPages: array[0..8] of TPanel;
    FNav: array[0..8] of TButton;
    FCurrent: Integer;
    { 相对定位游标：每行 = 上一行控件底部 + 间距。单位 dp。 }
    FCursorY: Integer;
    { 第 8 页：FPC 自带 TFPHTTPClient 文件下载 }
    FVST: TLazVirtualStringTree;
    FUrlEdit, FNameEdit: TEdit;
    FNetInfo: TLabel;
    function NewPage(const AName: string; AIndex: Integer): TPanel;
    { 相对定位：放一行标题并返回该行控件的 y（dp），随后把游标推进
      AHeightDp + ROW_GAP。控件用 DP() 把返回的 dp 值换算成像素。 }
    function BeginRow(AParent: TPanel; const ACaption: string;
      AHeightDp: Integer): Integer;
    procedure BuildPageInput;
    procedure BuildPageSelect;
    procedure BuildPageButtons;
    procedure BuildPageLists;
    procedure BuildPageContainers;
    procedure BuildPageTabs;
    procedure BuildPageCalendar;
    procedure BuildPageNetwork;
    { 第 9 页：LazVirtualTreeView }
    procedure BuildPageVirtualTree;
    procedure TreeGetText(Sender: TBaseVirtualTree; Node: PVirtualNode;
      Column: TColumnIndex; TextType: TVSTTextType;
      var CellText: string);
    procedure DownloadClick(Sender: TObject);
    procedure DownloadData(Sender: TObject; const AContentLength,
      ACurrentPos: Int64);
    procedure SelectPage(AIndex: Integer);
    procedure RescalePageControls;
    procedure NavClick(Sender: TObject);
    procedure BackClick(Sender: TObject);
    procedure Note(ASender: TObject; const AWhat: string);
    procedure CtlEvent(Sender: TObject);
    { 这两个按钮要真正弹出系统对话框：TColorDialog / TFontDialog 走 LCL 的
      Execute -> widgetset ShowModal -> 自绘对话框窗体。 }
    procedure DlgColorClick(Sender: TObject);
    procedure DlgFontClick(Sender: TObject);
    procedure EditChanged(Sender: TObject);
    procedure TrackChanged(Sender: TObject);
    procedure GridSelect(Sender: TObject; ACol, ARow: Integer;
      var CanSelect: Boolean);
    procedure ListSelect(Sender: TObject);
    procedure ListItemSelect(Sender: TObject; Item: TListItem;
      Selected: Boolean);
    procedure PopupShown(Sender: TObject);
    procedure DoLayout;
    procedure FormResized(Sender: TObject);
    function DP(AValue: Integer): Integer;
    function Fnt(ADp: Integer): Integer;
    function AddCaption(AParent: TPanel; const ACaption: string;
      ATop: Integer; ALeftDp: Integer = Col1Cap): TLabel;
  public
    constructor Create(AOwner: TComponent); override;
  end;

{ Opens (or re-focuses) the gallery inside AHost, covering its whole client
  area. ADensity is the physical pixels per dp × 100 (e.g. 150 for 1.5px/dp),
  the same fixed-point value the main demo lays out with. }
procedure ShowWallForm(AHost: TWinControl; ADensity: Integer);

{ Keeps the gallery glued to the host's client area after a resize. }
procedure ResizeWallForm(AW, AH: Integer);

{ 用户点"返回"关闭画廊时回调。主窗体用它把状态栏文案改回来。 }
var
  WallClosedNotify: TNotifyEvent = nil;

implementation

uses
  fphttpclient;

type
  { 第 9 页虚拟树的节点数据：手写建树时每个节点挂一条，各列文本直接取。 }
  TTreeItem = record
    Name: string;
    Kind: string;
    Size: string;
  end;
  PTreeItem = ^TTreeItem;

var
  GWallForm: TWallForm = nil;
  { 宿主告诉我们真实密度之前，页面就得先建出来（构造期不可能知道）。
    ShowWallForm 在 Create 之前把密度放这里，构造函数拿它当 FScale 建页，
    于是每页的 DP() 一次就算成正确像素 —— 不再需要"建好再拆了重建"。 }
  GWallDensity: Integer = 300;

procedure ShowWallForm(AHost: TWinControl; ADensity: Integer);
begin
  if AHost = nil then Exit;
  if GWallForm = nil then
  begin
    { 密度必须在构造前就定下来：页面是在构造函数里一次建好的，按错误的密度
      建完再拆掉重建会把 LCL 的 ActiveDefaultControl 指到已释放的按钮上，
      下一次焦点切换就是空指针崩溃（SIGSEGV @ TCustomButton.
      ActiveDefaultControlChanged）。 }
    GWallDensity := ADensity;
    if GWallDensity < 100 then GWallDensity := 100;
    GWallForm := TWallForm.Create(AHost);
  end;
  GWallForm.FScale := ADensity;
  if GWallForm.FScale < 100 then GWallForm.FScale := 100;
  GWallForm.RescalePageControls;
  GWallForm.SetBounds(0, 0, AHost.ClientWidth, AHost.ClientHeight);
  GWallForm.Visible := True;
  GWallForm.BringToFront;
  GWallForm.DoLayout;
  { 第一次显示时整块区域都是新的，必须让宿主连自己一起失效重画。 }
  GWallForm.Invalidate;
  AHost.Invalidate;
end;

procedure ResizeWallForm(AW, AH: Integer);
begin
  if (GWallForm = nil) or (not GWallForm.Visible) then Exit;
  GWallForm.SetBounds(0, 0, AW, AH);
end;

constructor TWallForm.Create(AOwner: TComponent);
var
  I: Integer;
begin
  inherited Create(AOwner);
  { 父控件必须在建子控件之前定下来。之后再 Parent := 别的宿主，面板会重建
    句柄，而子控件那些已经建好的命中区域还挂在旧句柄上 —— 画面照画，鼠标
    却永远点不到里面的按钮（翻页失效就是这么来的）。 }
  if AOwner is TWinControl then
    Parent := TWinControl(AOwner);
  Caption := 'LCL 控件画廊';
  { 页面按宿主真实密度构造（ShowWallForm 在 Create 之前把密度放进
    GWallDensity）。以前这里写死 300，建完再由 RescalePageControls 拆掉重建，
    结果是字体、行距、坐标各缩一遍的错位，而且释放页面时会把 LCL 的
    ActiveDefaultControl 留在已销毁的按钮上，下一次焦点变化直接崩溃。 }
  FScale := GWallDensity;
  if FScale < 100 then FScale := 100;
  FBaseScale := FScale;  { 子控件按这个密度构造，字号天然一致 }
  FCurrent := -1;
  { 面板贴在宿主窗体上，尺寸由 ShowWallForm / ResizeWallForm 给。
    TControl.Visible 默认就是 True —— 如果保持默认，ShowWallForm 里的
    Visible := True 是个空操作，widgetset 的 ShowHide 就不会跑，控件区域也不
    会被加进父控件的区域树，于是"打开了但什么都没有"。先显式关掉。 }
  Visible := False;
  BevelOuter := bvNone;
  Color := clWhite;

  OnResize := @FormResized;

  FStatus := TLabel.Create(Self);
  FStatus.Name := 'WallStatus';
  FStatus.Parent := Self;
  FStatus.Caption := '就绪';

  BuildPageInput;
  BuildPageSelect;
  BuildPageButtons;
  BuildPageLists;
  BuildPageContainers;
  BuildPageTabs;
  BuildPageCalendar;
  BuildPageNetwork;
  BuildPageVirtualTree;

  // Navigation buttons are created last so they stay above the pages in
  // z-order; the pages themselves are plain panels that never overlap them.
  for I := 0 to 8 do
  begin
    FNav[I] := TButton.Create(Self);
    FNav[I].Name := 'WallNav' + IntToStr(I);
    FNav[I].Parent := Self;
    FNav[I].Tag := I;
    FNav[I].Caption := '第' + IntToStr(I + 1) + '页';
    FNav[I].OnClick := @NavClick;
  end;
  FBack := TButton.Create(Self);
  FBack.Name := 'WallBack';
  FBack.Parent := Self;
  FBack.Caption := '返回';
  FBack.OnClick := @BackClick;

  for I := 0 to 8 do
  begin
    FNav[I].BringToFront;
  end;
  FBack.BringToFront;
  FStatus.BringToFront;

  { TEMP: 调试第 9 页时直接落到这一页，省掉真机点导航（uinput 的触摸坐标和
    实际绘制坐标不一致）。验证完改回 SelectPage(0)。 }
  SelectPage(0);
  DoLayout;
end;

function TWallForm.DP(AValue: Integer): Integer;
begin
  { FScale 是 px/dp × 100，1.5px/dp 存 150；这里还原成物理像素。 }
  Result := AValue * FScale div 100;
end;

function TWallForm.Fnt(ADp: Integer): Integer;
begin
  { 字号同样是 dp -> pt：LCL 的 Font.Size 是磅，96dpi 下 1pt = 4/3 px。
    与主窗体 FontPt 同一个换算，保证画廊和主窗体字号一致。 }
  Result := ADp * FScale * 3 div 400;
  if Result < 6 then Result := 6;
end;

function TWallForm.AddCaption(AParent: TPanel; const ACaption: string;
  ATop: Integer; ALeftDp: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.Caption := ACaption;
  Result.Left := DP(ALeftDp);
  Result.Top := DP(ATop);
  { 名字列要放得下最长的 TFloatSpinEdit，值列从 DP(152) 起。两列布局里右列的
    标题必须挪到右列控件左边（Col2Cap），否则会画在左列控件的名字位置上。 }
  Result.Width := DP(146);
  Result.Font.Size := Fnt(11);
end;

procedure TWallForm.Note(ASender: TObject; const AWhat: string);
var
  lName: string;
begin
  if ASender is TComponent then
    lName := TComponent(ASender).Name
  else
    lName := '?';
  if lName = '' then lName := ASender.ClassName;
  FStatus.Caption := AWhat + ' <- ' + lName;
end;

procedure TWallForm.CtlEvent(Sender: TObject);
begin
  Note(Sender, '事件');
end;

procedure TWallForm.DlgColorClick(Sender: TObject);
var
  D: TColorDialog;
begin
  D := TColorDialog.Create(Self);
  try
    D.Color := clWhite;
    if D.Execute then
      Note(Sender, '颜色 = ' + ColorToString(D.Color))
    else
      Note(Sender, '颜色对话框：取消');
  finally
    D.Free;
  end;
end;

procedure TWallForm.DlgFontClick(Sender: TObject);
var
  D: TFontDialog;
begin
  D := TFontDialog.Create(Self);
  try
    D.Font.Assign(Font);
    if D.Execute then
      Note(Sender, '字体 = ' + D.Font.Name)
    else
      Note(Sender, '字体对话框：取消');
  finally
    D.Free;
  end;
end;

procedure TWallForm.EditChanged(Sender: TObject);
begin
  if Sender is TCustomEdit then
    Note(Sender, '内容=' + TCustomEdit(Sender).Text)
  else if Sender is TCustomComboBox then
    Note(Sender, '选择=' + TCustomComboBox(Sender).Text)
  else if Sender is TCustomSpinEdit then
    Note(Sender, '值=' + IntToStr(TCustomSpinEdit(Sender).Value))
  else
    Note(Sender, '改变');
end;

procedure TWallForm.TrackChanged(Sender: TObject);
begin
  if Sender is TTrackBar then
    Note(Sender, '位置=' + IntToStr(TTrackBar(Sender).Position))
  else if Sender is TScrollBar then
    Note(Sender, '位置=' + IntToStr(TScrollBar(Sender).Position))
  else
    Note(Sender, '改变');
end;

procedure TWallForm.GridSelect(Sender: TObject; ACol, ARow: Integer;
  var CanSelect: Boolean);
begin
  CanSelect := True;
  Note(Sender, Format('单元格 %d,%d', [ACol, ARow]));
end;

procedure TWallForm.ListSelect(Sender: TObject);
begin
  if Sender is TListBox then
    Note(Sender, '行=' + IntToStr(TListBox(Sender).ItemIndex));
end;

procedure TWallForm.ListItemSelect(Sender: TObject; Item: TListItem;
  Selected: Boolean);
begin
  if (Item <> nil) and Selected then
    Note(Sender, '项目=' + Item.Caption);
end;

procedure TWallForm.PopupShown(Sender: TObject);
begin
  Note(Sender, '右键菜单已弹出');
end;

{ --------------------------------------------------------------------------
  Page 1: text input family
  -------------------------------------------------------------------------- }
function TWallForm.NewPage(const AName: string; AIndex: Integer): TPanel;
begin
  Result := TPanel.Create(Self);
  Result.Name := AName;
  Result.Parent := Self;
  Result.Align := alNone;
  { 后端会把 Name 当 Caption 画在面板中央；控件紧凑排列后这块空白露出来，
    必须显式清空，否则页面中间浮着一行 "PageInput" 大字。 }
  Result.Caption := '';
  { 页面字体要显式给：注入型控件（复选框、单选组、标签页、日历、检查列表）
    本身不设字号，靠从父面板继承。父面板用默认小字号时，这些控件的字只有
    旁边 TLabel 的三分之一大，根本看不清。 }
  Result.Font.Size := Fnt(10);
  FPages[AIndex] := Result;
end;

function TWallForm.BeginRow(AParent: TPanel; const ACaption: string;
  AHeightDp: Integer): Integer;
begin
  { 相对定位：标题与控件共用当前游标 y，游标按"本行控件高度 + 间距"推进。
    间距固定 10dp，不再用行号×大行距，空白只由控件真实高度决定。 }
  Result := FCursorY;
  AddCaption(AParent, ACaption, FCursorY);
  Inc(FCursorY, AHeightDp + 10);
end;

{ --------------------------------------------------------------------------
  Page 1: 静态文本与输入
  -------------------------------------------------------------------------- }
procedure TWallForm.BuildPageInput;
var
  P: TPanel;
  E: TEdit;
  M: TMemo;
  C: TComboBox;
  SP: TSpinEdit;
  FP: TFloatSpinEdit;
  ST: TStaticText;
begin
  P := NewPage('PageInput', 0);
  FCursorY := 12;

  with TLabel.Create(Self) do
  begin
    Name := 'LblDemo';
    Parent := P;
    Caption := '普通 TLabel';
    Left := DP(152);
    Top := DP(BeginRow(P, 'TLabel', 28));
    Font.Size := Fnt(12);
  end;

  ST := TStaticText.Create(Self);
  ST.Name := 'StaticDemo';
  ST.Parent := P;
  ST.Caption := 'TStaticText';
  ST.Left := DP(152);
  ST.Top := DP(BeginRow(P, 'TStaticText', 48));
  ST.Width := DP(240);
  ST.Height := DP(48);
  ST.Font.Size := Fnt(12);

  E := TEdit.Create(Self);
  E.Name := 'EditDemo';
  E.Parent := P;
  E.Text := '可编辑文本';
  E.Left := DP(152);
  E.Top := DP(BeginRow(P, 'TEdit', 48));
  E.Width := DP(240);
  E.Height := DP(48);
  E.Font.Size := Fnt(12);
  E.OnChange := @EditChanged;

  C := TComboBox.Create(Self);
  C.Name := 'ComboDemo';
  C.Parent := P;
  C.Items.Add('第一项');
  C.Items.Add('第二项');
  C.Items.Add('第三项');
  C.ItemIndex := 0;
  C.Left := DP(152);
  C.Top := DP(BeginRow(P, 'TComboBox', 48));
  C.Width := DP(240);
  C.Height := DP(48);
  C.Font.Size := Fnt(12);
  C.OnChange := @EditChanged;

  SP := TSpinEdit.Create(Self);
  SP.Name := 'SpinDemo';
  SP.Parent := P;
  SP.MinValue := 0;
  SP.MaxValue := 100;
  SP.Value := 7;
  SP.Left := DP(152);
  SP.Top := DP(BeginRow(P, 'TSpinEdit', 48));
  SP.Width := DP(150);
  SP.Height := DP(48);
  SP.Font.Size := Fnt(12);
  SP.OnChange := @EditChanged;

  FP := TFloatSpinEdit.Create(Self);
  FP.Name := 'FloatSpinDemo';
  FP.Parent := P;
  FP.MinValue := 0;
  FP.MaxValue := 1000;
  FP.Value := 12.5;
  FP.DecimalPlaces := 1;
  FP.Left := DP(152);
  FP.Top := DP(BeginRow(P, 'TFloatSpinEdit', 48));
  FP.Width := DP(150);
  FP.Height := DP(48);
  FP.Font.Size := Fnt(12);

  M := TMemo.Create(Self);
  M.Name := 'MemoDemo';
  M.Parent := P;
  { 一行长文本 + 若干短行：ssBoth 下竖条管行数、横条管这一行超宽的部分。 }
  M.Lines.Clear;
  M.Lines.Add('多行文本第一行：这一行故意写得很长，超出编辑框宽度，用来验证横向滚动条。');
  M.Lines.Add('第二行');
  M.Lines.Add('第三行');
  M.Lines.Add('第四行');
  M.Lines.Add('第五行');
  M.Lines.Add('第六行');
  M.Left := DP(152);
  M.Top := DP(BeginRow(P, 'TMemo', 120));
  M.Width := DP(250);
  M.Height := DP(120);
  M.Font.Size := Fnt(12);
  M.ScrollBars := ssBoth;
  M.OnChange := @EditChanged;
end;

procedure TWallForm.BuildPageSelect;
var
  P: TPanel;
  CB: TCheckBox;
  RB: TRadioButton;
  TG: TToggleBox;
  GB: TGroupBox;
begin
  P := NewPage('PageSelect', 1);
  FCursorY := 12;

  CB := TCheckBox.Create(Self);
  CB.Name := 'CheckDemo';
  CB.Parent := P;
  CB.Caption := '勾选项';
  CB.Left := DP(152);
  CB.Top := DP(BeginRow(P, 'TCheckBox', 48));
  CB.Width := DP(240);
  CB.Height := DP(48);
  CB.AutoSize := False;
  CB.Font.Size := Fnt(12);
  CB.OnChange := @CtlEvent;

  RB := TRadioButton.Create(Self);
  RB.Name := 'RadioDemo';
  RB.Parent := P;
  RB.Caption := '单选项';
  RB.Left := DP(152);
  RB.Top := DP(BeginRow(P, 'TRadioButton', 48));
  RB.Width := DP(240);
  RB.Height := DP(48);
  RB.AutoSize := False;
  RB.Font.Size := Fnt(12);
  RB.OnChange := @CtlEvent;

  TG := TToggleBox.Create(Self);
  TG.Name := 'ToggleDemo';
  TG.Parent := P;
  TG.Caption := '开关按钮';
  TG.Left := DP(152);
  TG.Top := DP(BeginRow(P, 'TToggleBox', 48));
  TG.Width := DP(180);
  TG.Height := DP(48);
  TG.Font.Size := Fnt(12);
  TG.OnChange := @CtlEvent;

  GB := TGroupBox.Create(Self);
  GB.Name := 'GroupDemo';
  GB.Parent := P;
  GB.Caption := '分组框';
  GB.Left := DP(152);
  GB.Top := DP(BeginRow(P, 'TGroupBox', 220));
  GB.Width := DP(250);
  GB.Height := DP(220);
  GB.Font.Size := Fnt(12);
  with TRadioButton.Create(Self) do
  begin
    Name := 'GroupRadioA';
    Parent := GB;
    Caption := '选项 A';
    Left := DP(16);
    Top := DP(50);
    Width := DP(210);
    Height := DP(48);
    AutoSize := False;
    Font.Size := Fnt(12);
    OnChange := @CtlEvent;
  end;
  with TCheckBox.Create(Self) do
  begin
    Name := 'GroupCheckB';
    Parent := GB;
    Caption := '选项 B';
    Left := DP(16);
    Top := DP(126);
    Width := DP(210);
    Height := DP(48);
    AutoSize := False;
    Font.Size := Fnt(12);
    OnChange := @CtlEvent;
  end;
end;

procedure TWallForm.BuildPageButtons;
var
  P: TPanel;
  B: TButton;
  BB: TBitBtn;
  SB: TSpeedButton;
  PB: TProgressBar;
  TB: TTrackBar;
  SC: TScrollBar;
begin
  P := NewPage('PageButtons', 2);
  FCursorY := 12;

  B := TButton.Create(Self);
  B.Name := 'BtnDemo';
  B.Parent := P;
  B.Caption := '普通按钮';
  B.Left := DP(152);
  B.Top := DP(BeginRow(P, 'TButton', 48));
  B.Width := DP(180);
  B.Height := DP(48);
  B.Font.Size := Fnt(12);
  B.OnClick := @CtlEvent;

  BB := TBitBtn.Create(Self);
  BB.Name := 'BitBtnDemo';
  BB.Parent := P;
  BB.Caption := '位图按钮';
  BB.Kind := bkOK;
  BB.Left := DP(152);
  BB.Top := DP(BeginRow(P, 'TBitBtn', 48));
  BB.Width := DP(180);
  BB.Height := DP(48);
  BB.Font.Size := Fnt(12);
  BB.OnClick := @CtlEvent;

  SB := TSpeedButton.Create(Self);
  SB.Name := 'SpeedDemo';
  SB.Parent := P;
  SB.Caption := 'SpeedButton';
  SB.Left := DP(152);
  SB.Top := DP(BeginRow(P, 'TSpeedButton', 48));
  SB.Width := DP(180);
  SB.Height := DP(48);
  SB.Font.Size := Fnt(12);
  SB.OnClick := @CtlEvent;

  PB := TProgressBar.Create(Self);
  PB.Name := 'ProgressDemo';
  PB.Parent := P;
  PB.Min := 0;
  PB.Max := 100;
  PB.Position := 45;
  PB.Left := DP(152);
  PB.Top := DP(BeginRow(P, 'TProgressBar', 44));
  PB.Width := DP(250);
  PB.Height := DP(44);

  TB := TTrackBar.Create(Self);
  TB.Name := 'TrackDemo';
  TB.Parent := P;
  TB.Min := 0;
  TB.Max := 100;
  TB.Position := 30;
  TB.Left := DP(152);
  TB.Top := DP(BeginRow(P, 'TTrackBar', 48));
  TB.Width := DP(250);
  TB.Height := DP(48);
  TB.OnChange := @TrackChanged;

  SC := TScrollBar.Create(Self);
  SC.Name := 'ScrollDemo';
  SC.Parent := P;
  SC.Kind := sbHorizontal;
  SC.Min := 0;
  SC.Max := 100;
  SC.Position := 40;
  SC.Left := DP(152);
  SC.Top := DP(BeginRow(P, 'TScrollBar', 52));
  SC.Width := DP(250);
  SC.Height := DP(52);
  SC.OnChange := @TrackChanged;
end;

procedure TWallForm.BuildPageLists;
var
  P: TPanel;
  LB: TListBox;
  CL: TCheckListBox;
  SG: TStringGrid;
  LV: TListView;
  ColBox: TColorBox;
  I: Integer;
begin
  P := NewPage('PageLists', 3);
  { 页面实际有 ~1270dp × 500dp，够两列放下 5 个列表类控件。左列三个竖排
    （高度按 ~150dp 分掉整页），右列 ListView 加 ColorBox。以前单列竖排，
    TStringGrid 掉到 368dp、TListView 掉到 574dp，都跑到页外去了。 }
  AddCaption(P, 'TListBox', 6);
  LB := TListBox.Create(Self);
  LB.Name := 'ListDemo';
  LB.Parent := P;
  LB.Left := DP(Col1Ctl);
  LB.Top := DP(6);
  LB.Width := DP(ColCtlW);
  LB.Height := DP(152);
  LB.Font.Size := Fnt(12);
  { 多于可见行数，触发 widgetset 的垂直滚动条（TCDListBox.UpdateScrollBar）。 }
  for I := 1 to 24 do
    LB.Items.Add('列表项 ' + IntToStr(I));
  LB.ItemIndex := 0;
  LB.OnClick := @ListSelect;

  AddCaption(P, 'TCheckListBox', 170);
  CL := TCheckListBox.Create(Self);
  CL.Name := 'CheckListDemo';
  CL.Parent := P;
  CL.Left := DP(Col1Ctl);
  CL.Top := DP(170);
  CL.Width := DP(ColCtlW);
  CL.Height := DP(152);
  CL.Font.Size := Fnt(12);
  for I := 1 to 24 do
  begin
    CL.Items.Add('复选 ' + IntToStr(I));
    CL.Checked[I - 1] := True;
  end;

  AddCaption(P, 'TStringGrid', 334);
  SG := TStringGrid.Create(Self);
  SG.Name := 'GridDemo';
  SG.Parent := P;
  SG.Left := DP(Col1Ctl);
  SG.Top := DP(334);
  SG.Width := DP(ColCtlW);
  SG.Height := DP(158);
  SG.Font.Size := Fnt(12);
  SG.ColCount := 6;
  SG.RowCount := 16;
  { 右、底两条滚动条都要：ssBoth。widgetset 侧接通了 SetScrollInfo /
    ShowScrollBar，行/列超出可视区时由 TCDScrollBars 造一对 LCL TScrollBar
    贴在右边和下边。 }
  SG.ScrollBars := ssBoth;
  SG.FixedRows := 1;
  SG.FixedCols := 1;
  { 列宽合计 50+110+80+80+100+90 = 510dp，远大于控件宽 280dp，横向滚动条
    才会出现 —— 之前列宽塞得下，LCL 认为不需要横向滚动，自然看不到底滚动条。 }
  SG.ColWidths[0] := DP(50);
  SG.ColWidths[1] := DP(110);
  SG.ColWidths[2] := DP(80);
  SG.ColWidths[3] := DP(80);
  SG.ColWidths[4] := DP(100);
  SG.ColWidths[5] := DP(90);
  SG.Cells[0, 0] := '行';
  SG.Cells[1, 0] := '名称';
  SG.Cells[2, 0] := '数量';
  SG.Cells[3, 0] := '单价';
  SG.Cells[4, 0] := '金额';
  SG.Cells[5, 0] := '备注';
  for I := 1 to 15 do
  begin
    SG.Cells[0, I] := IntToStr(I);
    SG.Cells[1, I] := '项 ' + IntToStr(I * 10);
    SG.Cells[2, I] := IntToStr(I * 3);
    SG.Cells[3, I] := IntToStr(I * 7);
    SG.Cells[4, I] := IntToStr(I * 21);
    SG.Cells[5, I] := '数据';
  end;
  SG.OnSelectCell := @GridSelect;

  AddCaption(P, 'TListView', 6, Col2Cap);
  LV := TListView.Create(Self);
  LV.Name := 'ListViewDemo';
  LV.Parent := P;
  LV.Left := DP(Col2Ctl);
  LV.Top := DP(6);
  LV.Width := DP(ColCtlW);
  LV.Height := DP(300);
  LV.Font.Size := Fnt(12);
  LV.ViewStyle := vsReport;
  { 只给竖条：列宽合计 320dp 已经超过控件宽 280dp，但 ScrollBars 是
    ssVertical，横向那条必须不出现（内容被裁掉而不是能左右拖）。和上面
    StringGrid 的 ssBoth 对照，就能看出滚动条是跟着属性走的。 }
  LV.ScrollBars := ssVertical;
  LV.Columns.Add.Caption := '名称';
  LV.Columns[0].Width := DP(180);
  LV.Columns.Add.Caption := '值';
  LV.Columns[1].Width := DP(140);
  for I := 1 to 16 do
    with LV.Items.Add do
    begin
      Caption := '行 ' + IntToStr(I);
      SubItems.Add(IntToStr(I * 7));
    end;
  LV.OnSelectItem := @ListItemSelect;

  AddCaption(P, 'TColorBox', 318, Col2Cap);
  ColBox := TColorBox.Create(Self);
  ColBox.Name := 'ColorBoxDemo';
  ColBox.Parent := P;
  ColBox.Left := DP(Col2Ctl);
  ColBox.Top := DP(318);
  ColBox.Width := DP(ColCtlW);
  ColBox.Height := DP(48);
  ColBox.Selected := clSkyBlue;
  ColBox.Font.Size := Fnt(12);
  ColBox.OnChange := @CtlEvent;
end;

procedure TWallForm.BuildPageContainers;
var
  P: TPanel;
  PN: TPanel;
  BV: TBevel;
  SH: TShape;
  IMG: TImage;
  Spl: TSplitter;
  TBar: TToolBar;
  ST: TStatusBar;
  TBtn: TToolButton;
begin
  P := NewPage('PageContainers', 4);
  { 左列容器/装饰（面板、刻度线、图形、图片），右列分隔条 + 工具栏 + 状态栏。
    状态栏放到页面底部 432dp 处，看着才像状态栏；以前它在 486dp，页外。 }
  AddCaption(P, 'TPanel', 6);
  PN := TPanel.Create(Self);
  PN.Name := 'PanelDemo';
  PN.Parent := P;
  PN.Caption := 'TPanel 容器';
  PN.Left := DP(Col1Ctl);
  PN.Top := DP(6);
  PN.Width := DP(ColCtlW);
  PN.Height := DP(80);
  PN.Font.Size := Fnt(12);
  PN.OnClick := @CtlEvent;

  AddCaption(P, 'TBevel', 108);
  BV := TBevel.Create(Self);
  BV.Name := 'BevelDemo';
  BV.Parent := P;
  BV.Shape := bsTopLine;
  BV.Left := DP(Col1Ctl);
  BV.Top := DP(108);
  BV.Width := DP(ColCtlW);
  BV.Height := DP(10);

  AddCaption(P, 'TShape', 140);
  SH := TShape.Create(Self);
  SH.Name := 'ShapeDemo';
  SH.Parent := P;
  SH.Shape := stEllipse;
  SH.Brush.Color := clSkyBlue;
  SH.Left := DP(Col1Ctl);
  SH.Top := DP(140);
  SH.Width := DP(170);
  SH.Height := DP(96);

  AddCaption(P, 'TImage', 262);
  IMG := TImage.Create(Self);
  IMG.Name := 'ImageDemo';
  IMG.Parent := P;
  IMG.Left := DP(Col1Ctl);
  IMG.Top := DP(262);
  IMG.Width := DP(170);
  IMG.Height := DP(120);
  IMG.Picture.Bitmap.Width := DP(170);
  IMG.Picture.Bitmap.Height := DP(120);
  IMG.Picture.Bitmap.Canvas.Brush.Color := clOlive;
  IMG.Picture.Bitmap.Canvas.FillRect(0, 0, DP(170), DP(120));
  IMG.Picture.Bitmap.Canvas.Brush.Color := clWhite;
  IMG.Picture.Bitmap.Canvas.Ellipse(DP(18), DP(16), DP(152), DP(104));

  AddCaption(P, 'TSplitter', 20, Col2Cap);
  Spl := TSplitter.Create(Self);
  Spl.Name := 'SplitterDemo';
  Spl.Parent := P;
  Spl.Align := alNone;
  Spl.Left := DP(Col2Ctl);
  Spl.Top := DP(20);
  Spl.Width := DP(14);
  Spl.Height := DP(60);

  AddCaption(P, 'TToolBar', 104, Col2Cap);
  TBar := TToolBar.Create(Self);
  TBar.Name := 'ToolBarDemo';
  TBar.Parent := P;
  { TToolBar 默认 Align=alTop；不关掉的话 Left/Top/Width/Height 全被 LCL
    布局覆盖，工具栏被吸到页面面板左上角（实测 1,1）并被其它控件盖住。 }
  TBar.Align := alNone;
  TBar.AutoSize := False;
  { 不设 ShowCaptions 的话 TToolButton 只有图标宽度（实测 23px），
    标题根本不显示，工具栏看起来就是空白。 }
  TBar.ShowCaptions := True;
  { 默认 Flat=True：普通状态的按钮不画任何边框（只在悬停/按下时才有），
    整条工具栏看起来就是两串文字。关掉之后 TToolButton.Paint 会按"热态"
    画凸起边框，才是工具栏的样子。 }
  TBar.Flat := False;
  TBar.Font.Size := Fnt(11);
  TBtn := TToolButton.Create(Self);
  TBtn.Parent := TBar;
  TBtn.Caption := '工具一';
  TBtn.OnClick := @CtlEvent;
  TBtn := TToolButton.Create(Self);
  TBtn.Parent := TBar;
  TBtn.Caption := '工具二';
  TBtn.OnClick := @CtlEvent;
  { 位置和尺寸必须放在按钮加完之后：AddButton → RepositionButton 会让
    工具栏按"按钮高度"把自己重新收缩成一条 2px 的细线（实测 ClientHeight=2），
    边框只剩一条横线、标题跑到工具栏外面。 }
  { 按钮默认 22x23（且不跟字体走）：21px 的字几乎把按钮顶满，边线贴着字。
    给足宽高，按钮才像个按钮。 }
  TBar.ButtonHeight := DP(26);
  TBar.ButtonWidth := DP(64);
  TBar.Left := DP(Col2Ctl);
  TBar.Top := DP(104);
  TBar.Width := DP(ColCtlW);
  TBar.Height := DP(46);

  AddCaption(P, 'TStatusBar', 432, Col2Cap);
  ST := TStatusBar.Create(Self);
  ST.Name := 'StatusDemo';
  ST.Parent := P;
  { TStatusBar.SetParent 会把 Align 从 alNone 改成 alBottom，AutoSize 默认
    也是 True：不关掉这两项，设的 Left/Top/Width/Height 全部无效，状态栏
    会缩成一条贴在页面左下角。这里要的是按设计位置独立摆放。 }
  ST.Align := alNone;
  ST.AutoSize := False;
  ST.SimplePanel := True;
  ST.SimpleText := 'TStatusBar 就绪';
  ST.Left := DP(Col2Ctl);
  ST.Top := DP(432);
  ST.Width := DP(ColCtlW);
  ST.Height := DP(44);
  ST.Font.Size := Fnt(11);
end;

procedure TWallForm.BuildPageTabs;
var
  P: TPanel;
  PC: TPageControl;
  TS: TTabSheet;
  TC: TTabControl;
  RS: TRadioGroup;
begin
  P := NewPage('PageTabs', 5);
  { 左列 PageControl 占满页高，右列 TabControl 与 RadioGroup。整页在真实密度
    下重建，页内 TLabel 的 DP(11) 从一开就是 16pt，不再有"页里字特别小"的
    二次缩放问题。 }
  AddCaption(P, 'TPageControl', 6);
  PC := TPageControl.Create(Self);
  PC.Name := 'PageCtlDemo';
  PC.Parent := P;
  PC.Left := DP(Col1Ctl);
  PC.Top := DP(6);
  PC.Width := DP(ColCtlW);
  PC.Height := DP(400);
  PC.Font.Size := Fnt(11);
  TS := TTabSheet.Create(Self);
  TS.PageControl := PC;
  TS.Caption := '第一页';
  with TLabel.Create(Self) do
  begin
    Parent := TS;
    Caption := '这里是第一页';
    Left := DP(16);
    Top := DP(16);
    Font.Size := Fnt(11);
  end;
  TS := TTabSheet.Create(Self);
  TS.PageControl := PC;
  TS.Caption := '第二页';

  AddCaption(P, 'TTabControl', 6, Col2Cap);
  TC := TTabControl.Create(Self);
  TC.Name := 'TabCtlDemo';
  TC.Parent := P;
  TC.Left := DP(Col2Ctl);
  TC.Top := DP(6);
  TC.Width := DP(ColCtlW);
  TC.Height := DP(140);
  TC.Font.Size := Fnt(11);
  TC.Tabs.Add('甲');
  TC.Tabs.Add('乙');
  TC.OnChange := @CtlEvent;
  { TTabControl 没有页对象：它的子控件就是它自己的客户区内容，对所有标签
    共享。位置要避开标签条（高度约 DP(24)），所以从 DP(40) 起排。 }
  with TLabel.Create(Self) do
  begin
    Name := 'TabInnerLabel';
    Parent := TC;
    Caption := '标签页内的 TLabel';
    Left := DP(10);
    Top := DP(40);
    Font.Size := Fnt(11);
  end;
  with TButton.Create(Self) do
  begin
    Name := 'TabInnerBtn';
    Parent := TC;
    Caption := '页内按钮';
    Left := DP(10);
    Top := DP(76);
    Width := DP(120);
    Height := DP(40);
    Font.Size := Fnt(11);
    OnClick := @CtlEvent;
  end;

  AddCaption(P, 'TRadioGroup', 160, Col2Cap);
  RS := TRadioGroup.Create(Self);
  RS.Name := 'RadioGroupDemo';
  RS.Parent := P;
  RS.Caption := '单选项';
  RS.Items.Add('红');
  RS.Items.Add('绿');
  RS.Items.Add('蓝');
  RS.ItemIndex := 0;
  RS.Left := DP(Col2Ctl);
  RS.Top := DP(166);
  RS.Width := DP(ColCtlW);
  RS.Height := DP(160);
  RS.Font.Size := Fnt(11);
  { LCL 给 TCheckGroup/TRadioGroup 的 ChildSizing 写死了 6px 的边距，那是 96dpi
    的常数；3 倍密度下只有两个物理像素，单选圆圈看起来就贴在左边框上。按密度
    放大（第 7 页的复选组同理，那边已经显式设过）。 }
  RS.ChildSizing.LeftRightSpacing := DP(8);
  RS.ChildSizing.TopBottomSpacing := DP(8);
  RS.OnClick := @CtlEvent;
end;

procedure TWallForm.BuildPageCalendar;
var
  P: TPanel;
  CAL: TCalendar;
  CG: TCheckGroup;
  Btn: TButton;
  PM: TPopupMenu;
  PMI: TMenuItem;
  MM: TMainMenu;
  I: Integer;
begin
  P := NewPage('PageCalendar', 6);
  { 左列日历占满页高，右列复选组 + 两个对话框按钮 + 右键菜单宿主。 }
  AddCaption(P, 'TCalendar', 6);
  CAL := TCalendar.Create(Self);
  CAL.Name := 'CalendarDemo';
  CAL.Parent := P;
  CAL.Left := DP(Col1Ctl);
  CAL.Top := DP(6);
  CAL.Width := DP(ColCtlW);
  CAL.Height := DP(320);
  { 日历用 LCL 字号画格子里的日期。DP(11) 在当前密度下是 16pt，
    格子约 60px 高，字高 ~21px，比例正常；以前它停在构造期的 33pt，
    所以看起来"日历的字特别大"。 }
  CAL.Font.Size := Fnt(11);
  CAL.OnChange := @CtlEvent;

  AddCaption(P, 'TCheckGroup', 6, Col2Cap);
  CG := TCheckGroup.Create(Self);
  CG.Name := 'CheckGroupDemo';
  CG.Parent := P;
  CG.Caption := '复选组';
  CG.Items.Add('粗体');
  CG.Items.Add('斜体');
  CG.Items.Add('下划线');
  CG.Left := DP(Col2Ctl);
  CG.Top := DP(6);
  CG.Width := DP(ColCtlW);
  { TCheckGroup 用 ChildSizing 把子复选框均匀摊满整个高度，框子越高行越散。
    只给三行留够字高 + 一点行距，别让它把自己拉成 200dp。 }
  CG.Height := DP(150);
  { 第一行贴着边框顶，正好压在标题"复选组"上。留出标题那一行的高度。 }
  CG.ChildSizing.TopBottomSpacing := DP(14);
  CG.ChildSizing.LeftRightSpacing := DP(6);
  CG.Font.Size := Fnt(11);
  CG.OnClick := @CtlEvent;

  AddCaption(P, '对话框', 166, Col2Cap);
  Btn := TButton.Create(Self);
  Btn.Name := 'DlgColorBtn';
  Btn.Parent := P;
  Btn.Caption := 'TColorDialog';
  Btn.Left := DP(Col2Ctl);
  Btn.Top := DP(166);
  Btn.Width := DP(ColCtlW);
  Btn.Height := DP(48);
  Btn.Font.Size := Fnt(11);
  Btn.OnClick := @DlgColorClick;

  Btn := TButton.Create(Self);
  Btn.Name := 'DlgFontBtn';
  Btn.Parent := P;
  Btn.Caption := 'TFontDialog';
  Btn.Left := DP(Col2Ctl);
  Btn.Top := DP(222);
  Btn.Width := DP(ColCtlW);
  Btn.Height := DP(48);
  Btn.Font.Size := Fnt(11);
  Btn.OnClick := @DlgFontClick;

  AddCaption(P, '右键菜单', 294, Col2Cap);
  PM := TPopupMenu.Create(Self);
  PM.Name := 'WallPopup';
  PM.OnPopup := @PopupShown;
  PMI := TMenuItem.Create(PM);
  PMI.Caption := '菜单项一';
  PMI.OnClick := @CtlEvent;
  PM.Items.Add(PMI);
  PMI := TMenuItem.Create(PM);
  PMI.Caption := '菜单项二';
  PMI.OnClick := @CtlEvent;
  PM.Items.Add(PMI);

  with TPanel.Create(Self) do
  begin
    Name := 'PopupHost';
    Parent := P;
    Caption := '长按 / 右键这里弹出菜单';
    Left := DP(Col2Ctl);
    Top := DP(294);
    Width := DP(ColCtlW);
    Height := DP(80);
    Font.Size := Fnt(11);
    PopupMenu := PM;
    OnClick := @CtlEvent;
  end;

  { 主菜单只是走一遍 TMainMenu 代码路径，窗体本身不挂它。 }
  MM := TMainMenu.Create(Self);
  MM.Name := 'WallMainMenu';
  PMI := TMenuItem.Create(MM);
  PMI.Caption := '文件';
  MM.Items.Add(PMI);
  PMI := TMenuItem.Create(MM);
  PMI.Caption := '退出';
  PMI.OnClick := @CtlEvent;
  MM.Items[0].Add(PMI);
end;

procedure TWallForm.BuildPageNetwork;
var
  P: TPanel;
  B: TButton;
  L: TLabel;
begin
  P := NewPage('PageNetwork', 7);

  AddCaption(P, 'TFPHTTPClient', 6);
  FUrlEdit := TEdit.Create(Self);
  FUrlEdit.Name := 'NetUrlEdit';
  FUrlEdit.Parent := P;
  FUrlEdit.Left := DP(152);
  FUrlEdit.Top := DP(6);
  FUrlEdit.Width := DP(250);
  FUrlEdit.Height := DP(44);
  FUrlEdit.Font.Size := Fnt(10);
  FUrlEdit.Text := 'http://www.example.com/';

  AddCaption(P, '保存文件名', 62);
  FNameEdit := TEdit.Create(Self);
  FNameEdit.Name := 'NetNameEdit';
  FNameEdit.Parent := P;
  FNameEdit.Left := DP(152);
  FNameEdit.Top := DP(62);
  FNameEdit.Width := DP(250);
  FNameEdit.Height := DP(44);
  FNameEdit.Font.Size := Fnt(10);
  FNameEdit.Text := 'downloaded.bin';

  AddCaption(P, '下载', 118);
  B := TButton.Create(Self);
  B.Name := 'NetDownloadBtn';
  B.Parent := P;
  B.Caption := '下载到沙盒';
  B.Left := DP(152);
  B.Top := DP(118);
  B.Width := DP(250);
  B.Height := DP(48);
  B.Font.Size := Fnt(11);
  B.OnClick := @DownloadClick;

  AddCaption(P, '保存目录', 176);
  L := TLabel.Create(Self);
  L.Name := 'NetSaveDir';
  L.Parent := P;
  L.Caption := '/data/storage/el2/base/files/';
  L.Left := DP(152);
  L.Top := DP(176);
  L.Width := DP(250);
  L.Font.Size := Fnt(9);

  AddCaption(P, '结果', 212);
  FNetInfo := TLabel.Create(Self);
  FNetInfo.Name := 'NetResult';
  FNetInfo.Parent := P;
  FNetInfo.Caption := '未下载';
  FNetInfo.Left := DP(152);
  FNetInfo.Top := DP(212);
  FNetInfo.Width := DP(250);
  FNetInfo.Height := DP(90);
  FNetInfo.AutoSize := False;
  FNetInfo.WordWrap := True;
  FNetInfo.Font.Size := Fnt(10);
end;

{ --------------------------------------------------------------------------
  Page 9: LazVirtualTreeView（TLazVirtualStringTree）
  -------------------------------------------------------------------------- }
procedure TWallForm.BuildPageVirtualTree;
var
  P: TPanel;
  VST: TLazVirtualStringTree;
  Col: TVirtualTreeColumn;
  L: TLabel;
  N, Root, Mod1, Frm: PVirtualNode;
  NoteLeft: Integer;

  { 加一个节点，顺手把它的三列数据写进 NodeData。 }
  function AddNode(AParent: PVirtualNode;
    const AName, AKind, ASize: string): PVirtualNode;
  var
    D: PTreeItem;
  begin
    Result := VST.AddChild(AParent);
    D := PTreeItem(VST.GetNodeData(Result));
    if D <> nil then
    begin
      D^.Name := AName;
      D^.Kind := AKind;
      D^.Size := ASize;
    end;
  end;

  { 单元节点 + 它的方法列表（第 5 层）。 }
  function AddUnit(AParent: PVirtualNode; const AName, ASize: string;
    const AMethods: array of string): PVirtualNode;
  var
    I: Integer;
  begin
    Result := AddNode(AParent, AName, '单元', ASize);
    for I := Low(AMethods) to High(AMethods) do
      AddNode(Result, AMethods[I], '方法', '');
  end;

  { 1px 的面板当作边框线用。 }
  function NewLine(ALeft, ATop, AWidth, AHeight: Integer): TPanel;
  begin
    Result := TPanel.Create(Self);
    Result.Parent := P;
    Result.BorderStyle := bsNone;
    Result.BevelOuter := bvNone;
    Result.Caption := '';
    Result.Color := clSilver;
    Result.Left := ALeft;
    Result.Top := ATop;
    Result.Width := AWidth;
    Result.Height := AHeight;
  end;

begin
  P := NewPage('PageVirtualTree', 8);

  { 左列只有 280dp，标题写全名会被右边的控件压掉，用短名；全名在右侧说明里。 }
  AddCaption(P, 'VST', 6);

  VST := TLazVirtualStringTree.Create(Self);
  VST.Name := 'VSTDemo';
  VST.Parent := P;
  VST.Left := DP(Col1Ctl);
  VST.Top := DP(6);
  VST.Width := DP(ColCtlW);
  VST.Height := DP(400);
  VST.Font.Size := Fnt(9);

  { 每个节点要存一条 TTreeItem，必须在任何 AddChild 之前设好。 }
  VST.NodeDataSize := SizeOf(TTreeItem);
  VST.OnGetText := @TreeGetText;

  Col := VST.Header.Columns.Add;
  Col.Text := '名称';
  Col.Width := DP(140);
  Col := VST.Header.Columns.Add;
  Col.Text := '类型';
  Col.Width := DP(48);
  Col := VST.Header.Columns.Add;
  Col.Text := '大小';
  Col.Width := DP(44);
  Col := VST.Header.Columns.Add;
  Col.Text := '层次';
  Col.Width := DP(42);

  { LCL 版 TVTHeader.Options 默认不含 hoVisible，不打开根本不画表头。 }
  VST.Header.Options := VST.Header.Options +
    [hoVisible, hoColumnResize, hoDrag, hoShowSortGlyphs, hoRestrictDrag];
  { 表头标题原先按系统默认字体画（比节点文字小一圈）。表头字体是独立的，
    ParentFont 默认 False，得自己跟树字体一致。 }
  VST.Header.Font.Assign(VST.Font);
  VST.Header.Height := DP(20);
  VST.Header.Background := clBtnFace;
  { 让第 0 列自动伸展吃满表头：否则列宽总和小于控件宽度时，表头右端会留
    一条空白灰带，紧挨着滚动条看起来像"两层"。 }
  VST.Header.AutoSizeIndex := 0;

  { 默认行高写死 18px、不跟字体走；按字号给足，否则相邻行把字切掉。 }
  VST.DefaultNodeHeight := DP(18);
  VST.BorderStyle := bsSingle;

  { ---- 5 层工程树：工程 → 模块 → 窗体/服务 → 单元 → 方法 ---- }

  Root := AddNode(nil, 'LazWeb 演示工程', '工程', '');

  Mod1 := AddNode(Root, '01 表现层 UI', '模块', '');
  Frm := AddNode(Mod1, '主窗体', '窗体', '');
  AddUnit(Frm, 'MainForm.pas', '1.2 KB',
    ['TMainForm.FormCreate', 'TMainForm.FormPaint', 'TMainForm.DoLayout']);
  AddUnit(Frm, 'MainForm.dfm', '3.4 KB', []);
  Frm := AddNode(Mod1, '对话框', '窗体', '');
  AddUnit(Frm, 'AboutDlg.pas', '640 B', ['TAboutDlg.FormCreate']);
  AddUnit(Frm, 'SettingsDlg.pas', '1.8 KB',
    ['TSettingsDlg.ReadConfig', 'TSettingsDlg.WriteConfig']);
  AddNode(Mod1, '主题与资源', '目录', '12 项');

  Mod1 := AddNode(Root, '02 业务层 BLL', '模块', '');
  Frm := AddNode(Mod1, '订单服务', '服务', '');
  AddUnit(Frm, 'TOrderService.pas', '4.1 KB',
    ['CreateOrder', 'CancelOrder', 'QueryOrder']);
  AddUnit(Frm, 'TOrderValidator.pas', '2.2 KB', ['Validate', 'CheckStock']);
  Frm := AddNode(Mod1, '库存服务', '服务', '');
  AddUnit(Frm, 'TStockService.pas', '3.0 KB', ['LockStock', 'ReleaseStock']);

  Mod1 := AddNode(Root, '03 数据层 DAL', '模块', '');
  Frm := AddNode(Mod1, '连接池', '服务', '');
  AddUnit(Frm, 'TDbPool.pas', '2.7 KB', ['Acquire', 'Release']);
  Frm := AddNode(Mod1, '仓储', '目录', '');
  AddUnit(Frm, 'TUserRepo.pas', '1.9 KB', ['FindById', 'Save']);
  AddUnit(Frm, 'TOrderRepo.pas', '2.6 KB', ['FindByUser', 'Insert', 'Delete']);

  Mod1 := AddNode(Root, '04 公共库 Common', '模块', '');
  Frm := AddNode(Mod1, '日志', '服务', '');
  AddUnit(Frm, 'TLog.pas', '980 B', ['Write', 'Rotate']);
  Frm := AddNode(Mod1, '配置', '服务', '');
  AddUnit(Frm, 'TConfig.pas', '1.1 KB', ['Load', 'Save']);

  Mod1 := AddNode(Root, '05 测试', '模块', '');
  Frm := AddNode(Mod1, '单元测试', '目录', '');
  AddUnit(Frm, 'TestOrder.pas', '1.4 KB', ['TestCreate', 'TestCancel']);

  { 全展开一次让 GetNext 能遍历到所有节点，再把第 3 层以下收起：
    首屏看到 工程 → 模块 → 窗体 三级，逐级点开才到单元和方法。 }
  VST.FullExpand;
  N := VST.GetFirst;
  while N <> nil do
  begin
    if VST.GetNodeLevel(N) >= 3 then
      VST.Expanded[N] := False;
    N := VST.GetNext(N);
  end;
  VST.Expanded[VST.GetFirst] := True;

  FVST := VST;

  { 后端目前没有实现窗口边框（TWinControl.BorderStyle 在 customdrawn 上读回
    永远是 bsNone），VST 自己也不会画。用 4 条 1px 的面板把四周描出来 ——
    这是 demo 侧的权宜之计，等后端支持 bsSingle 后可以删掉。 }
  begin
    NewLine(VST.Left - 1, VST.Top - 1, VST.Width + 2, 1);
    NewLine(VST.Left - 1, VST.Top + VST.Height, VST.Width + 2, 1);
    NewLine(VST.Left - 1, VST.Top - 1, 1, VST.Height + 2);
    NewLine(VST.Left + VST.Width, VST.Top - 1, 1, VST.Height + 2);
  end;

  { 树右侧的滚动条现在贴在控件边界外侧（后端按非客户区摆），会让右列标题
    的位置少 16dp，这里把整块说明右移 24dp 让开。 }
  NoteLeft := Col2Cap + 24;
  AddCaption(P, '虚拟树说明', 6, NoteLeft);
  L := TLabel.Create(Self);
  L.Parent := P;
  { 说明文字是"标题 + 正文"的一整块，起点必须和标题同列，紧贴标题下面。
    原先用 Col2Ctl（控件列）会缩进 156dp，看起来像飘在中间。 }
  L.Left := DP(NoteLeft);
  L.Top := DP(34);
  L.Width := DP(320);
  L.Height := DP(300);
  L.AutoSize := False;
  L.WordWrap := True;
  L.Font.Size := Fnt(11);
  { 每行都手动断在 15 个汉字以内：这个后端的 DrawText 还不支持
    DT_WORDBREAK，WordWrap 不会真的折行，长句会一路画到屏幕外面。 }
  L.Caption :=
    'LazVirtualTreeView' + LineEnding +
    '（Lazarus 移植版 VirtualTreeView）' + LineEnding +
    LineEnding +
    '样例树 5 层：' + LineEnding +
    '工程 → 模块 → 窗体/服务' + LineEnding +
    '→ 单元 → 方法，共 60 多节点。' + LineEnding +
    LineEnding +
    '• 节点数据挂在 NodeData 上' + LineEnding +
    '  （TTreeItem 记录）；' + LineEnding +
    '• 四列文本由 OnGetText 按列号取；' + LineEnding +
    '• 点 +/- 逐层展开，最深第 5 层；' + LineEnding +
    '• 表头可拖宽、点列头排序。';
end;

procedure TWallForm.TreeGetText(Sender: TBaseVirtualTree; Node: PVirtualNode;
  Column: TColumnIndex; TextType: TVSTTextType; var CellText: string);
var
  D: PTreeItem;
begin
  if Node = nil then Exit;
  if Column = 3 then
  begin
    { 层次列直接算，不从数据里取 —— 顺便能验证树真的建到了第 5 层。 }
    CellText := 'L' + IntToStr(Sender.GetNodeLevel(Node) + 1);
    Exit;
  end;
  D := PTreeItem(Sender.GetNodeData(Node));
  if D = nil then Exit;
  case Column of
    0: CellText := D^.Name;
    1: CellText := D^.Kind;
    2: CellText := D^.Size;
  end;
end;


procedure TWallForm.DownloadData(Sender: TObject; const AContentLength,
  ACurrentPos: Int64);
begin
  if AContentLength > 0 then
    FNetInfo.Caption := Format('已接收 %d / %d 字节',
      [ACurrentPos, AContentLength])
  else
    FNetInfo.Caption := Format('已接收 %d 字节', [ACurrentPos]);
  FNetInfo.Invalidate;
  if Parent <> nil then
    Parent.Invalidate;
end;

procedure TWallForm.DownloadClick(Sender: TObject);
const
  SaveDir = '/data/storage/el2/base/files/';
var
  URL, FileName, FullName: string;
  Client: TFPHTTPClient;
  Stream: TFileStream;
begin
  URL := Trim(FUrlEdit.Text);
  FileName := Trim(FNameEdit.Text);
  if URL = '' then
  begin
    FNetInfo.Caption := '请先输入 HTTP URL';
    FNetInfo.Invalidate;
    Exit;
  end;
  if FileName = '' then
    FileName := 'downloaded.bin';
  FullName := SaveDir + FileName;

  Client := nil;
  Stream := nil;
  try
    ForceDirectories(SaveDir);
    Client := TFPHTTPClient.Create(nil);
    Client.AllowRedirect := True;
    Client.OnDataReceived := @DownloadData;
    FNetInfo.Caption := '正在连接...';
    FNetInfo.Invalidate;
    Stream := TFileStream.Create(FullName, fmCreate);
    Client.Get(URL, Stream);
    FNetInfo.Caption := Format('下载完成：%d 字节'#10'%s',
      [Stream.Size, FullName]);
  except
    on E: Exception do
      FNetInfo.Caption := '下载失败：' + E.Message;
  end;
  Stream.Free;
  Client.Free;
  FNetInfo.Invalidate;
  if Parent <> nil then
    Parent.Invalidate;
end;

procedure TWallForm.DoLayout;
var
  I: Integer;
  NavH, StatusH, PageTop, PageH, NavW: Integer;
begin
  if FStatus = nil then
    Exit;

  NavH := DP(46);
  StatusH := DP(28);
  { 9 个页面按钮 + 1 个"返回"，十等分。 }
  NavW := (ClientWidth - DP(8)) div 10;

  for I := 0 to 8 do
  begin
    FNav[I].Left := DP(4) + I * NavW;
    FNav[I].Top := DP(4);
    FNav[I].Width := NavW - DP(4);
    FNav[I].Height := NavH - DP(8);
    FNav[I].Font.Size := Fnt(9);
  end;

  if FBack <> nil then
  begin
    FBack.Left := DP(4) + 9 * NavW;
    FBack.Top := DP(4);
    FBack.Width := NavW - DP(4);
    FBack.Height := NavH - DP(8);
    FBack.Font.Size := Fnt(9);
  end;

  PageTop := NavH;
  PageH := ClientHeight - NavH - StatusH;
  for I := 0 to 8 do
  begin
    FPages[I].Left := 0;
    FPages[I].Top := PageTop;
    FPages[I].Width := ClientWidth;
    FPages[I].Height := PageH;
  end;

  FStatus.Left := DP(8);
  FStatus.Top := ClientHeight - StatusH + DP(4);
  FStatus.Width := ClientWidth - DP(16);
  FStatus.Font.Size := Fnt(11);
end;

procedure TWallForm.RescalePageControls;
var
  I: Integer;
  P: TPanel;
begin
  { 页面现在是在构造函数里按 GWallDensity 一次建好的，正常情况下这里什么都不
    用做。只有宿主换了一个不同密度的窗口（罕见）才需要重建，而且重建必须
    在不可见时进行：可见时释放页面会让 LCL 的 ActiveDefaultControl 悬空。 }
  if FScale = FBaseScale then
    Exit;
  if Visible then
    Exit;
  { 释放前先摘掉活动控件与活动默认按钮，否则它们会指向即将销毁的按钮。 }
  if Parent is TCustomForm then
  begin
    TCustomForm(Parent).ActiveControl := nil;
    TCustomForm(Parent).ActiveDefaultControl := nil;
  end;
  for I := 0 to 8 do
  begin
    P := FPages[I];
    FPages[I] := nil;
    if P <> nil then
      P.Free;
  end;
  FCurrent := -1;
  BuildPageInput;
  BuildPageSelect;
  BuildPageButtons;
  BuildPageLists;
  BuildPageContainers;
  BuildPageTabs;
  BuildPageCalendar;
  BuildPageNetwork;
  BuildPageVirtualTree;
  FBaseScale := FScale;
  SelectPage(0);
end;

procedure TWallForm.FormResized(Sender: TObject);
begin
  DoLayout;
end;

procedure TWallForm.NavClick(Sender: TObject);
begin
  SelectPage(TButton(Sender).Tag);
end;

procedure TWallForm.BackClick(Sender: TObject);
begin
  Visible := False;
  if Parent <> nil then
    Parent.Invalidate;
  if Assigned(WallClosedNotify) then
    WallClosedNotify(Self);
end;

procedure TWallForm.SelectPage(AIndex: Integer);
var
  I: Integer;
begin
  if (AIndex < 0) or (AIndex > 8) then Exit;
  FCurrent := AIndex;
  for I := 0 to 8 do
    FPages[I].Visible := I = AIndex;
  for I := 0 to 8 do
    FNav[I].Font.Style := [];
  FNav[AIndex].Font.Style := [fsBold];
  FStatus.Caption := '第 ' + IntToStr(AIndex + 1) + ' 页';

  { 这一页刚显示出来的控件从没被画过，Region 还是空的，单独 Invalidate 它们
    会被当成"没有损坏区域"直接跳过；整块面板失效一次最省事。 }
  FPages[AIndex].Invalidate;
  if HandleAllocated then
    Invalidate;
  { 面板自己的失效区域在这个后端上不足以把整帧推出去（页面的可见性、导航
    按钮的字重都变了），直接让宿主窗体整幅重画。 }
  if Parent <> nil then
    Parent.Invalidate;
end;

initialization
finalization
  FreeAndNil(GWallForm);

end.
