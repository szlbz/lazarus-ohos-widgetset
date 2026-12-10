{
  LCL OHOS Widgetset
  Author: 秋风(QQ:315795176)
  HarmonyOS-only LCL widgetset derived from Lazarus CustomDrawn.
  Android / Cocoa / Win32 / X11 platform code has been removed.
}
{ Local modifications by Qiufeng, DRM/KMS Widgetset Maintainer (QQ: 315795176),
  2026-12-01. Upstream original copyright stays with its respective authors.
  See docs/04-Source-Provenance-and-Acknowledgment.md. }
{
 *****************************************************************************
 *                          CustomDrawnWSDialogs.pp                          *
 *                              --------------                               * 
 *                                                                           *
 *                                                                           *
 *****************************************************************************

 *****************************************************************************
  This file is part of the Lazarus Component Library (LCL)

  See the file COPYING.modifiedLGPL.txt, included in this distribution,
  for details about the license.
 *****************************************************************************
}
unit CustomDrawnWSDialogs;

{$mode objfpc}{$H+}
{$modeswitch anonymousfunctions}
{$modeswitch functionreferences}
{$I customdrawndefines.inc}

interface

uses
  // RTL
  SysUtils, Classes, Types,
  // LCL
  // RTL + LCL
  LCLType, LCLProc, Dialogs, Controls, Forms, Graphics, StdCtrls, ExtCtrls,
  Grids, ComCtrls, Buttons, FileUtil, Masks, LCLIntf, LResources,
  // Widgetset
  WSDialogs, WSLCLClasses,
  customdrawncontrols, customdrawnwscontrols, customdrawnproc
  {$ifdef CD_OHOS}
  , ohoscore
  {$endif}
  ;

type

  { TCDWSCommonDialog }

  TCDWSCommonDialog = class(TWSCommonDialog)
  published
    class function  CreateHandle(const ACommonDialog: TCommonDialog): TLCLHandle; override;
    class procedure DestroyHandle(const ACommonDialog: TCommonDialog); override;
  end;

  { TCDWSFileDialog }

  { Every standard dialog is implemented as a plain LCL form built at
    run time from the controls this widgetset already draws, so the
    dialog code itself is backend independent. }

  TCDWSFileDialog = class(TWSFileDialog)
  published
    class procedure ShowModal(const ACommonDialog: TCommonDialog); override;
  end;

  { TCDWSOpenDialog }

  TCDWSOpenDialog = class(TCDWSFileDialog)
  published
  end;

  { TCDWSSaveDialog }

  TCDWSSaveDialog = class(TCDWSOpenDialog)
  published
  end;

  { TCDWSSelectDirectoryDialog }

  TCDWSSelectDirectoryDialog = class(TCDWSOpenDialog)
  published
    class procedure ShowModal(const ACommonDialog: TCommonDialog); override;
  end;

  { TCDWSColorDialog }

  TCDWSColorDialog = class(TWSColorDialog)
  published
    class procedure ShowModal(const ACommonDialog: TCommonDialog); override;
  end;

  { TCDWSColorButton }

  TCDWSColorButton = class(TWSColorButton)
  published
  end;

  { TCDWSFontDialog }

  TCDWSFontDialog = class(TWSFontDialog)
  published
    class procedure ShowModal(const ACommonDialog: TCommonDialog); override;
  end;


implementation

uses
  Math;

{ ------------------------------------------------------------------
  对话框缩放

  CD 自带的三个对话框（颜色 / 字体 / 文件）的所有坐标和字号都是按 96dpi 的
  桌面像素写死的。手机屏密度是 3 倍，原样搬过来就是一个 160dp 见方的小窗
  挤在左上角，里面的字只有旁边控件文字的三分之一高 —— 看得见，但没法用。

  这里统一乘上 OHOS 上报的密度：DS() 用于坐标和尺寸，CDDlgFont() 用于字号。
  ------------------------------------------------------------------ }

function CDDlgScale: Double;
begin
  {$ifdef CD_OHOS}
  Result := OHOSUIDensity;
  {$else}
  Result := 1;
  {$endif}
  if Result < 1 then Result := 1
  else if Result > 6 then Result := 6;
end;

var
  { 当前正在构建的对话框的缩放系数，由 UseDialogScale 按设计宽度定。 }
  CDlgScaleNow: Double = 1;

