unit ohosideutils;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Dialogs, Process, IniFiles,
  LazFileUtils, BuildIntf, macrointf, LazIDEIntf, ProjectIntf;

type
  { 新建工程的两种形态：
      opkBlank - 只带 OHOS 必须的骨架（HAP 工程 / 构建脚本 / 空白主单元），
                 保证最小可编译、可打包、可安装；
      opkDemo  - 完整参考示例（SQLite CRUD / 报表 / 窗口管理 / 虚拟树）。 }
  TOHOSProjectKind = (opkBlank, opkDemo);

const
  { 工程类型标记，放在工程根目录。缺失时按 opkDemo 处理，兼容旧工程。 }
  OHOSKindFileName = '.ohos-kind';

type
  { 助手的全局工具配置，保存在 IDE 可执行文件目录的 ohoside.ini }
  TOHOSToolConfig = record
    DevEcoDir: string;
    LazarusDir: string;
    FpcDir: string;
    FpcSrcDir: string;
    FpcUnitsDir: string;
    OhosNativeDir: string;
    { 可选：bash.exe 完整路径。留空则自动探测（Git for Windows 常见安装位置 + PATH） }
    BashPath: string;
    BundleName: string;
    HdcTarget: string;
    SignProfile: string;
    CertChain: string;
    KeyStore: string;
    KeyAlias: string;
    KeyPwd: string;
    KeyStorePwd: string;
  end;

var
  { 本次会话通过向导新建工程时由描述符设置。finalizer 落盘补文件时用它
    决定拷"必须项"还是"必须项 + 示例项"。 }
  OHOSNewProjectKind: TOHOSProjectKind = opkDemo;
  { 新建工程向导里用户填写的应用显示名称（安装后桌面图标下显示的文字），
    模板复制时替换 @APP_DISPLAY_NAME@；空串回退为 LCL Demo。 }
  OHOSNewProjectDisplayName: string = '';

function OHOSideConfigFile: string;
function LoadToolConfig: TOHOSToolConfig;
procedure SaveToolConfig(const C: TOHOSToolConfig);

function TemplateRoot: string;
function UnixPath(const S: string): string;
function WinPath(const S: string): string;
function ReplaceTokens(const S, AProjectDir, ABundle: string;
  const C: TOHOSToolConfig): string;
procedure CopyTemplateTree(const ASourceDir, ADestDir, AProjectDir,
  ABundle: string; const C: TOHOSToolConfig; AOnlyIfMissing: Boolean = False);
function ReadProjectKind(const AProjectDir: string): TOHOSProjectKind;
procedure WriteProjectKind(const AProjectDir: string; AKind: TOHOSProjectKind);
function EnsureProjectExtras(const AProjectDir: string;
  AKind: TOHOSProjectKind = opkDemo): Boolean;

function FindBash: string;
function RunShellScript(const AScript, AArgs: string; ALines: TStrings): Integer;
function CurrentOHOSProjectDir: string;
procedure WriteConfigSh(const AProjectDir: string; const C: TOHOSToolConfig;
  const ATarget: string);

implementation

function OHOSideConfigFile: string;
begin
  { 用户约定：配置文件放在 exe 目录 }
  Result := ExtractFilePath(ParamStr(0)) + 'ohoside.ini';
end;

function LoadToolConfig: TOHOSToolConfig;
var
  Ini: TIniFile;
