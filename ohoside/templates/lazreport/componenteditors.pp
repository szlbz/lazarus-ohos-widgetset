unit ComponentEditors;
{$mode objfpc}{$H+}
interface
uses Classes;
type
  TDesignerStub = class
  public
    procedure Modified; virtual;
  end;
  TComponentEditor = class
  protected
    Component: TComponent;
    Designer: TDesignerStub;
  public
    constructor Create(AComponent: TComponent; ADesigner: TObject); virtual;
    procedure ExecuteVerb(Index: Integer); virtual;
    function GetVerb(Index: Integer): string; virtual;
    function GetVerbCount: Integer; virtual;
  end;
procedure RegisterComponentEditor(AComponentClass: TClass; AEditorClass: TClass);
implementation
procedure TDesignerStub.Modified; begin end;
constructor TComponentEditor.Create(AComponent: TComponent; ADesigner: TObject);
begin inherited Create; end;
procedure TComponentEditor.ExecuteVerb(Index: Integer); begin end;
function TComponentEditor.GetVerb(Index: Integer): string; begin Result := ''; end;
function TComponentEditor.GetVerbCount: Integer; begin Result := 0; end;
procedure RegisterComponentEditor(AComponentClass: TClass; AEditorClass: TClass); begin end;
end.