{ 对话框按密度放大，但不能超过屏幕宽度 —— 颜色对话框设计宽 480，3 倍密度下
  就是 480dp，比手机竖屏的窗口还宽，右半边整个会被裁掉。按可用宽度再压一下，
  布局仍然等比，只是整体小一点。 }
procedure UseDialogScale(ADesignWidth: Integer);
var
  S: Double;
begin
  S := CDDlgScale;
  if (Screen <> nil) and (Screen.Width > 0) and (ADesignWidth > 0) then
    if ADesignWidth * S > Screen.Width * 0.96 then
      S := Screen.Width * 0.96 / ADesignWidth;
  if S < 1 then S := 1;
  CDlgScaleNow := S;
end;

function DS(AValue: Integer): Integer;
begin
  if CDlgScaleNow <= 1 then Result := AValue
  else Result := Round(AValue * CDlgScaleNow);
end;

function CDDlgFont(APoints: Integer): Integer;
begin
  if CDlgScaleNow <= 1 then Result := APoints
  else Result := Round(APoints * CDlgScaleNow);
end;

{ 窗体默认字体（10pt）在 3 倍密度下只有旁边控件文字的三分之一高。给窗体设字号
  不会传到已经建好的子控件 —— 它们的 Font 还是"继承父字体"，而 CD 绘制入口
  拿到的 Font.Height 就是 0，度量会退回 96dpi。所以逐个写进子控件。 }
procedure ScaleDialogFonts(AForm: TForm);

  procedure Walk(AParent: TWinControl);
  var
    I, lTarget: Integer;
    lCtl: TControl;
  begin
    { 目标字号对应的像素高度。子控件即使"有"字体，也往往还是系统默认的那个
      小字（Height 不为 0，所以不能只看 0），比目标小就换成目标字号。 }
    lTarget := CDDlgFont(10) * 96 div 72;
    for I := 0 to AParent.ControlCount - 1 do
    begin
      lCtl := AParent.Controls[I];
      { 用 Assign 而不是只设 Size：子控件的 Font 默认是"跟着父控件走"，
        只读 Height 可能拿到 0 或系统默认值，绘制时又退回 10pt。整份字体拷
        过去，控件才真正用上放大后的字号。 }
      if Abs(lCtl.Font.Height) < lTarget then
        lCtl.Font.Assign(AForm.Font);
      if lCtl is TWinControl then
        Walk(TWinControl(lCtl));
    end;
  end;

begin
  if CDlgScaleNow <= 1 then Exit;
  AForm.Font.Size := CDDlgFont(10);
  Walk(AForm);
end;

{ 摆好之后还要把窗口挪回可见范围：颜色对话框设计宽 480，密度 3 时被压到
  1210（屏幕 1260 的 96%），再照设计坐标放到 x=151 就有 100 多像素跑到屏幕
  外面 —— 右边那列色块整个看不见。放不下就居中。 }
procedure FitDialogOnScreen(AForm: TForm);
begin
  if Screen = nil then Exit;
  if (Screen.Width > 0) and (AForm.Left + AForm.Width > Screen.Width) then
    AForm.Left := (Screen.Width - AForm.Width) div 2;
  if AForm.Left < 0 then AForm.Left := 0;
  if (Screen.Height > 0) and (AForm.Top + AForm.Height > Screen.Height) then
    AForm.Top := (Screen.Height - AForm.Height) div 2;
  if AForm.Top < 0 then AForm.Top := 0;
end;