begin
  Ini := TIniFile.Create(OHOSideConfigFile);
  try
    Result.DevEcoDir := Ini.ReadString('Paths', 'DevEcoDir',
      'C:\Program Files\Huawei\DevEco Studio');
    Result.LazarusDir := Ini.ReadString('Paths', 'LazarusDir',
      'C:\fpc\lazarus');
    Result.FpcDir := Ini.ReadString('Paths', 'FpcDir',
      'C:\fpc\fpc\bin\x86_64-win64');
    Result.FpcSrcDir := Ini.ReadString('Paths', 'FpcSrcDir',
      'C:\fpc\fpcsrc');
    Result.FpcUnitsDir := Ini.ReadString('Paths', 'FpcUnitsDir',
      'C:\fpc\fpc\units');
    Result.OhosNativeDir := Ini.ReadString('Paths', 'OhosNativeDir',
      'C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\native');
    Result.BashPath := Ini.ReadString('Paths', 'BashPath', '');
    Result.BundleName := Ini.ReadString('Project', 'BundleName', '');
    Result.HdcTarget := Ini.ReadString('Device', 'HdcTarget', '');
    Result.SignProfile := Ini.ReadString('Sign', 'Profile', '');
    Result.CertChain := Ini.ReadString('Sign', 'CertChain', '');
    Result.KeyStore := Ini.ReadString('Sign', 'KeyStore', '');
    Result.KeyAlias := Ini.ReadString('Sign', 'KeyAlias',
      'openharmony application release');
    Result.KeyPwd := Ini.ReadString('Sign', 'KeyPwd', '');
    Result.KeyStorePwd := Ini.ReadString('Sign', 'KeyStorePwd', '');
  finally
    Ini.Free;
  end;
end;

procedure SaveToolConfig(const C: TOHOSToolConfig);
var
  Ini: TIniFile;
begin
  Ini := TIniFile.Create(OHOSideConfigFile);
  try
    Ini.WriteString('Paths', 'DevEcoDir', C.DevEcoDir);
    Ini.WriteString('Paths', 'LazarusDir', C.LazarusDir);
    Ini.WriteString('Paths', 'FpcDir', C.FpcDir);
    Ini.WriteString('Paths', 'FpcSrcDir', C.FpcSrcDir);
    Ini.WriteString('Paths', 'FpcUnitsDir', C.FpcUnitsDir);
    Ini.WriteString('Paths', 'OhosNativeDir', C.OhosNativeDir);
    Ini.WriteString('Paths', 'BashPath', C.BashPath);
    Ini.WriteString('Project', 'BundleName', C.BundleName);
    Ini.WriteString('Device', 'HdcTarget', C.HdcTarget);
    Ini.WriteString('Sign', 'Profile', C.SignProfile);
    Ini.WriteString('Sign', 'CertChain', C.CertChain);
    Ini.WriteString('Sign', 'KeyStore', C.KeyStore);
    Ini.WriteString('Sign', 'KeyAlias', C.KeyAlias);
    Ini.WriteString('Sign', 'KeyPwd', C.KeyPwd);
    Ini.WriteString('Sign', 'KeyStorePwd', C.KeyStorePwd);
  finally
    Ini.Free;
  end;
end;

function TemplateRoot: string;
var
  Ini: TIniFile;
  S: string;

  function Existing(const D: string): Boolean;
  begin
    Result := (D <> '') and DirectoryExists(D);
  end;

begin
  Result := '';
  { 1) 显式配置：ohoside.ini 的 Paths/TemplateDir 优先级最高 }
  Ini := TIniFile.Create(OHOSideConfigFile);
  try
    S := Ini.ReadString('Paths', 'TemplateDir', '');
  finally
    Ini.Free;
  end;
  if Existing(S) then
    Exit(S);

  { 2) 默认模板目录跟随 C:\fpc 下的包目录。
      用 lpk 自身路径推导：本单元编译产物在 <pkg>/lib/...，源文件在 <pkg>/。
      这里直接用固定的包目录（用户明确指定的位置），避免依赖 IDE 宏展开和
      ParamStr(0)（后者在部分启动方式下不是 IDE exe 路径）。 }
  S := 'C:/fpc/ccr/ohoside/templates';
  if Existing(S) then
    Exit(S);
end;

