unit appform;

{ 标准 Lazarus LCL 窗体：应用界面在这里用 appform.lfm 布局。

  TMainForm（lclapp.pas）只是 OHOS 后端骨架，负责 Surface 尺寸、事件管线
  和 C ABI 导出，不含业务界面。新建一个鸿蒙应用时，只需替换本单元 +
  appform.lfm（以及你自己新增的单元），骨架不用改。 }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Graphics;

type
  { 应用界面窗体。由 TMainForm.Create 创建，作为内嵌子窗体铺满宿主。 }
  TAppForm = class(TForm)
    LblHint: TLabel;
  private
    FDensity: Integer;
    procedure DoLayout;
  public
    constructor Create(AOwner: TComponent); override;
    { 宿主传入 ArkTS 给出的 px/dp × 100 }
    procedure SetDensity(ADensity: Integer);
  end;

implementation

constructor TAppForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FDensity := 300;
  DoLayout;
end;

procedure TAppForm.SetDensity(ADensity: Integer);
begin
  if ADensity < 100 then ADensity := 100;
  if FDensity = ADensity then Exit;
  FDensity := ADensity;
  DoLayout;
end;

procedure TAppForm.DoLayout;
begin
  if LblHint = nil then Exit;
  { OHOS 后端 Screen.PixelsPerInch 恒为 96，LFM 的 DesignTimePPI 缩放不生效，
    字号仍要按密度手工换算。LCL Font.Size 是磅，96dpi 下 1pt = 4/3 px，
    所以乘 3/4。 }
  LblHint.Font.Size := (16 * FDensity * 3) div 400;
  if LblHint.Font.Size < 6 then LblHint.Font.Size := 6;
end;

{$R *.lfm}

end.
