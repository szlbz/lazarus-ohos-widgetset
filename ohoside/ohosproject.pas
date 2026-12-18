unit ohosproject;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Dialogs, Controls, LCLType,
  LazFileUtils, ProjectIntf, CompOptsIntf, ohosideutils;

const
  { 模板读取失败时的最小可编译 library 骨架：保证 InitProject 永不 mrAbort
    （mrAbort 会让 IDE fallback 到内置 Program 描述符，生成 project1.lpr）。 }
  FallbackLibrarySource =
    'library lclapp;' + LineEnding +
    '{$mode objfpc}{$H+}' + LineEnding + LineEnding +
    'uses' + LineEnding +
    '  Classes, SysUtils, Interfaces;' + LineEnding + LineEnding +
    'var' + LineEnding +
    '  GStarted: Boolean = False;' + LineEnding + LineEnding +
    'function OHOS_LCL_Start(Wnd: Pointer; AWidth, AHeight: Integer): Integer; cdecl;' +
    LineEnding +
    'begin Result := 0; end;' + LineEnding +
    'function OHOS_LCL_Resize(AWidth, AHeight: Integer): Integer; cdecl;' + LineEnding +
    'begin Result := 0; end;' + LineEnding +
    'function OHOS_LCL_Pointer(AAction, AId, AX, AY: Integer): Integer; cdecl;' +
    LineEnding +
    'begin Result := 0; end;' + LineEnding +
    'function OHOS_LCL_Stop: Integer; cdecl;' + LineEnding +
    'begin GStarted := False; Result := 0; end;' + LineEnding + LineEnding +
    'exports' + LineEnding +
    '  OHOS_LCL_Start, OHOS_LCL_Resize, OHOS_LCL_Pointer, OHOS_LCL_Stop;' + LineEnding +
    LineEnding +
    'begin' + LineEnding +
    'end.' + LineEnding;

type
  { 新建项目 → 项目 → OHOS 应用 的公共实现。

    与 lazarusWeb 向导同一套模式：本描述符只让工程保持"虚拟"（相对文件名、
    不建目录、不写盘），DoInitDescriptor 的选择存实例字段；HAP / 脚本 / 配置
    这些 IDE 工程模型表达不了的文件，由 TOHOSProjectFinalizer 在保存落盘后补写。

    两个子类对应"新建项目"里的两个入口：
      TOHOSBlankDescriptor - 空白工程，只带 OHOS 必须项，最小可编译打包安装
      TOHOSAppDescriptor   - 完整参考示例（SQLite CRUD / 报表 / 窗口管理） }
  TOHOSAppDescriptorBase = class(TProjectDescriptor)
  private
    FAppName: string;
    FDisplayName: string;
    FBundleName: string;
    function SanitizeName(const S: string): string;
    procedure ForceLibraryOptions(AProject: TLazProject);
  protected
    { 工程类型，落到 .ohos-kind，决定保存后补哪些文件 }
    function ProjectKind: TOHOSProjectKind; virtual; abstract;
    { 主单元模板，相对 templates/ 的路径 }
    function MainTemplate: string; virtual; abstract;
    { 是否把示例专用单元也作为工程文件打开 }
    function WithDemoUnits: Boolean; virtual;
  public
    constructor Create; override;
    function DoInitDescriptor: TModalResult; override;
    function InitProject(AProject: TLazProject): TModalResult; override;
    function CreateStartFiles(AProject: TLazProject): TModalResult; override;
  end;

  { 新建项目 → 项目 → OHOS 应用（空白） }
  TOHOSBlankDescriptor = class(TOHOSAppDescriptorBase)
  protected
    function ProjectKind: TOHOSProjectKind; override;
    function MainTemplate: string; override;
    function WithDemoUnits: Boolean; override;
  public
    constructor Create; override;
    function GetLocalizedName: string; override;
    function GetLocalizedDescription: string; override;
  end;

  { 新建项目 → 项目 → OHOS 示例应用 }
  TOHOSAppDescriptor = class(TOHOSAppDescriptorBase)
  protected
    function ProjectKind: TOHOSProjectKind; override;
    function MainTemplate: string; override;
  public
    constructor Create; override;
    function GetLocalizedName: string; override;
    function GetLocalizedDescription: string; override;
  end;

var
  ProjectDescriptorOHOSApp: TOHOSAppDescriptor;
  ProjectDescriptorOHOSBlank: TOHOSBlankDescriptor;

implementation

