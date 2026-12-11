unit SynEdit;
{$mode objfpc}{$H+}
interface
uses Classes, StdCtrls;
type
  TSynEdit = class(TEdit)
  private
    FLines: TStringList;
    FCaretX, FCaretY: Integer;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    property Lines: TStringList read FLines;
    property CaretX: Integer read FCaretX write FCaretX;
    property CaretY: Integer read FCaretY write FCaretY;
  end;
implementation
constructor TSynEdit.Create(AOwner: TComponent);
begin inherited Create(AOwner); FLines := TStringList.Create; FCaretX := 1; FCaretY := 1; end;
destructor TSynEdit.Destroy;
begin FLines.Free; inherited Destroy; end;
end.
