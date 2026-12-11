unit ObjectInspector;
{$mode objfpc}{$H+}
interface
uses Classes;
type
  TObjectInspector = class
  public
    constructor Create(AOwner: TComponent);
  end;
var
  DefaultItemHeight: Integer = 0;
implementation
constructor TObjectInspector.Create(AOwner: TComponent);
begin inherited Create; end;
end.
