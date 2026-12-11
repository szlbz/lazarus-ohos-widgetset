{ OHOS 精简打印单元：本后端没有打印子系统，报表预览/设计不需要真打印。
  这里提供 QF_Lazreport 用到的最小 API，避免拖入 CUPS/Cairo/Pango 依赖链。 }
unit Printers;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics;

type
  TPrinterOrientation = (poPortrait, poLandscape);

  TPrinterCanvas = class(TCanvas)
  private
    FXDPI, FYDPI: Integer;
  public
    property XDPI: Integer read FXDPI write FXDPI;
    property YDPI: Integer read FYDPI write FYDPI;
  end;

  TPaperRect = record
    PhysicalRect: TRect;
    WorkRect: TRect;
  end;

  TPaperSize = class
  private
    FSupported: TStringList;
    FPaperName: string;
    FWidth, FHeight: Integer;
    FPaperRect: TPaperRect;
  public
    constructor Create;
    destructor Destroy; override;
    function PaperRectOfName(const AName: string): TPaperRect;
    property SupportedPapers: TStringList read FSupported;
    property PaperRectOf[const AName: string]: TPaperRect read PaperRectOfName;
    property PaperName: string read FPaperName write FPaperName;
    property PaperRect: TPaperRect read FPaperRect write FPaperRect;
    property DefaultPaperName: string read FPaperName;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
  end;

  TPrinter = class
  private
    FPrinters: TStringList;
    FCanvas: TCanvas;
    FPrinting: Boolean;
    FTitle: string;
    FIndex: Integer;
    FXDPI: Integer;
    FPaperSize: TPaperSize;
    FOrientation: TPrinterOrientation;
  public
    constructor Create;
    destructor Destroy; override;
    procedure BeginDoc;
    procedure EndDoc;
    procedure NewPage;
    procedure Abort;
    property Printers: TStringList read FPrinters;
    property Canvas: TCanvas read FCanvas;
    property Printing: Boolean read FPrinting;
    property PrinterIndex: Integer read FIndex write FIndex;
    property PrinterName: string read FTitle;
    property Title: string read FTitle write FTitle;
    property Caption: string read FTitle write FTitle;
    property PaperSize: TPaperSize read FPaperSize;
    property Orientation: TPrinterOrientation read FOrientation write FOrientation;
    property XDPI: Integer read FXDPI;
    property YDPI: Integer read FXDPI;
  end;

function Printer: TPrinter;

implementation

constructor TPaperSize.Create;
begin
  inherited Create;
  FSupported := TStringList.Create;
  FPaperName := 'A4';
  FWidth := 2100;
  FHeight := 2970;
  FPaperRect.PhysicalRect := Rect(0, 0, 2100, 2970);
  FPaperRect.WorkRect := Rect(0, 0, 2100, 2970);
  FSupported.Add('A4');
  FSupported.Add('Letter');
end;

destructor TPaperSize.Destroy;
begin
  FSupported.Free;
  inherited Destroy;
end;

function TPaperSize.PaperRectOfName(const AName: string): TPaperRect;
begin
  Result.PhysicalRect := Rect(0, 0, 2100, 2970);
  Result.WorkRect := Rect(0, 0, 2100, 2970);
end;

constructor TPrinter.Create;
begin
  inherited Create;
  FPrinters := TStringList.Create;
  FCanvas := TCanvas.Create;
  FXDPI := 96;
  FPaperSize := TPaperSize.Create;
end;

destructor TPrinter.Destroy;
begin
  FPaperSize.Free;
  FCanvas.Free;
  FPrinters.Free;
  inherited Destroy;
end;

procedure TPrinter.BeginDoc;
begin
  FPrinting := True;
end;

procedure TPrinter.EndDoc;
begin
  FPrinting := False;
end;

procedure TPrinter.NewPage;
begin
end;

procedure TPrinter.Abort;
begin
  FPrinting := False;
end;

var
  GPrinter: TPrinter = nil;

function Printer: TPrinter;
begin
  if GPrinter = nil then GPrinter := TPrinter.Create;
  Result := GPrinter;
end;

finalization
  GPrinter.Free;

end.