type
  TCDFileMode = (fdmOpen, fdmSave, fdmDir);

  { -------------------- file dialog -------------------- }

  TCDFileDialogForm = class(TForm)
  private
    FDlg: TOpenDialog;
    FMode: TCDFileMode;
    FCurDir: string;
    FPaths: TStringList;
    FDirEdit: TEdit;
    FNameEdit: TEdit;
    FList: TListBox;
    FFilterBox: TComboBox;
    procedure Build;
    procedure FillList;
    procedure EnterDir(const ADir: string);
    procedure UpClick(Sender: TObject);
    procedure FilterChanged(Sender: TObject);
    procedure ListDblClick(Sender: TObject);
    procedure ListClick(Sender: TObject);
    procedure DirKeyPress(Sender: TObject; var Key: char);
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
  public
    constructor CreateForDialog(ADlg: TOpenDialog; AMode: TCDFileMode);
    destructor Destroy; override;
  end;

  { -------------------- colour dialog -------------------- }

  TCDColorDialogForm = class(TForm)
  private
    FDlg: TColorDialog;
    FCur: TColor;
    FGrid: TDrawGrid;
    FPreview: TPanel;
    FEdR, FEdG, FEdB: TEdit;
    function  CellColor(ACol, ARow: Integer): TColor;
    procedure GridDraw(Sender: TObject; ACol, ARow: Integer;
      ARect: TRect; AState: TGridDrawState);
    procedure GridSelect(Sender: TObject; ACol, ARow: Integer;
      var CanSelect: Boolean);
    procedure GridMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure SyncEdits;
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
  public
    constructor CreateForDialog(ADlg: TColorDialog);
  end;

  { -------------------- font dialog -------------------- }

  TCDFontDialogForm = class(TForm)
  private
    FDlg: TFontDialog;
    FCurFont: TFont;
    FFontList, FSizeList: TListBox;
    FChkBold, FChkItalic, FChkUnder, FChkStrike: TCheckBox;
    FSample: TPanel;
    procedure Build;
    procedure UpdateSampleBody;
    procedure UpdateSample(Sender: TObject);
    procedure UpdateSelection(Sender: TObject; User: Boolean);
    procedure SyncFromFont;
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
  public
    constructor CreateForDialog(ADlg: TFontDialog);
    destructor Destroy; override;
  end;

{ ------------------------------------------------------------------
  helpers
  ------------------------------------------------------------------ }

function FilterMasks(const AFilter: string; AIndex: Integer): string;
var
  Parts: TStringList;
begin
  Result := '*';
  if AFilter = '' then Exit;
  Parts := TStringList.Create;
  try
    Parts.Delimiter := '|';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := AFilter;
    if (AIndex * 2 + 1) < Parts.Count then
      Result := Parts[AIndex * 2 + 1];
  finally
    Parts.Free;
  end;
end;

procedure FilterDescriptions(const AFilter: string; ADest: TStrings);
var
  Parts: TStringList;
  i: Integer;
begin
  ADest.Clear;
  if AFilter = '' then
  begin
    ADest.Add('所有文件 (*.*)');
    Exit;
  end;
  Parts := TStringList.Create;
  try
    Parts.Delimiter := '|';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := AFilter;
    i := 0;
    while i + 1 < Parts.Count do
    begin
      ADest.Add(Parts[i] + ' (' + Parts[i + 1] + ')');
      Inc(i, 2);
    end;
    if ADest.Count = 0 then ADest.Add('所有文件 (*.*)');
  finally
    Parts.Free;
  end;
end;

function MaskMatches(const AName, AMasks: string): Boolean;
var
  Parts: TStringList;
  i: Integer;
  M: TMask;
begin
  Result := False;
  Parts := TStringList.Create;
  try
    Parts.Delimiter := ';';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := AMasks;
    for i := 0 to Parts.Count - 1 do
    begin
      if Trim(Parts[i]) = '' then Continue;
      M := TMask.Create(Trim(Parts[i]));
      try
        if M.Matches(AName) then Exit(True);
      finally
        M.Free;
      end;
    end;
  finally
    Parts.Free;
  end;
end;

function HSVToColor(AHue, ASat, AVal: Double): TColor;
var
  i: Integer;
  f, p, q, t, r, g, b: Double;
begin
  AHue := AHue - Int(AHue);
  i := Trunc(AHue * 6);
  f := AHue * 6 - i;
  p := AVal * (1 - ASat);
  q := AVal * (1 - f * ASat);
  t := AVal * (1 - (1 - f) * ASat);
  case i mod 6 of
    0: begin r := AVal; g := t; b := p; end;
    1: begin r := q; g := AVal; b := p; end;
    2: begin r := p; g := AVal; b := t; end;
    3: begin r := p; g := q; b := AVal; end;
    4: begin r := t; g := p; b := AVal; end;
  else
    r := AVal; g := p; b := q;
  end;
  Result := RGBToColor(Round(r * 255), Round(g * 255), Round(b * 255));
end;

{ ------------------------------------------------------------------
  TCDFileDialogForm
  ------------------------------------------------------------------ }

