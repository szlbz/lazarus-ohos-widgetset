{
  LCL OHOS Widgetset
  Author: 秋风(QQ:315795176)
  HarmonyOS-only LCL widgetset derived from Lazarus CustomDrawn.
  Android / Cocoa / Win32 / X11 platform code has been removed.
}
{ Local modifications by Qiufeng, Wayland Widgetset Maintainer (QQ: 315795176),
  2026-12-01. Upstream original copyright stays with its respective authors.
  See docs/04-Source-Provenance-and-Acknowledgment.md. }
{
 *****************************************************************************
 *                            CustomDrawnWSMenus.pp                          *
 *                               ------------                                * 
 *                                                                           *
 *                                                                           *
 *****************************************************************************

 *****************************************************************************
  This file is part of the Lazarus Component Library (LCL)

  See the file COPYING.modifiedLGPL.txt, included in this distribution,
  for details about the license.
 *****************************************************************************
}
unit CustomDrawnWSMenus;

{$mode objfpc}{$H+}

interface

{$I customdrawndefines.inc}

uses
  // LCL
  SysUtils, Classes, Types, Math, LazUTF8,
  LCLType, LCLProc, Graphics, Controls, Forms, Menus,
  // Widgetset
  WSMenus, WSLCLClasses;

type

  { TCDWSMenuItem }

  TCDWSMenuItem = class(TWSMenuItem)
  published
    class procedure AttachMenu(const AMenuItem: TMenuItem); override;
    class function CreateHandle(const AMenuItem: TMenuItem): HMENU; override;
    class procedure DestroyHandle(const AMenuItem: TMenuItem); override;
    class procedure SetCaption(const AMenuItem: TMenuItem; const ACaption: string); override;
    class procedure SetShortCut(const AMenuItem: TMenuItem; const ShortCutK1, ShortCutK2: TShortCut); override;
    class procedure SetVisible(const AMenuItem: TMenuItem; const Visible: boolean); override;
    class function SetCheck(const AMenuItem: TMenuItem; const Checked: boolean): boolean; override;
    class function SetEnable(const AMenuItem: TMenuItem; const Enabled: boolean): boolean; override;
    class function SetRadioItem(const AMenuItem: TMenuItem; const RadioItem: boolean): boolean; override;
    class function SetRightJustify(const AMenuItem: TMenuItem; const Justified: boolean): boolean; override;
    class procedure UpdateMenuIcon(const AMenuItem: TMenuItem; const HasIcon: Boolean; const AIcon: TBitmap); override;
  end;

  { TCDWSMenu }

  TCDWSMenu = class(TWSMenu)
  published
    class function  CreateHandle(const AMenu: TMenu): HMENU; override;
{    class procedure SetBiDiMode(const AMenu: TMenu; UseRightToLeftAlign, UseRightToLeftReading : Boolean); override;}
  end;

  { TCDWSMainMenu }

  TCDWSMainMenu = class(TWSMainMenu)
  published
  end;

  { TCDWSPopupMenu }

  TCDWSPopupMenu = class(TWSPopupMenu)
  published
    class procedure Popup(const APopupMenu: TPopupMenu; const X, Y: integer); override;
  end;


implementation

uses
  StdCtrls, ExtCtrls, LCLIntf, customdrawndrawers, customdrawnproc;

{ Pop-up colours are read from the active drawer palette at popup time.
  With the former fixed constants ($00FFFFFF / $00FFE8CC / black) the
  drop-down stayed white after a runtime switch to a dark palette; the
  drawer then re-applied Palette.WindowText to the items, producing
  light-on-white captions. Menu-bar drop-downs and combobox pick lists
  share this form, so both are fixed by reading the palette here. }
function CDMenuPopupBackColor: TColor;
begin
  Result := GetDefaultDrawer().FallbackPalette.Menu;
end;

function CDMenuPopupHotColor: TColor;
begin
  Result := GetDefaultDrawer().FallbackPalette.MenuHighlight;
end;

function CDMenuPopupTextColor: TColor;
begin
  Result := GetDefaultDrawer().FallbackPalette.MenuText;
end;

type
  TCDPopUpMenuForm = class(TForm)
  public
    Items: array of TStaticText;
    Frame: TPanel;
    LCLMenu: TPopUpMenu;
    procedure HandleItemClick(ASender: TObject);
    procedure HandleItemMouseMove(ASender: TObject; Shift: TShiftState;
      X, Y: Integer);
  end;