constructor TOHOSAppDescriptorBase.Create;
begin
  inherited Create;
  { Name 是 IDE 内部唯一标识，必须用 ASCII 且不能与其它描述符重名；
    中文显示名走 GetLocalizedName。
    注意：不能带 pfUseDefaultCompilerOptions——InitNewProject 在 InitProject
    之后会合并默认工程选项（defaultprojectoptions.lpi），其中的 ExecutableType
    会把 cetLibrary 覆盖回 cetProgram，最终生成的还是普通应用。 }
  Flags := Flags - [pfMainUnitHasCreateFormStatements,
    pfMainUnitHasTitleStatement, pfMainUnitHasScaledStatement,
    pfUseDefaultCompilerOptions];
  DefaultExt := '.pas';
  FAppName := 'OHOSApp1';
  FDisplayName := 'LCL Demo';
  { 包名默认沿用当前已配置值：签名 profile 与包名是绑定的，随手改成别的
    包名会导致安装时 verify signature failed。想改包名可以在这里改，
    但需要同时准备匹配的签名 profile。 }
  FBundleName := LoadToolConfig.BundleName;
  if FBundleName = '' then
    FBundleName := 'com.example.ohosapp';
end;

procedure TOHOSAppDescriptorBase.ForceLibraryOptions(AProject: TLazProject);
begin
  with AProject.LazCompilerOptions do
  begin
    ExecutableType := cetLibrary;
    TargetOS := 'ohos';
    TargetCPU := 'aarch64';
    TargetFilename := 'lclapp';
    UnitOutputDirectory := 'lib' + PathDelim + '$(TargetCPU)-$(TargetOS)';
    CustomOptions := '-dCD_OHOS';
    Win32GraphicApp := False;
    RelocatableUnit := True;  { -fPIC }
  end;
  AProject.Flags := AProject.Flags - [pfMainUnitHasCreateFormStatements,
    pfMainUnitHasTitleStatement, pfMainUnitHasScaledStatement,
    pfUseDefaultCompilerOptions];
end;

