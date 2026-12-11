program ohostool;

{$mode objfpc}{$H+}

{ FPC 的 OHOS 交叉编译用 -XP 前缀查找工具，名称为
  aarch64-ohos-clang.exe / aarch64-ohos-ld.exe / x86_64-ohos-ld.exe。
  DevEco 自带 SDK 的 native/llvm/bin 里对应文件叫 clang.exe 与 ld.lld.exe。
  本程序只是轻量转发：按自身文件名选择 SDK 中的真实工具，原样传递参数。
  真实工具路径由构建脚本通过 OHOS_NATIVE_DIR 环境变量给出，
  因此不复制 SDK 二进制，也不修改 DevEco 安装目录。 }

uses
  SysUtils, Process;

var
  P: TProcess;
  NativeDir, ToolName, Arg: string;
  I, Code: Integer;
begin
  NativeDir := GetEnvironmentVariable('OHOS_NATIVE_DIR');
  if NativeDir = '' then
  begin
    WriteLn(StdErr, 'ohostool: OHOS_NATIVE_DIR is not set');
    Halt(127);
  end;
  if Pos('clang', LowerCase(ExtractFileName(ParamStr(0)))) > 0 then
    ToolName := 'clang.exe'
  else
    ToolName := 'ld.lld.exe';
  if not FileExists(NativeDir + '\llvm\bin\' + ToolName) then
  begin
    WriteLn(StdErr, 'ohostool: not found: ' + NativeDir + '\llvm\bin\' + ToolName);
    Halt(127);
  end;

  P := TProcess.Create(nil);
  try
    P.Options := [poWaitOnExit];
    P.Executable := NativeDir + '\llvm\bin\' + ToolName;
    for I := 1 to ParamCount do
    begin
      Arg := ParamStr(I);
      if Pos(' ', Arg) > 0 then
        Arg := '"' + Arg + '"';
      P.Parameters.Add(Arg);
    end;
    P.Execute;
    Code := P.ExitStatus;
  finally
    P.Free;
  end;
  Halt(Code);
end.