procedure TCDPopUpMenuForm.HandleItemMouseMove(ASender: TObject;
  Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
  IsHot: Boolean;
begin
  { The entries are plain TStaticText (they only need a caption and a
    click), so nothing highlights them on hover. Repaint the hovered entry
    with the selection colours and the rest with the popup background --
    drop-downs and menus must react to the mouse. }
  for i := 0 to High(Items) do
  begin
    if Items[i] = nil then Continue;
    IsHot := Items[i] = ASender;
    if IsHot then
      Items[i].Color := CDMenuPopupHotColor
    else
      Items[i].Color := CDMenuPopupBackColor;
    Items[i].Font.Color := CDMenuPopupTextColor;
  end;
end;

procedure TCDPopUpMenuForm.HandleItemClick(ASender: TObject);
var
  lSelectedItem: PtrInt;
begin
  Self.Close;
  lSelectedItem := TStaticText(ASender).Tag;
  { Fire the TMenuItem.Click for the picked entry. Without this, a
    direct TPopupMenu.PopUp(X, Y) call would visually open and dismiss
    correctly but never run the user's OnClick handler -- the LCL
    routes those through TMenuItem.Click. The ShowSelectItemDialog
    path (combobox dropdown) creates menu items with no OnClick, so
    Click is a no-op there and the dedicated callback below handles
    it instead. }
  if (LCLMenu <> nil)
     and (lSelectedItem >= 0) and (lSelectedItem < LCLMenu.Items.Count) then
    LCLMenu.Items[lSelectedItem].Click;
  if LCLIntf.OnShowSelectItemDialogResult <> nil then
    LCLIntf.OnShowSelectItemDialogResult(lSelectedItem);
end;

{ TCDWSMenuItem }

class procedure TCDWSMenuItem.AttachMenu(const AMenuItem: TMenuItem);
begin
  inherited AttachMenu(AMenuItem);
end;

class function TCDWSMenuItem.CreateHandle(const AMenuItem: TMenuItem): HMENU;
begin
  // Fill a dummy value to get a positive result for HandleAllocated
  Result := $FFFFFF;
end;

class procedure TCDWSMenuItem.DestroyHandle(const AMenuItem: TMenuItem);
begin

end;

class procedure TCDWSMenuItem.SetCaption(const AMenuItem: TMenuItem;
  const ACaption: string);
begin
  inherited SetCaption(AMenuItem, ACaption);
end;

class procedure TCDWSMenuItem.SetShortCut(const AMenuItem: TMenuItem;
  const ShortCutK1, ShortCutK2: TShortCut);
begin
  inherited SetShortCut(AMenuItem, ShortCutK1, ShortCutK2);
end;

class procedure TCDWSMenuItem.SetVisible(const AMenuItem: TMenuItem;
  const Visible: boolean);
begin
  inherited SetVisible(AMenuItem, Visible);
end;

class function TCDWSMenuItem.SetCheck(const AMenuItem: TMenuItem;
  const Checked: boolean): boolean;
begin
  Result:=inherited SetCheck(AMenuItem, Checked);
end;

class function TCDWSMenuItem.SetEnable(const AMenuItem: TMenuItem;
  const Enabled: boolean): boolean;
begin
  Result:=inherited SetEnable(AMenuItem, Enabled);
end;

class function TCDWSMenuItem.SetRadioItem(const AMenuItem: TMenuItem;
  const RadioItem: boolean): boolean;
begin
  Result:=inherited SetRadioItem(AMenuItem, RadioItem);
end;

class function TCDWSMenuItem.SetRightJustify(const AMenuItem: TMenuItem;
  const Justified: boolean): boolean;
begin
  Result:=inherited SetRightJustify(AMenuItem, Justified);
end;

class procedure TCDWSMenuItem.UpdateMenuIcon(const AMenuItem: TMenuItem;
  const HasIcon: Boolean; const AIcon: TBitmap);
begin
  inherited UpdateMenuIcon(AMenuItem, HasIcon, AIcon);
end;

{ TCDWSMenu }

class function TCDWSMenu.CreateHandle(const AMenu: TMenu): HMENU;
begin
  if AMenu is TMainMenu then
    Result := HMENU(PtrUInt(AMenu))
  else
    // Fill a dummy value to get a positive result for HandleAllocated.
    Result := $FFFFFF;
end;

{ TCDWSPopupMenu }

class procedure TCDWSPopupMenu.Popup(const APopupMenu: TPopupMenu; const X, Y: integer);
const
  BorderPx = 2;
var
  i, MaxWidth, CurWidth, ItemHeight: Integer;
  lW, lH: Integer;
  CurItem: TStaticText;
  CurCDPopUpMenu: TCDPopUpMenuForm;
  ItemCaption: String;
  MenuFont: TFont;
  Meas: TBitmap;
begin
  if APopUpMenu.Items.Count = 0 then Exit;

  CurCDPopUpMenu := TCDPopUpMenuForm.CreateNew(nil);
  { Registered in customdrawnproc: the pointer dispatcher needs the list of
    open drop-downs to close them when the press lands outside. }
  CDRegisterPopupForm(CurCDPopUpMenu);
  CurCDPopUpMenu.LCLMenu := APopupMenu;
  { The menu bar is drawn with the form font, so the drop-downs must use it
    too. TStaticText otherwise falls back to the LCL default font and every
    item comes out one size smaller than the bar that opened it. }
  MenuFont := TFont.Create;
  if Application.MainForm <> nil then
    MenuFont.Assign(Application.MainForm.Font)
  else
    MenuFont.Assign(Screen.MenuFont);
  { Forms usually leave Font.Size at 0 ("inherit"). The LCL then reports a
    near-zero Height, ItemHeight collapses to a few pixels and the whole
    drop-down comes out as an unreadable sliver - exactly what the report
    designer's Edit menu looked like. Fall back to the system menu font and
    force a usable size, the same way the OHOS menu bar does. }
  if (MenuFont.Size <= 0) or (Abs(MenuFont.Height) < 8) then
  begin
    MenuFont.Assign(Screen.MenuFont);
    if MenuFont.Size <= 0 then
      MenuFont.Size := 10;
  end;
  { BorderStyle=bsNone tells OS-decorating backends (X11, Win32) not
    to wrap the popup in a sizeable / titled window frame. The LCL
    default of bsSizeable is what shipped previously, producing
    inappropriately-decorated popups on those backends. The visible
    frame around the popup comes from the TPanel below. }
  CurCDPopUpMenu.BorderStyle := bsNone;
  CurCDPopUpMenu.Frame := TPanel.Create(CurCDPopUpMenu);
  CurCDPopUpMenu.Frame.Parent := CurCDPopUpMenu;
  CurCDPopUpMenu.Frame.Align := alClient;
  CurCDPopUpMenu.Frame.BevelOuter := bvRaised;
  CurCDPopUpMenu.Frame.BevelWidth := BorderPx;
  CurCDPopUpMenu.Frame.Caption := '';
  CurCDPopUpMenu.Frame.Color := CDMenuPopupBackColor;
  CurCDPopUpMenu.Left := X;
  CurCDPopUpMenu.Top := Y;
  ItemHeight := Abs(MenuFont.Height) + 6;
  CurCDPopUpMenu.Height := ItemHeight * APopUpMenu.Items.Count + 2 * BorderPx;
  MaxWidth := 0;

  { Measure the captions on a real canvas instead of guessing from the
    character count: the estimate used before was 16..40px short on entries
    that carry a shortcut, so "Ctrl+S" got clipped by the popup's right edge.
    A one-pixel bitmap canvas goes through the same GetTextExtentPoint the
    drawers use, with MenuFont assigned. }
  Meas := TBitmap.Create;
  Meas.SetSize(8, 8);
  Meas.Canvas.Font.Assign(MenuFont);

  SetLength(CurCDPopUpMenu.Items, APopUpMenu.Items.Count);
  { Iterate backwards: the LCL lays out alTop children in reverse list
    order, so creating the last entry first is what puts entry 0 on top.
    Tag still carries the menu index. }
  for i := APopUpMenu.Items.Count-1 downto 0 do
  begin
    CurItem := TStaticText.Create(CurCDPopUpMenu);
    CurCDPopUpMenu.Items[i] := CurItem;
    { Align=alTop stacks items inside the panel's bevel-adjusted client
      rect (TCustomPanel.AdjustClientRect insets by BevelWidth). This
      is the LCL-idiomatic way to keep children inside a TPanel's bevel
      -- explicit Left/Top are relative to the parent's outer bounds
      and would overpaint the bevel. AutoSize is off so each item
      contributes a uniform ItemHeight to the stack. }
    CurItem.AutoSize := False;
    CurItem.Height := ItemHeight;
    CurItem.Align := alTop;
    CurItem.Parent := CurCDPopUpMenu.Frame;
    ItemCaption := APopUpMenu.Items[i].Caption;
    { Drop the accelerator marker: the CustomDrawn static-text drawer paints
      it literally on this backend, so entries read "&Undo" instead of "Undo". }
    CurItem.Caption := RemoveAccelChars(ItemCaption);
    CurItem.Tag := i;
    CurItem.OnClick := @CurCDPopUpMenu.HandleItemClick;
    CurItem.OnMouseMove := @CurCDPopUpMenu.HandleItemMouseMove;
    { TStaticText only fills its rectangle with Color when it is not
      transparent; the hover highlight needs that. }
    CurItem.Transparent := False;
    CurItem.ParentColor := False;
    CurItem.Color := CDMenuPopupBackColor;
    CurItem.Font.Assign(MenuFont);
    CurItem.Font.Color := CDMenuPopupTextColor;
    { The entries are plain TStaticText, so nothing renders the shortcut;
      append it to the caption the same way a native menu right-aligns it. }
    if APopUpMenu.Items[i].ShortCut <> 0 then
      CurItem.Caption := CurItem.Caption + '    ' +
        ShortCutToText(APopUpMenu.Items[i].ShortCut);
    CurWidth := Meas.Canvas.TextWidth(CurItem.Caption) + 18;
    if CurWidth <= 18 then
      CurWidth := UTF8Length(CurItem.Caption) * Abs(MenuFont.Height) + 16;
    MaxWidth := Max(MaxWidth, CurWidth);
  end;
  Meas.Free;

  { Padding so the captions are not glued to the popup frame; the width
    stays at least the owner control's width (see WLCreatePopupForWindow). }
  CurCDPopUpMenu.Width := MaxWidth + 2 * BorderPx + 12;

  { A combobox drop-down has to be exactly as wide as the combobox it hangs
    from (native behaviour); sized purely from the captions it comes out
    narrower than the control and looks detached.  The width is recorded by
    TCDComboBox.MouseUp because the LCL's ShowSelectItemDialog carries no
    size. }
  if CDSelectItemWidth > 0 then
    CurCDPopUpMenu.Width := CDSelectItemWidth;

  { Set DRM_POPUP_LOG=1 to see where a pop-up was asked for and where the
    window ended up; the two differ when a form's Position/Bounds disagree. }
  if GetEnvironmentVariable('DRM_POPUP_LOG') <> '' then
  begin
    WriteLn(StdErr, 'DRM popup: req=', X, ',', Y,
      ' size=', CurCDPopUpMenu.Width, 'x', CurCDPopUpMenu.Height,
      ' at=', CurCDPopUpMenu.Left, ',', CurCDPopUpMenu.Top,
      ' items=', APopUpMenu.Items.Count);
    Flush(StdErr);
  end;

  lW := CurCDPopUpMenu.Width;
  lH := CurCDPopUpMenu.Height;
  CurCDPopUpMenu.Show;
  { Show 会把窗体重新落回默认的 (0,0,320x240)：那一下里 LCL 走的是
    SetInitialBounds 一类的初始化，把 Show 之前设的 Left/Top/Width/Height
    全部丢掉（实测 pre=55,32 172x232 → 显示后 0,0 320x240），下拉于是贴在
    屏幕左上角、尺寸也不是按菜单项量出来的。显示之后再落一次 bounds —— 此时
    handle 已存在，SetBounds 直接进 TCDWSCustomForm.SetBounds。 }
  if (CurCDPopUpMenu.Left <> X) or (CurCDPopUpMenu.Top <> Y)
    or (CurCDPopUpMenu.Width <> lW) or (CurCDPopUpMenu.Height <> lH) then
    CurCDPopUpMenu.SetBounds(X, Y, lW, lH);
  MenuFont.Free;
end;

end.
