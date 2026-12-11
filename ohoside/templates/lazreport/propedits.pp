{ OHOS 精简属性编辑器单元：报表设计器会注册属性编辑器，但 OHOS 后端没有
  Lazarus IDE 对象检查器。这里只提供编译所需的类型与注册入口。 }
unit PropEdits;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, TypInfo, Controls, ExtCtrls;

type
  TPropertyAttributes = set of (paValueList, paSortList, paDialog,
    paMultiSelect, paAutoUpdate, paSubProperties, paReadOnly, paRevertable,
    paFullWidthName, paVolatileSubProperties, paNoWrite);

  TGetStrProc = procedure(const S: string) of object;

  TPropertyEditor = class
  private
    FComponent: TComponent;
  public
    constructor Create(AComponent: TComponent); virtual;
    function GetAttributes: TPropertyAttributes; virtual;
    procedure Edit; virtual;
    procedure GetValues(Proc: TGetStrProc); virtual;
    function GetComponent(Index: Integer): TPersistent; virtual;
    function GetComponentCount: Integer; virtual;
    function GetStrValue: string; virtual;
    procedure SetStrValue(const AValue: string); virtual;
  end;

  TStringProperty = class(TPropertyEditor)
  public
    function GetStrValue: string; override;
    procedure SetStrValue(const AValue: string); override;
  end;

  TFieldProperty = class(TStringProperty)
  public
    procedure FillValues(const Values: TStringList); virtual;
  end;

  TFileNamePropertyEditor = class(TStringProperty);

  TPropertyEditorHook = class
  public
    constructor Create(AOwner: TComponent);
  end;

  TPersistentSelectionList = class(TStringList)
  public
    procedure Add(AObject: TPersistent);
  end;

  TCustomPropertiesGrid = class(TCustomControl)
  private
    FSelection: TPersistentSelectionList;
    FOnModified: TNotifyEvent;
    FSaveOnChangeTIObject: Boolean;
  public
    constructor Create(AOwner: TComponent); override;
    procedure RefreshPropertyValues; virtual;
    property Selection: TPersistentSelectionList read FSelection write FSelection;
    property OnModified: TNotifyEvent read FOnModified write FOnModified;
    property SaveOnChangeTIObject: Boolean read FSaveOnChangeTIObject
      write FSaveOnChangeTIObject;
  end;

procedure RegisterPropertyEditor(APropertyType: PTypeInfo;
  AComponentClass: TClass; const APropertyName: string;
  AEditorClass: TClass);

implementation

constructor TPropertyEditor.Create(AComponent: TComponent);
begin
  inherited Create;
  FComponent := AComponent;
end;

function TPropertyEditor.GetAttributes: TPropertyAttributes;
begin
  Result := [];
end;

procedure TPropertyEditor.Edit;
begin
end;

procedure TPropertyEditor.GetValues(Proc: TGetStrProc);
begin
end;

function TPropertyEditor.GetComponent(Index: Integer): TPersistent;
begin
  Result := FComponent;
end;

function TPropertyEditor.GetComponentCount: Integer;
begin
  if FComponent = nil then Result := 0 else Result := 1;
end;

function TPropertyEditor.GetStrValue: string;
begin
  Result := '';
end;

procedure TPropertyEditor.SetStrValue(const AValue: string);
begin
end;

function TStringProperty.GetStrValue: string;
begin
  Result := inherited GetStrValue;
end;

procedure TStringProperty.SetStrValue(const AValue: string);
begin
  inherited SetStrValue(AValue);
end;

procedure TFieldProperty.FillValues(const Values: TStringList);
begin
end;

constructor TPropertyEditorHook.Create(AOwner: TComponent);
begin
  inherited Create;
end;

procedure TPersistentSelectionList.Add(AObject: TPersistent);
begin
  if AObject <> nil then inherited AddObject(AObject.ClassName, AObject);
end;

constructor TCustomPropertiesGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSelection := TPersistentSelectionList.Create;
end;

procedure TCustomPropertiesGrid.RefreshPropertyValues;
begin
end;

var
  DefaultItemHeight: Integer = 0;

procedure RegisterPropertyEditor(APropertyType: PTypeInfo;
  AComponentClass: TClass; const APropertyName: string;
  AEditorClass: TClass);
begin
  { 无 IDE，仅接受注册。 }
end;

end.
