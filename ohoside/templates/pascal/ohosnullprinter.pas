{ ohosnullprinter.pas - 给 LCL 的全局 Printer 装一个最小实例。

  OpenHarmony 上没有打印子系统，lcl/printers.pas 里
      var Printer: TPrinter = nil;
  只有 printers4lazarus 之类的实现单元才会给它赋值，而 OHOS 端口没有这样的单元。

  问题在于 LazReport 假定 Printer 一定可用，多处直接写
      Printer.Printers.Count / Printer.PrinterIndex / prn.Printer.PaperSize ...
  nil 解引用即 SIGSEGV（SEGV_MAPERR @0x30），表现为应用启动或点「报表预览」时闪退。

  TPrinter 的默认实现已经足够安全：GetPrinters / GetFonts 会懒建空 TStringList，
  DoEnumPrinters 是空操作，所以拿到的打印机列表为空；LazReport 见到空列表会走
  UseVirtualPrinter 分支，预览与设计正常，只是不真打印。

  唯一要修正的是 DPI：默认 GetXDPI/GetYDPI 返回 1，会让 LazReport 换算纸张尺寸时
  得到荒谬值，这里给 300（A4 @300dpi 是常见默认）。
}
unit ohosnullprinter;

{$mode objfpc}{$H+}

interface

implementation

uses
  SysUtils, Printers;

type
  { 不做任何枚举，继承 TPrinter 的默认行为即可 }
  TNullPrinter = class(TPrinter)
  protected
    function GetXDPI: Integer; override;
    function GetYDPI: Integer; override;
  end;

function TNullPrinter.GetXDPI: Integer;
begin
  Result := 300;
end;

function TNullPrinter.GetYDPI: Integer;
begin
  Result := 300;
end;

initialization
  { 若某个打印实现已经接管（例如将来 OHOS 提供了真打印机），不要覆盖它 }
  if not Assigned(Printer) then
    Printer := TNullPrinter.Create;

finalization
  if Assigned(Printer) then
    FreeAndNil(Printer);

end.
