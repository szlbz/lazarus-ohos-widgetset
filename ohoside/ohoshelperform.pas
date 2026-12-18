unit ohoshelperform;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Dialogs, Messages,
  LazFileUtils, ohosideutils;

type
  TOHOSHelperForm = class(TForm)
  private
    CbTarget: TComboBox;
    MemoLog: TMemo;
    BtnBuildDeploy: TButton;
    BtnBuildOnly: TButton;
    BtnStart: TButton;
    BtnLog: TButton;
    BtnConfig: TButton;
    BtnClose: TButton;
    LblProject: TLabel;
    LblBusy: TLabel;
    procedure BuildDeployClick(Sender: TObject);
    procedure BuildOnlyClick(Sender: TObject);
    procedure StartClick(Sender: TObject);
    procedure LogClick(Sender: TObject);
    procedure ConfigClick(Sender: TObject);
    procedure CloseClick(Sender: TObject);
    function ProjectDir: string;
    function TargetName: string;
    function TargetArg: string;
    function BuildScriptName(const ATarget: string): string;
    function RunScript(const AName, AArgs: string): Integer;
    procedure Log(const S: string);
    procedure SetBusy(ABusy: Boolean);
    function PrepareConfig: Boolean;
  public
    constructor Create(AOwner: TComponent); override;
  end;

var
  OHOSHelperFormInstance: TOHOSHelperForm;

procedure ShowOHOSHelper;

implementation

procedure ShowOHOSHelper;
begin
  if OHOSHelperFormInstance = nil then
    OHOSHelperFormInstance := TOHOSHelperForm.Create(nil);
  OHOSHelperFormInstance.Show;
  OHOSHelperFormInstance.BringToFront;
end;

constructor TOHOSHelperForm.Create(AOwner: TComponent);
var
  P: TPanel;
begin
  inherited CreateNew(AOwner, 0);
  Caption := 'OHOS 助手 — 编译 / 打包 / 部署 / 日志';
  Position := poScreenCenter;
  Width := 820;
  Height := 620;

  P := TPanel.Create(Self);
  P.Parent := Self;
  P.Align := alTop;
  P.Height := 92;

  LblProject := TLabel.Create(Self);
  LblProject.Parent := P;
  LblProject.Left := 12;
  LblProject.Top := 10;
  LblProject.Width := 770;
  LblProject.Caption := '当前项目：' + ProjectDir;
  LblProject.AutoSize := False;

  CbTarget := TComboBox.Create(Self);
  CbTarget.Parent := P;
  CbTarget.Left := 12;
  CbTarget.Top := 40;
  CbTarget.Width := 190;
  CbTarget.Style := csDropDownList;
  CbTarget.Items.Add('真机（aarch64）');
  CbTarget.Items.Add('虚拟机 / 模拟器（x86_64）');
  CbTarget.ItemIndex := 0;

  BtnBuildDeploy := TButton.Create(Self);
  BtnBuildDeploy.Parent := P;
  BtnBuildDeploy.Left := 215;
  BtnBuildDeploy.Top := 38;
  BtnBuildDeploy.Width := 190;
  BtnBuildDeploy.Caption := '一键编译打包并安装';
  BtnBuildDeploy.OnClick := @BuildDeployClick;

  BtnBuildOnly := TButton.Create(Self);
  BtnBuildOnly.Parent := P;
  BtnBuildOnly.Left := 412;
  BtnBuildOnly.Top := 38;
  BtnBuildOnly.Width := 120;
  BtnBuildOnly.Caption := '仅编译打包';
  BtnBuildOnly.OnClick := @BuildOnlyClick;

  BtnStart := TButton.Create(Self);
  BtnStart.Parent := P;
  BtnStart.Left := 540;
  BtnStart.Top := 38;
  BtnStart.Width := 100;
  BtnStart.Caption := '启动应用';
  BtnStart.OnClick := @StartClick;

  BtnLog := TButton.Create(Self);
  BtnLog.Parent := P;
  BtnLog.Left := 648;
  BtnLog.Top := 38;
  BtnLog.Width := 90;
  BtnLog.Caption := '刷新日志';
  BtnLog.OnClick := @LogClick;

  LblBusy := TLabel.Create(Self);
  LblBusy.Parent := P;
  LblBusy.Left := 12;
  LblBusy.Top := 68;
  LblBusy.Caption := '';

  MemoLog := TMemo.Create(Self);
  MemoLog.Parent := Self;
  MemoLog.Align := alClient;
  MemoLog.ScrollBars := ssVertical;
  MemoLog.ReadOnly := True;
  MemoLog.WordWrap := False;
  MemoLog.Font.Name := 'Consolas';
  MemoLog.Font.Size := 9;

  BtnConfig := TButton.Create(Self);
  BtnConfig.Parent := Self;
  BtnConfig.Align := alBottom;
  BtnConfig.Caption := '配置工具路径 / 包名 / 签名';
  BtnConfig.OnClick := @ConfigClick;

  BtnClose := TButton.Create(Self);
  BtnClose.Parent := Self;
  BtnClose.Align := alBottom;
  BtnClose.Caption := '关闭';
  BtnClose.OnClick := @CloseClick;

  Log('目标：' + TargetName);
