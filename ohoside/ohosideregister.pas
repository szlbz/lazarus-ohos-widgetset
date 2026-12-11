unit ohosideregister;

{$mode objfpc}{$H+}

interface

procedure Register;

implementation

uses
  Classes, SysUtils, ProjectIntf, MenuIntf, LazIDEIntf,
  ohosproject, ohoshelperform, ohosfinalizer;

type
  { RegisterIDEMenuCommand 的回调是 TNotifyEvent（method 指针）：
    与 lazarusWeb 的 lwdsgntplgen 一样，用一个单例对象承接菜单点击。 }
  TOHOSMenuHandler = class
  public
    procedure ExecHelper(Sender: TObject);
  end;

var
  OHOSMenuHandler: TOHOSMenuHandler = nil;

procedure TOHOSMenuHandler.ExecHelper(Sender: TObject);
begin
  ShowOHOSHelper;
end;

procedure Register;
begin
  { File → New → Project → Project 下的两个入口 }
  ProjectDescriptorOHOSBlank := TOHOSBlankDescriptor.Create;
  RegisterProjectDescriptor(ProjectDescriptorOHOSBlank);
  ProjectDescriptorOHOSApp := TOHOSAppDescriptor.Create;
  RegisterProjectDescriptor(ProjectDescriptorOHOSApp);

  { 保存钩子：工程落盘后再补 HAP / scripts / config }
  OHOSProjectFinalizer := TOHOSProjectFinalizer.Create;
  LazarusIDE.AddHandlerOnSaveEditorFile(@OHOSProjectFinalizer.FileSaved);
  LazarusIDE.AddHandlerOnSavedAll(@OHOSProjectFinalizer.SavedAll);

  { Project → OHOS 助手 }
  OHOSMenuHandler := TOHOSMenuHandler.Create;
  RegisterIDEMenuCommand('IDEMainMenu/Project', 'OHOSHelper',
    'OHOS 助手...', @OHOSMenuHandler.ExecHelper);
end;

end.