constructor TCDFileDialogForm.CreateForDialog(ADlg: TOpenDialog; AMode: TCDFileMode);
begin
  inherited CreateNew(nil);
  FDlg := ADlg;
  FMode := AMode;
  FPaths := TStringList.Create;
  Build;
end;

destructor TCDFileDialogForm.Destroy;
begin
  FPaths.Free;
  inherited Destroy;
end;

procedure TCDFileDialogForm.Build;
var
  BtnUp, BtnOk, BtnCancel: TButton;
  Lbl: TLabel;
begin
  Name := 'CDFileDialog';
  if FDlg.Title <> '' then Caption := FDlg.Title
  else case FMode of
    fdmSave: Caption := '保存文件';
    fdmDir:  Caption := '选择目录';
  else
    Caption := '打开文件';
  end;
  BorderStyle := bsDialog;
  UseDialogScale(720);
  SetBounds(DS(30), DS(20), DS(720), DS(520));

  FCurDir := GetCurrentDir;
  if FDlg.InitialDir <> '' then FCurDir := FDlg.InitialDir
  else if FDlg.FileName <> '' then FCurDir := ExtractFileDir(FDlg.FileName);
  if FCurDir = '' then FCurDir := '/';

  FDirEdit := TEdit.Create(Self);
  FDirEdit.Parent := Self;
  FDirEdit.AutoSize := False;
  FDirEdit.SetBounds(DS(12), DS(12), DS(560), DS(32));

  BtnUp := TButton.Create(Self);
  BtnUp.Parent := Self;
  BtnUp.SetBounds(DS(580), DS(12), DS(120), DS(32));
  BtnUp.Caption := '上一级';
  BtnUp.OnClick := @UpClick;

  FList := TListBox.Create(Self);
  FList.Parent := Self;
  FList.SetBounds(DS(12), DS(54), DS(688), DS(300));
  FList.OnDblClick := @ListDblClick;
  FList.OnClick := @ListClick;

  Lbl := TLabel.Create(Self);
  Lbl.Parent := Self;
  Lbl.SetBounds(DS(12), DS(366), DS(66), DS(28));
  Lbl.Caption := '文件名：';

  FNameEdit := TEdit.Create(Self);
  FNameEdit.Parent := Self;
  FNameEdit.AutoSize := False;
  FNameEdit.SetBounds(DS(80), DS(362), DS(340), DS(32));

  FFilterBox := TComboBox.Create(Self);
  FFilterBox.Parent := Self;
  FFilterBox.SetBounds(DS(432), DS(362), DS(268), DS(32));
  FilterDescriptions(FDlg.Filter, FFilterBox.Items);
  FFilterBox.ItemIndex := 0;
  FFilterBox.OnChange := @FilterChanged;

  BtnOk := TButton.Create(Self);
  BtnOk.Parent := Self;
  BtnOk.SetBounds(DS(500), DS(420), DS(110), DS(44));
  case FMode of
    fdmSave: BtnOk.Caption := '保存';
    fdmDir:  BtnOk.Caption := '确定';
  else
    BtnOk.Caption := '打开';
  end;
  BtnOk.OnClick := @OkClick;

  BtnCancel := TButton.Create(Self);
  BtnCancel.Parent := Self;
  BtnCancel.SetBounds(DS(612), DS(420), DS(110), DS(44));
  BtnCancel.Caption := '取消';
  BtnCancel.OnClick := @CancelClick;

  ScaleDialogFonts(Self);
  FitDialogOnScreen(Self);
  FillList;
end;

procedure TCDFileDialogForm.FillList;
var
  SR: TSearchRec;
  Masks: string;
  i: Integer;
  Dirs, Files: TStringList;