end;

function TOHOSHelperForm.ProjectDir: string;
begin
  Result := CurrentOHOSProjectDir;
end;

function TOHOSHelperForm.TargetName: string;
begin
  if CbTarget.ItemIndex = 1 then
    Result := 'emulator'
  else
    Result := 'device';
end;

function TOHOSHelperForm.TargetArg: string;
begin
  if TargetName = 'emulator' then
    Result := 'emulator'
  else
    Result := 'device';
end;

function TOHOSHelperForm.BuildScriptName(const ATarget: string): string;
begin
  if ATarget = 'emulator' then
    Result := 'build-x64.sh'
  else
    Result := 'build-arm64.sh';
end;

procedure TOHOSHelperForm.Log(const S: string);
begin
  MemoLog.Lines.Add(S);
  MemoLog.SelStart := Length(MemoLog.Text);
  MemoLog.Perform(EM_SCROLLCARET, 0, 0);
end;

procedure TOHOSHelperForm.SetBusy(ABusy: Boolean);
begin
  BtnBuildDeploy.Enabled := not ABusy;
  BtnBuildOnly.Enabled := not ABusy;
  if ABusy then
  begin
    LblBusy.Caption := '执行中，请稍等...';
    Screen.Cursor := crHourGlass;
  end
  else
  begin
    LblBusy.Caption := '';
    Screen.Cursor := crDefault;
  end;
  Application.ProcessMessages;
end;

function TOHOSHelperForm.PrepareConfig: Boolean;
var
  D, Bundle: string;
  C: TOHOSToolConfig;
begin
  Result := False;
  D := ProjectDir;
  if (D = '') or (not DirectoryExists(D)) then
  begin
    Log('没有打开的工程，或工程尚未保存。');
    Exit;
  end;
  if not FileExists(D + PathDelim + 'scripts' + PathDelim + 'build-hap.sh') then
  begin
    { 旧版本生成的工程可能缺骨架：现场补齐，避免要求用户重建工程 }
    Log('工程缺少 HAP 骨架，正在从模板补齐...');
    if EnsureProjectExtras(D, ReadProjectKind(D)) then
      Log('HAP 骨架与构建脚本已补齐。')
    else
    begin
      Log('当前工程不是 OHOS 应用：缺少 lclapp.pas / scripts/build-hap.sh。');
      Exit;
    end;
  end;
  C := LoadToolConfig;
  Bundle := C.BundleName;
  if Bundle = '' then
  begin
    if not InputQuery('OHOS 助手', '应用 BundleName：', Bundle) then Exit;
    if Bundle = '' then Bundle := 'com.example.ohosapp';
    C.BundleName := Bundle;
    SaveToolConfig(C);
  end;
  WriteConfigSh(D, C, TargetName);
  Result := True;
end;

function TOHOSHelperForm.RunScript(const AName, AArgs: string): Integer;
var
  D: string;