function TOHOSAppDescriptorBase.SanitizeName(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    if S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_'] then
      Result := Result + S[I];
  if Result = '' then
    Result := 'OHOSApp';
  if Result[1] in ['0'..'9'] then
    Result := 'App' + Result;
end;

function TOHOSAppDescriptorBase.DoInitDescriptor: TModalResult;
var
  S: string;
  C: TOHOSToolConfig;
begin
  Result := mrCancel;
  S := FAppName;
  if not InputQuery('OHOS 应用', '应用名称（字母/数字/下划线）：', S) then Exit;
  FAppName := SanitizeName(S);

  S := FBundleName;
  if not InputQuery('OHOS 应用', 'BundleName：', S) then Exit;
  if S = '' then
    S := 'com.example.' + LowerCase(FAppName);
  FBundleName := S;

  S := FDisplayName;
  if not InputQuery('OHOS 应用', '应用显示名称（安装后桌面显示，可中文）：', S) then Exit;
  S := Trim(S);
  if S = '' then S := 'LCL Demo';
  FDisplayName := S;

  OHOSNewProjectDisplayName := FDisplayName;
  C := LoadToolConfig;
  C.BundleName := FBundleName;
  SaveToolConfig(C);
  Result := mrOk;
end;

function TOHOSAppDescriptorBase.WithDemoUnits: Boolean;
begin
  Result := False;
end;

function LoadTemplateSource(const AName: string): string;
var
  SL: TStringList;
  Fn: string;
begin
  Result := '';
  Fn := TemplateRoot + '/' + AName;
  if not FileExistsUTF8(Fn) then Exit;
  SL := TStringList.Create;
  try
    SL.LoadFromFile(Fn);
    Result := SL.Text;
  finally
    SL.Free;
  end;
end;

procedure AddVirtualUnit(AProject: TLazProject; const AFilename: string);
var
  F: TLazProjectFile;
  S: string;
begin
  S := LoadTemplateSource('pascal/' + AFilename);
  if S = '' then Exit;
  F := AProject.CreateProjectFile(AFilename);
  F.IsPartOfProject := True;
  AProject.AddFile(F, False);
  F.SetSourceText(S, True);
end;

procedure WriteDiag(const S: string);
var
  SL: TStringList;
  Fn: string;
begin
  Fn := ExtractFilePath(ParamStr(0)) + 'ohoside-diag.log';
  SL := TStringList.Create;
  try
    if FileExistsUTF8(Fn) then
      SL.LoadFromFile(Fn);
    SL.Add(FormatDateTime('hh:nn:ss', Now) + ' ' + S);
    SL.SaveToFile(Fn);
  finally
    SL.Free;
  end;
end;

function TOHOSAppDescriptorBase.InitProject(AProject: TLazProject): TModalResult;
var
  MainFile: TLazProjectFile;
  S: string;
begin
  Result := inherited InitProject(AProject);
  if Result <> mrOk then Exit;

  WriteDiag('InitProject: kind=' + IntToStr(Ord(ProjectKind)) +
    ' template=' + MainTemplate +
    ' exists=' + BoolToStr(FileExistsUTF8(TemplateRoot + '/' + MainTemplate), True));
  S := LoadTemplateSource(MainTemplate);
  WriteDiag('LoadTemplateSource len=' + IntToStr(Length(S)));
  if S = '' then
  begin
    WriteDiag('FALLBACK to skeleton (would have been mrAbort)');
    { 绝不返回 mrAbort：否则 CreateProjectObject 会回退到内置 Program 描述符，
      生成截图里的 project1.lpr / program Project1。用骨架保证仍是 library 工程。 }
    S := FallbackLibrarySource;
  end;

  { 摘掉 IDE 自动插入主程序的标志：本工程是 library，不是普通 Application }
  ForceLibraryOptions(AProject);

  { 相对文件名 + 不设 ProjectInfoFile：工程保持虚拟，保存时才落盘 }
  MainFile := AProject.CreateProjectFile('lclapp.pas');
  MainFile.IsPartOfProject := True;
  AProject.AddFile(MainFile, False);
  AProject.MainFileID := 0;
  MainFile.SetSourceText(S, True);

  if WithDemoUnits then
  begin
    AddVirtualUnit(AProject, 'controlwall.pas');
    AddVirtualUnit(AProject, 'sqlite3min.pas');
  end;

  { 关键：这是共享库工程（liblclapp.so），不是普通 exe 应用。 }
  ForceLibraryOptions(AProject);
  AProject.AddPackageDependency('LCL');
  { 记录类型：保存落盘后 finalizer 只补对应的一组模板文件 }
  OHOSNewProjectKind := ProjectKind;
  Result := mrOk;
end;

function TOHOSAppDescriptorBase.CreateStartFiles(AProject: TLazProject): TModalResult;
begin
  { InitNewProject 的最后一步：此处再强制一次，防止前序的
    DoMergeDefaultProjectOptions / 默认工程选项把库类型覆盖回 cetProgram。 }
  ForceLibraryOptions(AProject);
  { 工程保持虚拟；HAP / scripts / README 由保存钩子在项目落盘后补齐 }
  Result := mrOk;
end;

{ ------------------------------------------------------------------ }
{ 空白工程：最小骨架                                                  }
{ ------------------------------------------------------------------ }

constructor TOHOSBlankDescriptor.Create;
begin
  inherited Create;
  Name := 'OHOSBlankApp';
end;

function TOHOSBlankDescriptor.GetLocalizedName: string;
begin
  Result := 'OHOS 应用（空白）';
end;

function TOHOSBlankDescriptor.GetLocalizedDescription: string;
begin
  Result := '最小可用的 OpenHarmony 工程：只包含 OHOS 必须的骨架。' + LineEnding +
    '空白 LCL 窗体、ArkTS/NAPI 桥接、HAP 工程与编译/打包/部署脚本，' +
    '不含任何示例代码，适合从零开始写自己的界面。' + LineEnding + LineEnding +
    '保存工程后会自动补齐 HAP 骨架；用「项目 → OHOS 助手」一键编译打包并启动。';
end;

function TOHOSBlankDescriptor.ProjectKind: TOHOSProjectKind;
begin
  Result := opkBlank;
end;

function TOHOSBlankDescriptor.MainTemplate: string;
begin
  Result := 'minimal/lclapp.pas';
end;

function TOHOSBlankDescriptor.WithDemoUnits: Boolean;
begin
  Result := False;
end;

{ ------------------------------------------------------------------ }
{ 完整示例工程                                                        }
{ ------------------------------------------------------------------ }

constructor TOHOSAppDescriptor.Create;
begin
  inherited Create;
  Name := 'OHOSApp';
end;

function TOHOSAppDescriptor.GetLocalizedName: string;
begin
  Result := 'OHOS 示例应用';
end;

function TOHOSAppDescriptor.GetLocalizedDescription: string;
begin
  Result := '完整的 OpenHarmony 参考示例：SQLite 增删改查（TDBGrid）、' +
    'LazReport 报表预览/设计、自定义标题栏窗口管理、虚拟树等。' + LineEnding +
    '适合先跑通全流程，再照着示例改自己的程序。' + LineEnding + LineEnding +
    '保存工程后会自动补齐 HAP 骨架；用「项目 → OHOS 助手」选择真机或虚拟机，' +
    '一键编译打包并启动。';
end;

function TOHOSAppDescriptor.ProjectKind: TOHOSProjectKind;
begin
  Result := opkDemo;
end;

function TOHOSAppDescriptor.MainTemplate: string;
begin
  Result := 'pascal/lclapp.pas';
end;

end.