begin
  FPaths.Clear;
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    if FCurDir <> '/' then
    begin
      FPaths.Add(ExtractFileDir(ExcludeTrailingPathDelimiter(FCurDir)));
      FList.Items.Add('[..] 上级目录');
    end;
    Dirs := TStringList.Create;
    Files := TStringList.Create;
    try
      Masks := FilterMasks(FDlg.Filter, Max(0, FFilterBox.ItemIndex));
      if FindFirst(IncludeTrailingPathDelimiter(FCurDir) + '*', faAnyFile, SR) = 0 then
      begin
        repeat
          if (SR.Name = '.') or (SR.Name = '..') then Continue;
          if (SR.Attr and faDirectory) <> 0 then
            Dirs.Add(SR.Name)
          else if (FMode <> fdmDir) and MaskMatches(SR.Name, Masks) then
            Files.Add(SR.Name);
        until FindNext(SR) <> 0;
        FindClose(SR);
      end;
      Dirs.Sort;
      Files.Sort;
      for i := 0 to Dirs.Count - 1 do
      begin
        FPaths.Add(IncludeTrailingPathDelimiter(FCurDir) + Dirs[i]);
        FList.Items.Add('[' + Dirs[i] + ']');
      end;
      for i := 0 to Files.Count - 1 do
      begin
        FPaths.Add(IncludeTrailingPathDelimiter(FCurDir) + Files[i]);
        FList.Items.Add(Files[i]);
      end;
    finally
      Dirs.Free;
      Files.Free;
    end;
  finally
    FList.Items.EndUpdate;
  end;
  FDirEdit.Text := FCurDir;
end;

procedure TCDFileDialogForm.EnterDir(const ADir: string);
begin
  if (ADir <> '') and DirectoryExists(ADir) then
  begin
    FCurDir := ExcludeTrailingPathDelimiter(ADir);
    if FCurDir = '' then FCurDir := '/';
    FillList;
  end;
end;

procedure TCDFileDialogForm.UpClick(Sender: TObject);
begin
  EnterDir(ExtractFileDir(ExcludeTrailingPathDelimiter(FCurDir)));
end;

procedure TCDFileDialogForm.FilterChanged(Sender: TObject);
begin
  FillList;
end;

procedure TCDFileDialogForm.ListDblClick(Sender: TObject);
var
  P: string;
begin
  if FList.ItemIndex < 0 then Exit;
  P := FPaths[FList.ItemIndex];
  if DirectoryExists(P) then
    EnterDir(P)
  else
  begin
    FNameEdit.Text := ExtractFileName(P);
    ModalResult := mrOk;
  end;
end;

procedure TCDFileDialogForm.ListClick(Sender: TObject);
var
  P: string;
begin
  if FList.ItemIndex < 0 then Exit;
  P := FPaths[FList.ItemIndex];
  if (not DirectoryExists(P)) and (FMode <> fdmDir) then
    FNameEdit.Text := ExtractFileName(P);
end;

procedure TCDFileDialogForm.DirKeyPress(Sender: TObject; var Key: char);
begin
  if Key = #13 then EnterDir(FDirEdit.Text);
end;

procedure TCDFileDialogForm.OkClick(Sender: TObject);
var
  P: string;
