{ OHOS 精简打印对话框单元：无系统打印 UI，提供可编译的空壳。 }
unit PrintersDlgs;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Dialogs;

type
  TPrintDialog = class(TCommonDialog)
  private
    FCopies: Integer;
    FFromPage, FToPage: Integer;
    FPrintToFile: Boolean;
  published
    property Copies: Integer read FCopies write FCopies default 1;
    property FromPage: Integer read FFromPage write FFromPage default 0;
    property ToPage: Integer read FToPage write FToPage default 0;
    property PrintToFile: Boolean read FPrintToFile write FPrintToFile default False;
  end;

  TPrinterSetupDialog = class(TCommonDialog);

implementation

end.