begin
  D := ProjectDir;
  Log('=== ' + AName + ' ' + AArgs + ' ===');
  Result := RunShellScript(D + PathDelim + 'scripts' + PathDelim + AName,
    AArgs, MemoLog.Lines);
  Log('EXIT=' + IntToStr(Result));
  Application.ProcessMessages;
end;

procedure TOHOSHelperForm.BuildDeployClick(Sender: TObject);
var
  D: string;
begin
  if not PrepareConfig then Exit;
  D := ProjectDir;
  LblProject.Caption := '当前项目：' + D;
  MemoLog.Lines.Clear;
  Log('目标：' + TargetName);
  SetBusy(True);
  try
    if RunScript(BuildScriptName(TargetName), '') <> 0 then
    begin
      Log('Pascal 库编译失败，已停止。');
      Exit;
    end;
    if RunScript('build-hap.sh', '') <> 0 then
    begin
      Log('HAP 打包失败，已停止。');
      Exit;
    end;
    if RunScript('sign.sh', '') <> 0 then
    begin
      Log('签名失败，已停止。');
      Exit;
    end;
    RunScript('deploy.sh', TargetArg);
    RunScript('logs.sh', TargetArg);
  finally
    SetBusy(False);
  end;
end;

procedure TOHOSHelperForm.BuildOnlyClick(Sender: TObject);
begin
  if not PrepareConfig then Exit;
  MemoLog.Lines.Clear;
  Log('目标：' + TargetName);
  SetBusy(True);
  try
    if RunScript(BuildScriptName(TargetName), '') <> 0 then Exit;
    if RunScript('build-hap.sh', '') <> 0 then Exit;
    RunScript('sign.sh', '');
  finally
    SetBusy(False);
  end;
end;

procedure TOHOSHelperForm.StartClick(Sender: TObject);
begin
  if not PrepareConfig then Exit;
  MemoLog.Lines.Clear;
  RunScript('deploy.sh', TargetArg);
end;

procedure TOHOSHelperForm.LogClick(Sender: TObject);
begin
  if not PrepareConfig then Exit;
  MemoLog.Lines.Clear;
  RunScript('logs.sh', TargetArg);
end;

procedure TOHOSHelperForm.ConfigClick(Sender: TObject);
var
  C: TOHOSToolConfig;
  S: string;
begin
  C := LoadToolConfig;
  S := C.DevEcoDir;
  if not InputQuery('OHOS 助手', 'DevEco Studio 目录：', S) then Exit;
  C.DevEcoDir := S;
  S := C.LazarusDir;
  if InputQuery('OHOS 助手', 'Lazarus 目录：', S) then C.LazarusDir := S;
  S := C.FpcSrcDir;
  if InputQuery('OHOS 助手', '打过 OHOS patch 的 FPC 源码目录：', S) then C.FpcSrcDir := S;
  S := C.FpcUnitsDir;
  if InputQuery('OHOS 助手', 'FPC OHOS units 目录：', S) then C.FpcUnitsDir := S;
  S := C.BashPath;
  if InputQuery('OHOS 助手', 'bash.exe 路径（留空自动探测）：', S) then C.BashPath := S;
  S := C.BundleName;
  if InputQuery('OHOS 助手', 'BundleName：', S) then C.BundleName := S;
  S := C.SignProfile;
  if InputQuery('OHOS 助手', '签名 profile（可留空）：', S) then C.SignProfile := S;
  S := C.CertChain;
  if InputQuery('OHOS 助手', '证书链（可留空）：', S) then C.CertChain := S;
  S := C.KeyStore;
  if InputQuery('OHOS 助手', 'keystore（可留空）：', S) then C.KeyStore := S;
  SaveToolConfig(C);
  Log('配置已保存到 ' + OHOSideConfigFile);
end;

procedure TOHOSHelperForm.CloseClick(Sender: TObject);
begin
  Close;
end;

initialization
  OHOSHelperFormInstance := nil;

finalization
  FreeAndNil(OHOSHelperFormInstance);

end.