begin
  if FMode = fdmDir then
  begin
    P := FCurDir;
    if (FList.ItemIndex >= 0) and DirectoryExists(FPaths[FList.ItemIndex]) then
      P := FPaths[FList.ItemIndex];
    FDlg.FileName := ExcludeTrailingPathDelimiter(P);
    ModalResult := mrOk;
    Exit;
  end;
  if Trim(FNameEdit.Text) = '' then Exit;
  P := Trim(FNameEdit.Text);
  if not (P[1] in ['/', '\']) then
    P := IncludeTrailingPathDelimiter(FCurDir) + P;
  if (FMode = fdmOpen) and not FileExists(P) then
  begin
    FNameEdit.Text := '';
    Exit;
  end;
  FDlg.FileName := P;
  ModalResult := mrOk;
end;

procedure TCDFileDialogForm.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

{ ------------------------------------------------------------------
  TCDColorDialogForm
  ------------------------------------------------------------------ }

constructor TCDColorDialogForm.CreateForDialog(ADlg: TColorDialog);
var
  BtnOk, BtnCancel: TButton;
  Lbl: TLabel;
begin
  inherited CreateNew(nil);
  FDlg := ADlg;
  FCur := ADlg.Color;
  Name := 'CDColorDialog';
  Caption := '选择颜色';
  BorderStyle := bsDialog;
  UseDialogScale(480);
  SetBounds(DS(60), DS(40), DS(480), DS(470));

  FGrid := TDrawGrid.Create(Self);
  FGrid.Parent := Self;
  FGrid.SetBounds(DS(12), DS(12), DS(440), DS(200));
  FGrid.ColCount := 16;
  FGrid.RowCount := 8;
  FGrid.FixedCols := 0;
  FGrid.FixedRows := 0;
  FGrid.DefaultColWidth := DS(26);
  FGrid.DefaultRowHeight := DS(24);
  FGrid.OnDrawCell := @GridDraw;
  FGrid.OnSelectCell := @GridSelect;
  FGrid.OnMouseDown := @GridMouseDown;

  FPreview := TPanel.Create(Self);
  FPreview.Parent := Self;
  FPreview.SetBounds(DS(12), DS(224), DS(120), DS(90));
  FPreview.BevelOuter := bvLowered;

  { TEdit 的 AutoSize 会把高度压回到 96dpi 算出来的字高，写死的 32 保留不住。 }
  FEdR := TEdit.Create(Self); FEdR.Parent := Self;
  FEdR.AutoSize := False;
  FEdR.SetBounds(DS(150), DS(230), DS(80), DS(32));
  FEdG := TEdit.Create(Self); FEdG.Parent := Self;
  FEdG.AutoSize := False;
  FEdG.SetBounds(DS(240), DS(230), DS(80), DS(32));
  FEdB := TEdit.Create(Self); FEdB.Parent := Self;
  FEdB.AutoSize := False;
  FEdB.SetBounds(DS(330), DS(230), DS(80), DS(32));
  Lbl := TLabel.Create(Self); Lbl.Parent := Self;
  Lbl.SetBounds(DS(150), DS(266), DS(20), DS(24));
  Lbl.Caption := 'R';
  Lbl := TLabel.Create(Self); Lbl.Parent := Self;
  Lbl.SetBounds(DS(240), DS(266), DS(20), DS(24));
  Lbl.Caption := 'G';
  Lbl := TLabel.Create(Self); Lbl.Parent := Self;
  Lbl.SetBounds(DS(330), DS(266), DS(20), DS(24));
  Lbl.Caption := 'B';

  BtnOk := TButton.Create(Self);
  BtnOk.Parent := Self;
  BtnOk.SetBounds(DS(130), DS(390), DS(110), DS(44));
  BtnOk.Caption := '确定';
  BtnOk.OnClick := @OkClick;

  BtnCancel := TButton.Create(Self);
  BtnCancel.Parent := Self;
  BtnCancel.SetBounds(DS(250), DS(390), DS(110), DS(44));
  BtnCancel.Caption := '取消';
  BtnCancel.OnClick := @CancelClick;

  ScaleDialogFonts(Self);
  FitDialogOnScreen(Self);
  SyncEdits;
end;

function TCDColorDialogForm.CellColor(ACol, ARow: Integer): TColor;
var
  L: Integer;
begin
  if ARow = 0 then
  begin
    L := (ACol * 255) div 15;
    Exit(RGBToColor(L, L, L));
  end;
  Result := HSVToColor((ACol * 15 + (ARow - 1) * 7) / 360,
    0.80, 0.30 + 0.09 * (ARow - 1));
end;

procedure TCDColorDialogForm.GridDraw(Sender: TObject; ACol, ARow: Integer;
  ARect: TRect; AState: TGridDrawState);
begin
  FGrid.Canvas.Brush.Color := CellColor(ACol, ARow);
  FGrid.Canvas.FillRect(ARect);
end;

procedure TCDColorDialogForm.GridSelect(Sender: TObject; ACol, ARow: Integer;
  var CanSelect: Boolean);
begin
  FCur := CellColor(ACol, ARow);
  SyncEdits;
end;

{ 直接接管 MouseDown，不依赖 TDrawGrid 自己的选中逻辑 —— 那个逻辑要先拿到
  焦点才继续，而在本后端里网格常常拿不到焦点（SetFocus 是空实现），于是点一下
  格子什么都不会发生。MouseToCell 能把坐标换算成格子，选中直接落到 FCur。 }
procedure TCDColorDialogForm.GridMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  ACol, ARow: Integer;
begin
  if Button <> mbLeft then Exit;
  FGrid.MouseToCell(X, Y, ACol, ARow);
  if (ACol < 0) or (ARow < 0) or (ACol >= FGrid.ColCount)
    or (ARow >= FGrid.RowCount) then Exit;
  FCur := CellColor(ACol, ARow);
  SyncEdits;
end;

procedure TCDColorDialogForm.SyncEdits;
var
  C: TColor;
begin
  C := ColorToRGB(FCur);
  FEdR.Text := IntToStr(Red(C));
  FEdG.Text := IntToStr(Green(C));
  FEdB.Text := IntToStr(Blue(C));
  FPreview.Color := FCur;
end;

procedure TCDColorDialogForm.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TCDColorDialogForm.OkClick(Sender: TObject);
begin
  FCur := RGBToColor(StrToIntDef(FEdR.Text, 0), StrToIntDef(FEdG.Text, 0),
    StrToIntDef(FEdB.Text, 0));
  ModalResult := mrOk;
end;

{ ------------------------------------------------------------------
  TCDFontDialogForm
  ------------------------------------------------------------------ }

constructor TCDFontDialogForm.CreateForDialog(ADlg: TFontDialog);
begin
  inherited CreateNew(nil);
  FDlg := ADlg;
  FCurFont := TFont.Create;
  Build;
end;

destructor TCDFontDialogForm.Destroy;
begin
  FCurFont.Free;
  inherited Destroy;
end;

procedure TCDFontDialogForm.Build;
var
  BtnOk, BtnCancel: TButton;
begin
  Name := 'CDFontDialog';
  Caption := '选择字体';
  BorderStyle := bsDialog;
  UseDialogScale(620);
  SetBounds(DS(40), DS(30), DS(620), DS(480));

  FFontList := TListBox.Create(Self);
  FFontList.Parent := Self;
  FFontList.SetBounds(DS(12), DS(12), DS(300), DS(340));
  FFontList.OnSelectionChange := @UpdateSelection;

  FSizeList := TListBox.Create(Self);
  FSizeList.Parent := Self;
  FSizeList.SetBounds(DS(324), DS(12), DS(80), DS(340));
  FSizeList.Items.CommaText := '8,9,10,11,12,14,16,18,20,24,28,32,36,48,72';
  FSizeList.OnSelectionChange := @UpdateSelection;

  FChkBold := TCheckBox.Create(Self);
  FChkBold.Parent := Self; FChkBold.SetBounds(DS(418), DS(16), DS(180), DS(34));
  FChkBold.AutoSize := False;
  FChkBold.Caption := '粗体'; FChkBold.OnChange := @UpdateSample;
  FChkItalic := TCheckBox.Create(Self);
  FChkItalic.Parent := Self; FChkItalic.SetBounds(DS(418), DS(58), DS(180), DS(34));
  FChkItalic.AutoSize := False;
  FChkItalic.Caption := '斜体'; FChkItalic.OnChange := @UpdateSample;
  FChkUnder := TCheckBox.Create(Self);
  FChkUnder.Parent := Self; FChkUnder.SetBounds(DS(418), DS(100), DS(180), DS(34));
  FChkUnder.AutoSize := False;
  FChkUnder.Caption := '下划线'; FChkUnder.OnChange := @UpdateSample;
  FChkStrike := TCheckBox.Create(Self);
  FChkStrike.Parent := Self; FChkStrike.SetBounds(DS(418), DS(142), DS(180), DS(34));
  FChkStrike.AutoSize := False;
  FChkStrike.Caption := '删除线'; FChkStrike.OnChange := @UpdateSample;

  FSample := TPanel.Create(Self);
  FSample.Parent := Self;
  FSample.SetBounds(DS(12), DS(360), DS(480), DS(60));
  FSample.Caption := 'AaBbCc 中文示例 123';

  BtnOk := TButton.Create(Self);
  BtnOk.Parent := Self;
  BtnOk.SetBounds(DS(392), DS(430), DS(110), DS(44));
  BtnOk.Caption := '确定';
  BtnOk.OnClick := @OkClick;

  BtnCancel := TButton.Create(Self);
  BtnCancel.Parent := Self;
  BtnCancel.SetBounds(DS(504), DS(430), DS(110), DS(44));
  BtnCancel.Caption := '取消';
  BtnCancel.OnClick := @CancelClick;

  FFontList.Items.Assign(Screen.Fonts);
  FFontList.Sorted := True;
  FCurFont.Assign(FDlg.Font);
  SyncFromFont;
  ScaleDialogFonts(Self);
  FitDialogOnScreen(Self);
  UpdateSampleBody;
end;

procedure TCDFontDialogForm.SyncFromFont;
var
  i: Integer;
begin
  i := FFontList.Items.IndexOf(FCurFont.Name);
  if i >= 0 then FFontList.ItemIndex := i;
  i := FSizeList.Items.IndexOf(IntToStr(FCurFont.Size));
  if i >= 0 then FSizeList.ItemIndex := i
  else if FSizeList.Items.Count > 0 then FSizeList.ItemIndex := 2;
  FChkBold.Checked := fsBold in FCurFont.Style;
  FChkItalic.Checked := fsItalic in FCurFont.Style;
  FChkUnder.Checked := fsUnderline in FCurFont.Style;
  FChkStrike.Checked := fsStrikeOut in FCurFont.Style;
end;

procedure TCDFontDialogForm.UpdateSampleBody;
var
  Styles: TFontStyles;
begin
  if FFontList.ItemIndex >= 0 then
    FCurFont.Name := FFontList.Items[FFontList.ItemIndex];
  if FSizeList.ItemIndex >= 0 then
    FCurFont.Size := StrToIntDef(FSizeList.Items[FSizeList.ItemIndex], 10);
  { Font.Style is a property, so it cannot be passed to Include(). }
  Styles := [];
  if FChkBold.Checked then Include(Styles, fsBold);
  if FChkItalic.Checked then Include(Styles, fsItalic);
  if FChkUnder.Checked then Include(Styles, fsUnderline);
  if FChkStrike.Checked then Include(Styles, fsStrikeOut);
  FCurFont.Style := Styles;
  FSample.Font.Assign(FCurFont);
end;

procedure TCDFontDialogForm.UpdateSample(Sender: TObject);
begin
  UpdateSampleBody;
end;

procedure TCDFontDialogForm.UpdateSelection(Sender: TObject; User: Boolean);
begin
  UpdateSampleBody;
end;

procedure TCDFontDialogForm.OkClick(Sender: TObject);
begin
  ModalResult := mrOk;
end;

procedure TCDFontDialogForm.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

{ ------------------------------------------------------------------
  WS entry points
  ------------------------------------------------------------------ }

class function TCDWSCommonDialog.CreateHandle(
  const ACommonDialog: TCommonDialog): TLCLHandle;
begin
  Result := 0;
end;

class procedure TCDWSCommonDialog.DestroyHandle(const ACommonDialog: TCommonDialog);
begin
end;

class procedure TCDWSFileDialog.ShowModal(const ACommonDialog: TCommonDialog);
var
  F: TCDFileDialogForm;
begin
  F := TCDFileDialogForm.CreateForDialog(TOpenDialog(ACommonDialog), fdmOpen);
  try
    if F.ShowModal = mrOk then
      ACommonDialog.UserChoice := mrOk
    else
      ACommonDialog.UserChoice := mrCancel;
  finally
    F.Free;
  end;
end;

class procedure TCDWSSelectDirectoryDialog.ShowModal(
  const ACommonDialog: TCommonDialog);
var
  F: TCDFileDialogForm;
begin
  F := TCDFileDialogForm.CreateForDialog(TOpenDialog(ACommonDialog), fdmDir);
  try
    if F.ShowModal = mrOk then
      ACommonDialog.UserChoice := mrOk
    else
      ACommonDialog.UserChoice := mrCancel;
  finally
    F.Free;
  end;
end;

class procedure TCDWSColorDialog.ShowModal(const ACommonDialog: TCommonDialog);
var
  F: TCDColorDialogForm;
begin
  F := TCDColorDialogForm.CreateForDialog(TColorDialog(ACommonDialog));
  try
    if F.ShowModal = mrOk then
    begin
      TColorDialog(ACommonDialog).Color := F.FCur;
      ACommonDialog.UserChoice := mrOk;
    end
    else
      ACommonDialog.UserChoice := mrCancel;
  finally
    F.Free;
  end;
end;

class procedure TCDWSFontDialog.ShowModal(const ACommonDialog: TCommonDialog);
var
  F: TCDFontDialogForm;
begin
  F := TCDFontDialogForm.CreateForDialog(TFontDialog(ACommonDialog));
  try
    if F.ShowModal = mrOk then
    begin
      TFontDialog(ACommonDialog).Font.Assign(F.FCurFont);
      ACommonDialog.UserChoice := mrOk;
    end
    else
      ACommonDialog.UserChoice := mrCancel;
  finally
    F.Free;
  end;
end;

end.