function UnixPath(const S: string): string;
begin
  Result := StringReplace(S, '\', '/', [rfReplaceAll]);
  if (Length(Result) > 2) and (Result[2] = ':') then
    Result := '/' + LowerCase(Result[1]) + Copy(Result, 3, MaxInt);
end;

function WinPath(const S: string): string;
begin
  Result := StringReplace(S, '\', '/', [rfReplaceAll]);
  if (Length(Result) > 3) and (Result[1] = '/') and (Result[3] = ':') then
    Result := UpperCase(Result[2]) + ':' + Copy(Result, 4, MaxInt);
end;

function ReplaceTokens(const S, AProjectDir, ABundle: string;
  const C: TOHOSToolConfig): string;

  procedure Rep(const AToken, AValue: string);
  begin
    Result := StringReplace(Result, AToken, AValue, [rfReplaceAll]);
  end;

  function JsonEscape(const S: string): string;
  begin
    Result := StringReplace(S, '\', '\\', [rfReplaceAll]);
    Result := StringReplace(Result, '"', '\"', [rfReplaceAll]);
  end;

var
  Hdc, AppTitle: string;
begin
  Result := S;
  Hdc := WinPath(C.DevEcoDir) + '/sdk/default/openharmony/toolchains/hdc.exe';
  AppTitle := Trim(OHOSNewProjectDisplayName);
  if AppTitle = '' then AppTitle := 'LCL Demo';
  Rep('@APP_DISPLAY_NAME@', JsonEscape(AppTitle));
  Rep('@BUNDLE_NAME@', ABundle);
  Rep('@PROJECTDIR_UNIX@', UnixPath(AProjectDir));
  Rep('@PROJECTDIR_WIN@', WinPath(AProjectDir));
  Rep('@LAZARUSDIR_UNIX@', UnixPath(C.LazarusDir));
  Rep('@LAZARUSDIR_WIN@', WinPath(C.LazarusDir));
  Rep('@FPCDIR_WIN@', WinPath(C.FpcDir));
  Rep('@FPCOSRCDIR_UNIX@', UnixPath(C.FpcSrcDir));
  Rep('@FPCOSRCDIR_WIN@', WinPath(C.FpcSrcDir));
  Rep('@FPCUNITSDIR_UNIX@', UnixPath(C.FpcUnitsDir));
  Rep('@FPCUNITSDIR_WIN@', WinPath(C.FpcUnitsDir));
  Rep('@OHOSNATIVEDIR_WIN@', WinPath(C.OhosNativeDir));
  Rep('@DEVECODIR_UNIX@', UnixPath(C.DevEcoDir));
  Rep('@DEVECODIR_WIN@', WinPath(C.DevEcoDir));
  Rep('@HDC_EXE@', Hdc);
  Rep('@HDC_TARGET@', C.HdcTarget);
  Rep('@SIGN_PROFILE@', WinPath(C.SignProfile));
  Rep('@CERT_CHAIN@', WinPath(C.CertChain));
  Rep('@KEYSTORE@', WinPath(C.KeyStore));
  Rep('@KEY_ALIAS@', C.KeyAlias);
  Rep('@KEY_PWD@', C.KeyPwd);
  Rep('@KEYSTORE_PWD@', C.KeyStorePwd);
end;

function IsTextTemplate(const AFileName: string): Boolean;
var
  E: string;
begin
  E := LowerCase(ExtractFileExt(AFileName));
  Result := (E = '.pas') or (E = '.pp') or (E = '.lpr') or (E = '.inc') or
    (E = '.sh') or (E = '.py') or (E = '.md') or (E = '.txt') or
    (E = '.ini') or (E = '.json') or (E = '.json5') or (E = '.ts') or
    (E = '.ets') or (E = '.bat') or (E = '.xml');
end;

procedure CopyOneFile(const ASrc, ADst, AProjectDir, ABundle: string;
  const C: TOHOSToolConfig);
var
  SL: TStringList;
  InStream, OutStream: TStream;
begin
  if IsTextTemplate(ASrc) then
  begin
    SL := TStringList.Create;
    try
      SL.LoadFromFile(ASrc);
      SL.Text := ReplaceTokens(SL.Text, AProjectDir, ABundle, C);
      SL.SaveToFile(ADst);
    finally
      SL.Free;
    end;
  end
  else
  begin
    InStream := TFileStream.Create(ASrc, fmOpenRead);
    try
      OutStream := TFileStream.Create(ADst, fmCreate);
      try
        OutStream.CopyFrom(InStream, InStream.Size);
      finally
        OutStream.Free;
      end;
    finally
      InStream.Free;
    end;
  end;
end;

procedure CopyTemplateTree(const ASourceDir, ADestDir, AProjectDir,
  ABundle: string; const C: TOHOSToolConfig; AOnlyIfMissing: Boolean = False);
var
  SR: TSearchRec;
  Src, Dst: string;
begin
  ForceDirectories(ADestDir);
  if FindFirst(ASourceDir + PathDelim + '*', faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Name = '.') or (SR.Name = '..') then Continue;
      Src := ASourceDir + PathDelim + SR.Name;
      Dst := ADestDir + PathDelim + SR.Name;
      if AOnlyIfMissing and FileExistsUTF8(Dst) then Continue;
      if (SR.Attr and faDirectory) <> 0 then
        CopyTemplateTree(Src, Dst, AProjectDir, ABundle, C, AOnlyIfMissing)
      else
        CopyOneFile(Src, Dst, AProjectDir, ABundle, C);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

{ 拷一个模板项（文件或目录）到工程里。AOnlyIfMissing 时只补缺失，
  不覆盖用户改过的内容。 }
procedure CopyTemplateItem(const ASrc, ADst, AProjectDir, ABundle: string;
  const C: TOHOSToolConfig; AOnlyIfMissing: Boolean);
begin
  if DirectoryExistsUTF8(ASrc) then
    CopyTemplateTree(ASrc, ADst, AProjectDir, ABundle, C, AOnlyIfMissing)
  else if FileExistsUTF8(ASrc) then
  begin
    if AOnlyIfMissing and FileExistsUTF8(ADst) then Exit;
    ForceDirectories(ExtractFileDir(ADst));
    CopyOneFile(ASrc, ADst, AProjectDir, ABundle, C);
  end;
end;

function ProjectKindFileName(const AProjectDir: string): string;
begin
  Result := ExcludeTrailingPathDelimiter(AProjectDir) + PathDelim + OHOSKindFileName;
end;

function ReadProjectKind(const AProjectDir: string): TOHOSProjectKind;
var
  SL: TStringList;
  S: string;
begin
  { 缺省按完整示例处理：旧版本生成的工程都带 controlwall.pas / lazreport，
    读不到标记时不能把它们当成空白工程。 }
  Result := opkDemo;
  if not FileExistsUTF8(ProjectKindFileName(AProjectDir)) then Exit;
  SL := TStringList.Create;
  try
    SL.LoadFromFile(ProjectKindFileName(AProjectDir));
    S := Trim(SL.Text);
  finally
    SL.Free;
  end;
  if SameText(S, 'blank') then
    Result := opkBlank;
end;

procedure WriteProjectKind(const AProjectDir: string; AKind: TOHOSProjectKind);
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    if AKind = opkBlank then
      SL.Text := 'blank' + LineEnding
    else
      SL.Text := 'demo' + LineEnding;
    SL.SaveToFile(ProjectKindFileName(AProjectDir));
  finally
    SL.Free;
  end;
end;

function EnsureProjectExtras(const AProjectDir: string;
  AKind: TOHOSProjectKind): Boolean;
var
  D, T: string;
  C: TOHOSToolConfig;

  procedure Add(const ARelPath: string);
  begin
    CopyTemplateItem(T + '/' + ARelPath, D + PathDelim +
      StringReplace(ARelPath, '/', PathDelim, [rfReplaceAll]), D, C.BundleName, C, True);
  end;

begin
  Result := False;
  D := ExcludeTrailingPathDelimiter(AProjectDir);
  if (D = '') or (not DirectoryExists(D)) then Exit;
  { 只给真正的 OHOS 库工程补文件：主单元必须是 lclapp.pas }
  if not FileExistsUTF8(D + PathDelim + 'lclapp.pas') then Exit;

  C := LoadToolConfig;
  T := TemplateRoot;

  { ---- 必须项：两种工程都要，缺一项就不能编译/打包/安装 ---- }
  Add('hap');
  Add('scripts');
  Add('fix-rodata-arm64.sh');
  Add('fix-rodata-x64.sh');
  Add('clear-textrel.py');
  Add('ohosnullprinter.pas');

  { ---- 示例项：只有完整示例工程需要 ---- }
  if AKind = opkDemo then
  begin
    Add('lazreport');
    Add('sqlite-build');
    Add('vtfix');
    Add('pascal/controlwall.pas');
    Add('pascal/sqlite3min.pas');
  end;

  WriteConfigSh(D, C, 'device');
  { 标记文件只在缺失时写：用户可以手工改工程类型后不被覆盖 }
  if not FileExistsUTF8(ProjectKindFileName(D)) then
    WriteProjectKind(D, AKind);

  Result := FileExistsUTF8(D + PathDelim + 'scripts' + PathDelim + 'build-hap.sh');
end;

{ 候选必须真的能启动，并且 PATH 里能找到脚本用到的 coreutils。
  两类无效候选：一是几十 KB 的启动壳（内部 exec ..\usr\bin\bash.exe）；
  二是直接启动的 usr\bin\bash.exe——它不设置 MSYSTEM/PATH，构建脚本里的
  dirname、grep、sed 全部 command not found。标准安装的 bin\bash.exe
  是包装器，会建好 /usr/bin 搜索路径，所以只认 coreutils 齐全的候选。 }
function BashWorks(const AExe: string): Boolean;
var
  P: TProcess;
begin
  Result := False;
  if (AExe = '') or (not FileExistsUTF8(AExe)) then Exit;
  P := TProcess.Create(nil);
  try
    P.Executable := AExe;
    P.Parameters.Add('-c');
    P.Parameters.Add('command -v dirname >/dev/null 2>&1 && ' +
      'command -v grep >/dev/null 2>&1 && ' +
      'command -v sed >/dev/null 2>&1 && exit 0');
    P.Options := [poNoConsole, poWaitOnExit];
    try
      P.Execute;
      Result := P.ExitCode = 0;
    except
      Result := False;
    end;
  finally
    P.Free;
  end;
end;

{ 在给定 Git 根目录（或 bin/usr\bin 目录）下找一个可用的 bash.exe。
  bin\bash.exe 是包装器（设置 MSYSTEM 与 /usr/bin 搜索路径），必须优先；
  直接调 usr\bin\bash.exe 会因 PATH 里没有 Git 的 coreutils 而失败。 }
function BashInDir(const ADir: string): string;
var
  Root: string;
begin
  Result := '';
  if ADir = '' then Exit;
  Root := IncludeTrailingPathDelimiter(ADir);
  if FileExistsUTF8(Root + 'bin' + PathDelim + 'bash.exe') and
     BashWorks(Root + 'bin' + PathDelim + 'bash.exe') then
    Exit(Root + 'bin' + PathDelim + 'bash.exe');
  if FileExistsUTF8(Root + 'usr' + PathDelim + 'bin' + PathDelim + 'bash.exe') and
     BashWorks(Root + 'usr' + PathDelim + 'bin' + PathDelim + 'bash.exe') then
    Exit(Root + 'usr' + PathDelim + 'bin' + PathDelim + 'bash.exe');
  if FileExistsUTF8(Root + 'bash.exe') and BashWorks(Root + 'bash.exe') then
    Exit(Root + 'bash.exe');
end;

{ 依次在常见安装位置和 PATH 里查找 Git Bash。
  之前只认 ProgramFiles\Git，机器上没有该目录时回退成裸 'bash.exe'，
  TProcess 找不到程序就抛 EProcess，在 IDE 里表现为
  “Failed to execute : 2.” 的异常对话框。 }
function FindBash: string;
var
  C: TOHOSToolConfig;
  Item, Parent: string;
  SL: TStringList;
  I: Integer;
begin
  { 手工配置优先：ohoside.ini 的 [Paths] BashPath }
  C := LoadToolConfig;
  if BashWorks(C.BashPath) then
    Exit(C.BashPath);

  Result := BashInDir(GetEnvironmentVariable('ProgramFiles') + PathDelim + 'Git');
  if Result <> '' then Exit;
  Result := BashInDir(GetEnvironmentVariable('ProgramFiles(x86)') + PathDelim + 'Git');
  if Result <> '' then Exit;
  Result := BashInDir(GetEnvironmentVariable('ProgramW6432') + PathDelim + 'Git');
  if Result <> '' then Exit;
  Result := BashInDir(GetEnvironmentVariable('LOCALAPPDATA') + PathDelim +
    'Programs' + PathDelim + 'Git');
  if Result <> '' then Exit;
  Result := BashInDir('C:' + PathDelim + 'Git');
  if Result <> '' then Exit;
  Result := BashInDir('D:' + PathDelim + 'Git');
  if Result <> '' then Exit;

  { 便携版 Git 通常把 <root>\cmd 或 <root>\usr\bin 放进 PATH }
  SL := TStringList.Create;
  try
    SL.Delimiter := ';';
    SL.StrictDelimiter := True;
    SL.DelimitedText := GetEnvironmentVariable('PATH');
    for I := 0 to SL.Count - 1 do
    begin
      Item := Trim(SL[I]);
      if Item = '' then Continue;
      Item := ExcludeTrailingPathDelimiter(Item);
      Result := BashInDir(Item);
      if Result <> '' then Exit;
      Parent := ExtractFileDir(Item);
      if SameText(ExtractFileName(Item), 'cmd') or
         SameText(ExtractFileName(Item), 'bin') then
      begin
        Result := BashInDir(Parent);
        if Result <> '' then Exit;
      end;
      if SameText(ExtractFileName(Parent), 'usr') then
      begin
        Result := BashInDir(ExtractFileDir(Parent));
        if Result <> '' then Exit;
      end;
    end;
  finally
    SL.Free;
  end;
  { 找不到就返回空串，由 RunShellScript 输出可读提示 }
  Result := '';
end;

function ShellQuote(const S: string): string;
begin
  Result := '"' + StringReplace(S, '"', '\"', [rfReplaceAll]) + '"';
end;

function RunShellScript(const AScript, AArgs: string; ALines: TStrings): Integer;
var
  P: TProcess;
  N: LongInt;
  Buf: array[0..4095] of Byte;
  S: string;
  I: Integer;
begin
  P := TProcess.Create(nil);
  try
    P.Executable := FindBash;
    if P.Executable = '' then
    begin
      ALines.Add('未找到可用的 bash：Git Bash 无法启动。');
      ALines.Add('请安装 Git for Windows（默认 C:\Program Files\Git），');
      ALines.Add('或在「配置工具路径」里指定可用的 bash.exe 完整路径。');
      Exit(127);
    end;
    ALines.Add('bash：' + P.Executable);
    P.Parameters.Clear;
    P.Parameters.Add('-c');
    if AArgs <> '' then
      P.Parameters.Add(ShellQuote(UnixPath(AScript)) + ' ' + AArgs)
    else
      P.Parameters.Add(ShellQuote(UnixPath(AScript)));
    P.Options := [poUsePipes, poStderrToOutput, poNoConsole];
    try
      P.Execute;
    except
      on E: Exception do
      begin
        { 不把异常抛给 IDE，否则会弹出标题为主窗口标题的错误框 }
        ALines.Add('无法启动 bash：' + E.Message);
        ALines.Add('请安装 Git for Windows（默认 C:\Program Files\Git），');
        ALines.Add('或把 bash.exe 所在目录加入 PATH 后重试。');
        Exit(127);
      end;
    end;
    repeat
      N := P.Output.NumBytesAvailable;
      while N > 0 do
      begin
        if N > SizeOf(Buf) then N := SizeOf(Buf);
        I := P.Output.Read(Buf, N);
        if I <= 0 then Break;
        SetLength(S, I);
        Move(Buf[0], S[1], I);
        ALines.Add(StringReplace(S, #13#10, #10, [rfReplaceAll]));
        N := P.Output.NumBytesAvailable;
      end;
      Application.ProcessMessages;
      if not P.Running then Break;
      Sleep(10);
    until False;
    P.WaitOnExit;
    Result := P.ExitCode;
  finally
    P.Free;
  end;
end;

function CurrentOHOSProjectDir: string;
var
  P: TLazProject;
begin
  Result := '';
  if (LazarusIDE = nil) or (LazarusIDE.ActiveProject = nil) then Exit;
  P := LazarusIDE.ActiveProject;
  if P.ProjectInfoFile <> '' then
    Result := ExtractFilePath(P.ProjectInfoFile)
  else if P.MainFile <> nil then
    Result := ExtractFilePath(P.MainFile.Filename);
  Result := ExcludeTrailingPathDelimiter(Result);
end;

procedure WriteConfigSh(const AProjectDir: string; const C: TOHOSToolConfig;
  const ATarget: string);
var
  T: string;
  Fn: string;
begin
  T := ReplaceTokens(
    '# generated by Lazarus OHOS IDE helper' + LineEnding +
    'DEVECO_DIR=''@DEVECODIR_WIN@''' + LineEnding +
    'DEVECO_DIR_UNIX=''@DEVECODIR_UNIX@''' + LineEnding +
    'LAZARUS_DIR=''@LAZARUSDIR_WIN@''' + LineEnding +
    'LAZARUS_DIR_UNIX=''@LAZARUSDIR_UNIX@''' + LineEnding +
    'FPC_DIR=''@FPCDIR_WIN@''' + LineEnding +
    'FPC_SRC_DIR=''@FPCOSRCDIR_WIN@''' + LineEnding +
    'FPC_SRC_DIR_UNIX=''@FPCOSRCDIR_UNIX@''' + LineEnding +
    'FPC_UNITS_DIR=''@FPCUNITSDIR_WIN@''' + LineEnding +
    'FPC_UNITS_DIR_UNIX=''@FPCUNITSDIR_UNIX@''' + LineEnding +
    'OHOS_NATIVE_DIR=''@OHOSNATIVEDIR_WIN@''' + LineEnding +
    'HDC=''@HDC_EXE@''' + LineEnding +
    'HDC_TARGET=''@HDC_TARGET@''' + LineEnding +
    'BUNDLE_NAME=''@BUNDLE_NAME@''' + LineEnding +
    'PROJECT_DIR=''@PROJECTDIR_WIN@''' + LineEnding +
    'PROJECT_DIR_UNIX=''@PROJECTDIR_UNIX@''' + LineEnding +
    'SIGN_PROFILE=''@SIGN_PROFILE@''' + LineEnding +
    'CERT_CHAIN=''@CERT_CHAIN@''' + LineEnding +
    'KEYSTORE=''@KEYSTORE@''' + LineEnding +
    'KEY_ALIAS=''@KEY_ALIAS@''' + LineEnding +
    'KEY_PWD=''@KEY_PWD@''' + LineEnding +
    'KEYSTORE_PWD=''@KEYSTORE_PWD@''' + LineEnding,
    AProjectDir, C.BundleName, C);
  Fn := AProjectDir + PathDelim + 'scripts' + PathDelim + 'config.sh';
  with TStringList.Create do
  try
    Text := T;
    SaveToFile(Fn);
  finally
    Free;
  end;
end;

end.
