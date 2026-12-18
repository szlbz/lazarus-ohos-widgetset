unit ohosfinalizer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, ExtCtrls, Dialogs, LCLType,
  LazFileUtils, LazIDEIntf, ProjectIntf, ohosideutils;

type
  { 参照 lazarusWeb 的 TLWProjectFinalizer：
    新建向导不建目录、不写盘；HAP / scripts / config / README 这些 IDE 工程模型
    表达不了的文件，等工程保存落盘后再补齐。

    保存钩子本身绝不弹框、不写文件（坑：SaveProject 末尾还会再写一次 .lpi，
    在事务里补写会被冲掉，甚至把保存搞崩）。这里只启动定时器，连续两轮确认
    ".lpi 在盘 + 所有单元已落盘" 才动手。 }
  TOHOSProjectFinalizer = class
  private
    FTimer: TTimer;
    FStableChecks: Integer;
    FTries: Integer;
    FHandledFor: string;
    function IsOHOSProject(P: TLazProject): Boolean;
    procedure QueueEnsure;
    procedure EnsureOnTimer(Sender: TObject);
    function EnsureExtras: Boolean;
    function KindOf(const ADir: string): TOHOSProjectKind;
  public
    destructor Destroy; override;
    function FileSaved(Sender: TObject; aFile: TLazProjectFile;
      SaveStep: TSaveEditorFileStep; TargetFilename: string): TModalResult;
    function SavedAll(Sender: TObject): TModalResult;
  end;

var
  OHOSProjectFinalizer: TOHOSProjectFinalizer = nil;

implementation

destructor TOHOSProjectFinalizer.Destroy;
begin
  FreeAndNil(FTimer);
  inherited Destroy;
end;

function TOHOSProjectFinalizer.IsOHOSProject(P: TLazProject): Boolean;
var
  I: Integer;
begin
  Result := False;
  if P = nil then Exit;
  for I := 0 to P.FileCount - 1 do
    if CompareText(ExtractFileName(P.Files[I].Filename), 'lclapp.pas') = 0 then
      Exit(True);
end;

procedure TOHOSProjectFinalizer.QueueEnsure;
begin
  if FTimer = nil then
  begin
    FTimer := TTimer.Create(nil);
    FTimer.Interval := 500;
    FTimer.OnTimer := @EnsureOnTimer;
  end;
  if FTimer.Enabled then Exit;
  FStableChecks := 0;
  FTries := 0;
  FTimer.Enabled := True;
end;

procedure TOHOSProjectFinalizer.EnsureOnTimer(Sender: TObject);
var
  P: TLazProject;
  Finished: Boolean;
begin
  FTimer.Enabled := False;
  P := nil;
  if LazarusIDE <> nil then
    P := LazarusIDE.ActiveProject;
  { 注意：不能要求所有工程单元都已落盘。controlwall.pas / sqlite3min.pas
    是虚拟单元，IDE 保存 .lpi 后磁盘上仍没有它们，旧条件永远不成立。 }
  Finished := (P <> nil) and (not P.IsVirtual) and
    (P.ProjectInfoFile <> '') and FileExistsUTF8(P.ProjectInfoFile) and
    IsOHOSProject(P);
  if not Finished then
  begin
    FStableChecks := 0;
    Inc(FTries);
    if FTries < 20 then FTimer.Enabled := True;
    Exit;
  end;
  Inc(FStableChecks);
  if FStableChecks < 2 then
  begin
    FTimer.Enabled := True;
    Exit;
  end;
  FStableChecks := 0;
  try
    EnsureExtras;
  except
    { 补文件失败不影响已经保存成功的工程 }
  end;
end;

{ 工程类型：优先读 .ohos-kind（新建时写入）。没有标记的旧工程按内容判断：
  带 controlwall.pas 的是完整示例；否则用本次会话新建时的类型。 }
function TOHOSProjectFinalizer.KindOf(const ADir: string): TOHOSProjectKind;
begin
  if FileExistsUTF8(ADir + PathDelim + OHOSKindFileName) then
    Result := ReadProjectKind(ADir)
  else if FileExistsUTF8(ADir + PathDelim + 'controlwall.pas') then
    Result := opkDemo
  else
    Result := OHOSNewProjectKind;
end;

function TOHOSProjectFinalizer.EnsureExtras: Boolean;
var
  P: TLazProject;
  Dir: string;
  WasMissing: Boolean;
begin
  Result := True;
  P := LazarusIDE.ActiveProject;
  if (P = nil) or P.IsVirtual or (P.ProjectInfoFile = '') then Exit;
  if not IsOHOSProject(P) then Exit;
  Dir := ExcludeTrailingPathDelimiter(
    ExtractFilePath(ExpandFileNameUTF8(P.ProjectInfoFile)));
  if Dir = '' then Exit;
  { 同一工程只补一次；用户手工删除后再次保存不会自动恢复 }
  if FHandledFor = Dir then Exit;

  WasMissing := not FileExistsUTF8(
    Dir + PathDelim + 'scripts' + PathDelim + 'build-hap.sh');
  if not EnsureProjectExtras(Dir, KindOf(Dir)) then Exit;
  OHOSNewProjectDisplayName := '';
  FHandledFor := Dir;
  if WasMissing then
    MessageDlg('OHOS 应用', '工程已保存，HAP 骨架与构建脚本已生成在：' +
      LineEnding + Dir + LineEnding + LineEnding +
      '接下来可在「项目 → OHOS 助手」选择真机或虚拟机一键编译打包。',
      mtInformation, [mbOK], 0);
end;

function TOHOSProjectFinalizer.FileSaved(Sender: TObject;
  aFile: TLazProjectFile; SaveStep: TSaveEditorFileStep;
  TargetFilename: string): TModalResult;
begin
  Result := mrOk;
  if SaveStep <> sefsAfterWrite then Exit;
  if (aFile = nil) or (not aFile.IsPartOfProject) then Exit;
  QueueEnsure;
end;

function TOHOSProjectFinalizer.SavedAll(Sender: TObject): TModalResult;
begin
  Result := mrOk;
  QueueEnsure;
end;

end.
