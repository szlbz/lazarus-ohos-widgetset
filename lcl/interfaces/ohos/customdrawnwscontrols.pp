{
  LCL OHOS Widgetset
  Author: 秋风(QQ:315795176)
  HarmonyOS-only LCL widgetset derived from Lazarus CustomDrawn.
  Android / Cocoa / Win32 / X11 platform code has been removed.
}
{
 *****************************************************************************
 *                         CustomDrawnWSControls.pp                          *
 *                              ---------------                              * 
 *                                                                           *
 *                                                                           *
 *****************************************************************************

 *****************************************************************************
  This file is part of the Lazarus Component Library (LCL)

  See the file COPYING.modifiedLGPL.txt, included in this distribution,
  for details about the license.
 *****************************************************************************
}
unit CustomDrawnWSControls;

{$mode objfpc}{$H+}

{$I customdrawndefines.inc}

interface

uses
  // LCL
  SysUtils, Classes, Types,
  //
  Controls, LCLType, LCLProc, Forms, Graphics, StdCtrls,
  lazcanvas, lazregions,
  // Widgetset
  InterfaceBase, WSProc, WSControls, WSLCLClasses, customdrawnint,
  customdrawnproc
  ;

type

  { TCDWSDragImageListResolution }

  TCDWSDragImageListResolution = class(TWSDragImageListResolution)
  published
{    class function BeginDrag(const ADragImageList: TDragImageListResolution; Window: HWND; AIndex, X, Y: Integer): Boolean; override;
    class function DragMove(const ADragImageList: TDragImageListResolution; X, Y: Integer): Boolean; override;
    class procedure EndDrag(const ADragImageList: TDragImageListResolution); override;
    class function HideDragImage(const ADragImageList: TDragImageListResolution;
      ALockedWindow: HWND; DoUnLock: Boolean): Boolean; override;
    class function ShowDragImage(const ADragImageList: TDragImageListResolution;
      ALockedWindow: HWND; X, Y: Integer; DoLock: Boolean): Boolean; override;}
  end;

  { TCDWSLazAccessibleObject }

  TCDWSLazAccessibleObject = class(TWSLazAccessibleObject)
  public
    class function CreateHandle(const AObject: TLazAccessibleObject): HWND; override;
    class procedure DestroyHandle(const AObject: TLazAccessibleObject); override;
    class procedure SetAccessibleDescription(const AObject: TLazAccessibleObject; const ADescription: string); override;
    class procedure SetAccessibleValue(const AObject: TLazAccessibleObject; const AValue: string); override;
    class procedure SetAccessibleRole(const AObject: TLazAccessibleObject; const ARole: TLazAccessibilityRole); override;
  end;

  { TCDWSControl }

  TCDWSControl = class(TWSControl)
  published
  end;

  { TCDWSWinControl }

  TCDWSWinControl = class(TWSWinControl)
  published
    //class procedure AddControl(const AControl: TControl); override;

    class function  GetText(const AWinControl: TWinControl; var AText: String): Boolean; override;

    class procedure SetBounds(const AWinControl: TWinControl; const ALeft, ATop, AWidth, AHeight: Integer); override;
    class procedure SetBorderStyle(const AWinControl: TWinControl; const ABorderStyle: TBorderStyle); override;
    class procedure SetChildZPosition(const AWinControl, AChild: TWinControl;
                                      const AOldPos, ANewPos: Integer;
                                      const AChildren: TFPList); override;
    class procedure SetColor(const AWinControl: TWinControl); override;
    class procedure SetFont(const AWinControl: TWinControl; const AFont: TFont); override;
    class procedure SetText(const AWinControl: TWinControl; const AText: string); override;

    class procedure ConstraintsChange(const AWinControl: TWinControl); override;
    class function  CreateHandle(const AWinControl: TWinControl;
          const AParams: TCreateParams): HWND; override;
    class procedure DestroyHandle(const AWinControl: TWinControl); override;
    class procedure Invalidate(const AWinControl: TWinControl); override;
    class procedure ScrollBy(const AWinControl: TWinControl;
      DeltaX, DeltaY: Integer); override;
    class procedure GetPreferredSize(const AWinControl: TWinControl;
      var PreferredWidth, PreferredHeight: integer; WithThemeSpace: Boolean); override;
    class procedure ShowHide(const AWinControl: TWinControl); override;

{    class function  CanFocus(const AWinControl: TWinControl): Boolean; override;
    class function  CreateHandle(const AWinControl: TWinControl;
          const AParams: TCreateParams): TLCLHandle; override;
    class procedure DestroyHandle(const AWinControl: TWinControl); override;
    class procedure Invalidate(const AWinControl: TWinControl); override;
    class procedure AddControl(const AControl: TControl); override;
    class function  GetClientBounds(const AWincontrol: TWinControl; var ARect: TRect): Boolean; override;
    class function  GetClientRect(const AWincontrol: TWinControl; var ARect: TRect): Boolean; override;
    class function GetDesignInteractive(const AWinControl: TWinControl; AClientPos: TPoint): Boolean; override;

    class procedure SetBiDiMode(const AWinControl: TWinControl; UseRightToLeftAlign, UseRightToLeftReading, UseRightToLeftScrollBar : Boolean); override;
    class procedure SetBounds(const AWinControl: TWinControl; const ALeft, ATop, AWidth, AHeight: Integer); override;
    class procedure SetBorderStyle(const AWinControl: TWinControl; const ABorderStyle: TBorderStyle); override;
    class procedure SetPos(const AWinControl: TWinControl; const ALeft, ATop: Integer); override;
    class procedure SetSize(const AWinControl: TWinControl; const AWidth, AHeight: Integer); override;
    class procedure ShowHide(const AWinControl: TWinControl); override; //TODO: rename to SetVisible(control, visible)
    class procedure SetColor(const AWinControl: TWinControl); override;
    class procedure SetCursor(const AWinControl: TWinControl; const ACursor: HCURSOR); override;
    class procedure SetFont(const AWinControl: TWinControl; const AFont: TFont); override;
    class procedure SetShape(const AWinControl: TWinControl; const AShape: HBITMAP); override;

    class procedure GetPreferredSize(const AWinControl: TWinControl;
      var PreferredWidth, PreferredHeight: integer; WithThemeSpace: Boolean); override;

    class function  GetText(const AWinControl: TWinControl; var AText: String): Boolean; override;
    class procedure SetText(const AWinControl: TWinControl; const AText: string); override;

    class procedure SetChildZPosition(const AWinControl, AChild: TWinControl;
                                      const AOldPos, ANewPos: Integer;
                                      const AChildren: TFPList); override;

    class procedure ConstraintsChange(const AWinControl: TWinControl); override;
    class procedure PaintTo(const AWinControl: TWinControl; ADC: HDC; X, Y: Integer); override;}
  end;

  { TCDWSGraphicControl }

  TCDWSGraphicControl = class(TWSGraphicControl)
  published
  end;

  { TCDWSCustomControl }

  TCDWSCustomControl = class(TWSCustomControl)
  published
//    class function CreateHandle(const AWinControl: TWinControl;
//          const AParams: TCreateParams): TLCLHandle; override;
  end;

  { TCDWSImageList }

  TCDWSImageList = class(TWSImageList)
  published
  end;

implementation

uses
  customdrawnwsforms;

{ TCDWSLazAccessibleObject }

{$ifdef CD_Cocoa}
class function TCDWSLazAccessibleObject.CreateHandle(
  const AObject: TLazAccessibleObject): HWND;
begin
  Result := 0;
  if AObject = nil then Exit;

  // If this is a top-level window, then use the window Handle
  if AObject.OwnerControl is TCustomForm then
  begin
    Result := HWND(TCocoaWindow(TCustomForm(AObject.OwnerControl).Handle).CocoaForm);
    Exit;
  end;

  // Otherwise create a new handle
  Result := HWND(TCocoaAccessibleObject.alloc.init);
  TCocoaAccessibleObject(Result).LCLAcc := AObject;
  TCocoaAccessibleObject(Result).LCLControl := AObject.OwnerControl;
  TCocoaAccessibleObject(Result).LCLInjectedControl := nil;
end;

class procedure TCDWSLazAccessibleObject.DestroyHandle(
  const AObject: TLazAccessibleObject);
var
  lAccessibleHandle: TCocoaAccessibleObject;
begin
  if AObject.OwnerControl is TCustomForm then
    Exit;

  lAccessibleHandle := TCocoaAccessibleObject(AObject.Handle);
  lAccessibleHandle.release;
end;

class procedure TCDWSLazAccessibleObject.SetAccessibleDescription(
  const AObject: TLazAccessibleObject; const ADescription: string);
begin

end;

class procedure TCDWSLazAccessibleObject.SetAccessibleValue(
  const AObject: TLazAccessibleObject; const AValue: string);
begin

end;

class procedure TCDWSLazAccessibleObject.SetAccessibleRole(
  const AObject: TLazAccessibleObject; const ARole: TLazAccessibilityRole);
begin

end;
{$else}
class function TCDWSLazAccessibleObject.CreateHandle(
  const AObject: TLazAccessibleObject): HWND;
begin
  Result := 0;
end;

class procedure TCDWSLazAccessibleObject.DestroyHandle(
  const AObject: TLazAccessibleObject);
begin
end;

class procedure TCDWSLazAccessibleObject.SetAccessibleDescription(
  const AObject: TLazAccessibleObject; const ADescription: string);
begin

end;

class procedure TCDWSLazAccessibleObject.SetAccessibleValue(
  const AObject: TLazAccessibleObject; const AValue: string);
begin

end;

class procedure TCDWSLazAccessibleObject.SetAccessibleRole(
  const AObject: TLazAccessibleObject; const ARole: TLazAccessibilityRole);
begin

end;
{$endif}

class function  TCDWSWinControl.GetText(const AWinControl: TWinControl; var AText: String): Boolean;
begin
  AText := '';
  Result := false;
end;

class procedure TCDWSWinControl.SetBorderStyle(const AWinControl: TWinControl; const ABorderStyle: TBorderStyle);
begin
  RecreateWnd(AWinControl);
end;

class procedure TCDWSWinControl.SetChildZPosition(
  const AWinControl, AChild: TWinControl; const AOldPos, ANewPos: Integer;
  const AChildren: TFPList);
var
  lCDParent: TCDWinControl;
  lOrder: TFPList;
  i, lCur, lIdx: Integer;
  lChild: TControl;
  lCD: TCDWinControl;
begin
  if (AWinControl = nil) or (AChild = nil) then Exit;
  if not AWinControl.HandleAllocated then Exit;
  { 窗体的子窗口不在 Children 里（窗体自己是根），别去动它。 }
  if AWinControl is TCustomForm then Exit;
  lCDParent := TCDWinControl(AWinControl.Handle);
  if (lCDParent = nil) or (lCDParent.Children = nil) then Exit;

  { 这里是整个后端唯一的 Z 序实现，原来整段被注释掉了 —— LCL 改了子控件
    顺序（SendToBack / BringToFront / 插入新控件）时 widgetset 完全不知情。
    绘制顺序就是渲染顺序，于是"后创建的控件永远压在上面"：注入型控件（它们
    自己也是 TWinControl，有独立的子窗口）是在宿主第一次显示时才创建的，必然
    排在用户自己放的子控件后面，把它整块客户区的底色盖在人家头上 —— 这正是
    "TabControl 里放的控件看不见"的原因。

    这里用 LCL 自己的 Controls 顺序重建：Controls[0] 是最底下的控件，与本
    后端 Children 索引 0 的语义（最先画 = 最底下）一致，按正序搬即可。只用
    Move 不改变长度，避免在渲染循环迭代同一个列表时把它清空。 }
  lOrder := TFPList.Create;
  try
    for i := 0 to AWinControl.ControlCount - 1 do
    begin
      lChild := AWinControl.Controls[i];
      if not (lChild is TWinControl) then Continue;
      if not TWinControl(lChild).HandleAllocated then Continue;
      lCD := TCDWinControl(TWinControl(lChild).Handle);
      if lOrder.IndexOf(lCD) < 0 then lOrder.Add(lCD);
    end;
    lIdx := 0;
    for i := 0 to lOrder.Count - 1 do
    begin
      lCur := lCDParent.Children.IndexOf(lOrder[i]);
      if (lCur >= 0) and (lCur <> lIdx) then
        lCDParent.Children.Move(lCur, lIdx);
      Inc(lIdx);
    end;
  finally
    lOrder.Free;
  end;
end;

{------------------------------------------------------------------------------
  Method:  SetBounds
  Params:  AWinControl                  - the object which invoked this function
           ALeft, ATop, AWidth, AHeight - new dimensions for the control
  Pre:     AWinControl.HandleAllocated
  Returns: Nothing

  Resize a window
 ------------------------------------------------------------------------------}
class procedure TCDWSWinControl.SetBounds(const AWinControl: TWinControl;
  const ALeft, ATop, AWidth, AHeight: Integer);
var
  lCDWinControl: TCDWinControl;
  lControlPosInForm: TPoint;
  lBars: TCDScrollBars;
begin
  //WriteLn(Format('[TCDWSWinControl.SetBounds Control=%s:%s x=%d y=%d w=%d h=%d',
  //  [AWinControl.Name, AWinControl.ClassName, ALeft, ATop, AWidth, AHeight]));
  lCDWinControl := TCDWinControl(AWinControl.Handle);
  if lCDWinControl.Region = nil then Exit;
  { LCL 传进来的 ALeft/ATop 是相对父控件的，而区域树里的矩形是窗体坐标系。
    直接写进去，控件离窗体原点每深一层就偏一次：第 6 页的 TPageControl demo
    在页面面板里 DP(152),DP(12)，区域却被写到窗体的 (456,36) —— 正好盖住
    页签行，把本该点到页签按钮的点击截走（点进去还是重入崩溃）；
    页面里的普通控件也会因此接不到点击。换算成窗体坐标再写。
    LCL 在调这里之前已经把 Left/Top 更新成新值（RealizeBounds），所以按
    当前属性算出来的就是新位置。 }
  lControlPosInForm := FindControlPositionRelativeToTheForm(AWinControl);
  lCDWinControl.Region.SetAsSimpleRectRegion(
    Bounds(lControlPosInForm.X, lControlPosInForm.Y, AWidth, AHeight));
  { Hosted scrollbars are alNone; re-pin them when their owner resizes. }
  lBars := FindScrollBars(AWinControl.Handle);
  if lBars <> nil then lBars.Relayout;
  Invalidate(AWinControl);
end;

class procedure TCDWSWinControl.SetColor(const AWinControl: TWinControl);
begin
end;

class procedure TCDWSWinControl.SetFont(const AWinControl: TWinControl; const AFont: TFont);
begin
end;

class procedure TCDWSWinControl.SetText(const AWinControl: TWinControl; const AText: string);
begin
end;

class procedure TCDWSWinControl.ConstraintsChange(const AWinControl: TWinControl);
begin
end;

class function TCDWSWinControl.CreateHandle(const AWinControl: TWinControl;
  const AParams: TCreateParams): HWND;
var
  lCDWinControl, lCDParent: TCDWinControl;
  lControlPosInForm: TPoint;
begin
  lCDWinControl := TCDWinControl.Create;
  lCDWinControl.WinControl := AWinControl;
  lCDWinControl.Region := TLazRegionWithChilds.Create;
  lCDWinControl.Region.UserData := AWinControl;
  lControlPosInForm := FindControlPositionRelativeToTheForm(AWinControl);
  lCDWinControl.Region.SetAsSimpleRectRegion(Bounds(lControlPosInForm.X, lControlPosInForm.Y, AParams.Width, AParams.Height));

  Result := HWND(lCDWinControl);

  // Adding on a form
  if AWinControl.Parent is TCustomForm then
  begin
    AddCDWinControlToForm(TCustomForm(AWinControl.Parent), lCDWinControl);
  end
  // Adding on another control
  else if AWinControl.Parent is TWinControl then
  begin
    lCDParent := TCDWinControl(AWinControl.Parent.Handle);
    if lCDParent.Children = nil then lCDParent.Children := TFPList.Create;
    lCDParent.Children.Add(lCDWinControl);
    lCDParent.Region.Childs.Add(lCDWinControl.Region);
  end;
end;

class procedure TCDWSWinControl.DestroyHandle(const AWinControl: TWinControl);
var
  lCDWinControl: TCDWinControl;
  lCDParentForm: TCDForm;
  lCDParent: TCDWinControl;
begin
  {$ifdef CD_OHOS}
  { 控件销毁时把它从父控件的区域树里摘掉，否则残留的区域还会参与命中
    测试和裁剪 —— 指向的是即将悬空的 WinControl。
    注意 TCDWinControl 与 TCDForm 是兄弟类（见 customdrawnproc.pas 的警告），
    父是窗体时必须转 TCDForm，父是普通控件才转 TCDWinControl。 }
  if (AWinControl = nil) or (AWinControl.Handle = 0) then Exit;
  lCDWinControl := TCDWinControl(AWinControl.Handle);
  if (AWinControl.Parent <> nil) and AWinControl.Parent.HandleAllocated then
  begin
    if AWinControl.Parent is TCustomForm then
    begin
      lCDParentForm := TCDForm(AWinControl.Parent.Handle);
      if lCDParentForm.Children <> nil then
        lCDParentForm.Children.Remove(lCDWinControl);
    end
    else
    begin
      lCDParent := TCDWinControl(AWinControl.Parent.Handle);
      if lCDParent.Children <> nil then
        lCDParent.Children.Remove(lCDWinControl);
      if (lCDParent.Region <> nil) and (lCDParent.Region.Childs <> nil) then
        lCDParent.Region.Childs.Remove(lCDWinControl.Region);
    end;
  end;
  {$endif}
end;

class procedure TCDWSWinControl.Invalidate(const AWinControl: TWinControl);
begin
  // lpRect = nil updates entire client area of window
  CDWidgetset.InvalidateRect(AWinControl.Handle, nil, true);
end;

class procedure TCDWSWinControl.ScrollBy(const AWinControl: TWinControl;
  DeltaX, DeltaY: Integer);
{ TScrollingWinControl.ScrollBy (and TCustomMemo.ScrollBy) route through
  ScrollBy_WS, which lands on TWSWinControl.ScrollBy. The base class only
  invalidates: it never moves the LCL child controls, so dragging a
  TScrollBox bar repainted the unchanged layout and the contents stayed
  put. Win32 solves this with ScrollWindowEx(SW_SCROLLCHILDREN); here there
  is no blit, so move the children explicitly by the same delta LCL's
  TWinControl.ScrollBy uses (Left + DeltaX), then invalidate.

  The scrollbars themselves are LCL children of the scrolling control
  (TCDScrollBars.CreateBar sets Bar.Parent := FOwner). They must NOT be
  moved -- alBottom/alRight already keep them pinned to the edges -- so
  skip the two bars returned by FindScrollBars. }
var
  i: Integer;
  C: TControl;
  Bars: TCDScrollBars;
  HBar, VBar: TScrollBar;
begin
  if not AWinControl.HandleAllocated then Exit;
  if (DeltaX = 0) and (DeltaY = 0) then Exit;

  HBar := nil;
  VBar := nil;
  Bars := FindScrollBars(AWinControl.Handle);
  if Bars <> nil then
  begin
    HBar := Bars.GetBar(SB_HORZ);
    VBar := Bars.GetBar(SB_VERT);
  end;

  for i := 0 to AWinControl.ControlCount - 1 do
  begin
    C := AWinControl.Controls[i];
    if (C = HBar) or (C = VBar) then Continue;
    C.SetBounds(C.Left + DeltaX, C.Top + DeltaY, C.Width, C.Height);
  end;
  Invalidate(AWinControl);
end;

class procedure TCDWSWinControl.GetPreferredSize(const AWinControl: TWinControl;
  var PreferredWidth, PreferredHeight: integer; WithThemeSpace: Boolean);
{ TScrollingWinControl 用"子控件当前位置"算滚动范围
  (CalculateAutoRanges -> GetPreferredSize -> ComputePreferredClientArea)。
  上面的 ScrollBy 是真的搬动这些子控件，所以滚了 N 像素之后它们离原点就近了
  N 像素，量出来的内容范围也就小了 N 像素；范围随着每一步滚动缩小，
  TControlScrollBar.SetPosition 里的钳制又把位置拽回来 —— 结果滚动条只能拖
  一小段，永远到不了最后一个控件。

  LCL 会取本函数的值与它自己按子控件量出的值中的较大者，所以把"当前内容外接
  矩形 + 已经滚掉的偏移"报上去就能让 Range 稳定，既不用改物理搬动的实现，也
  不用动 LCL 核心。宿主滚动条要被跳过：它们是钉在客户区边缘的覆盖层，不是内容。

  报出去的就是内容本身的尺寸，不再额外补一段尾部空间：排版用的前导边距
  （Left=10、Top=8）不能在另一端重复一遍。把边距加回去会让范围大于内容，实测
  表现为两个互不相干的毛病 —— 滚动框能越过最后一个子控件继续往下拉出一片空白，
  而内容刚好放得下的那个轴也会凭空长出滚动条（因为它按"内容 + 边距"算成溢出）。
  最大位置时最后一个子控件的右/下边缘正好贴着滚动条，这才是正确并且接近原生
  的几何：那条边缘本来就是内容的终点。 }
var
  i, iW, iH, PosX, PosY: Integer;
  C: TControl;
  Scrolled: TScrollingWinControl;
begin
  inherited GetPreferredSize(AWinControl, PreferredWidth, PreferredHeight, WithThemeSpace);
  if not (AWinControl is TScrollingWinControl) then Exit;
  Scrolled := TScrollingWinControl(AWinControl);
  if (Scrolled.VertScrollBar = nil) or (Scrolled.HorzScrollBar = nil) then Exit;
  PosX := Scrolled.HorzScrollBar.Position;
  PosY := Scrolled.VertScrollBar.Position;
  if (PosX = 0) and (PosY = 0) then
    Exit; // 还没滚动过，LCL 的测量就是对的

  iW := 0;
  iH := 0;
  for i := 0 to AWinControl.ControlCount - 1 do
  begin
    C := AWinControl.Controls[i];
    if not (C is TWinControl) then Continue;
    if not C.IsControlVisible then Continue;
    if IsHostScrollBarOf(TWinControl(C), AWinControl) then Continue;
    if C.Left + C.Width > iW then iW := C.Left + C.Width;
    if C.Top + C.Height > iH then iH := C.Top + C.Height;
  end;
  { 子控件已被 ScrollBy 搬动过，把偏移加回去就还原成位置 0 时的外接尺寸 ——
    每个位置算出来都是同一个值，这正是关键：Range 不再随滚动缩水。 }
  Inc(iW, PosX);
  Inc(iH, PosY);

  if (PreferredWidth = 0) or (iW > PreferredWidth) then
    PreferredWidth := iW;
  if (PreferredHeight = 0) or (iH > PreferredHeight) then
    PreferredHeight := iH;
end;

{$ifdef CD_OHOS}
{ 递归刷新一棵 CD 子树里所有区域矩形到当前窗体坐标。
  隐藏期间没人渲染这些控件，Rect 会停留在隐藏前的旧值；显示时统一
  按当前 Left/Top 重算，否则第一帧的命中测试和损坏矩形跳过判断
  用的都是过期数据。 }
procedure CDOhosRefreshRegionRects(ACDWinControl: TCDWinControl);
var
  I: Integer;
  lPos: TPoint;
begin
  if (ACDWinControl = nil) or (ACDWinControl.WinControl = nil) then Exit;
  if ACDWinControl.Region <> nil then
  begin
    lPos := FindControlPositionRelativeToTheForm(ACDWinControl.WinControl);
    ACDWinControl.Region.Rect := Bounds(lPos.X, lPos.Y,
      ACDWinControl.WinControl.Width, ACDWinControl.WinControl.Height);
  end;
  if ACDWinControl.Children <> nil then
    for I := 0 to ACDWinControl.Children.Count - 1 do
      CDOhosRefreshRegionRects(TCDWinControl(ACDWinControl.Children[I]));
end;
{$endif}

class procedure TCDWSWinControl.ShowHide(const AWinControl: TWinControl);
  {$ifdef CD_OHOS}
var
  lCDWinControl: TCDWinControl;
  lCDParent: TCDWinControl;
  lChildIdx, I, lRegionIdx: Integer;
  lParentIsForm: Boolean;
  {$endif}
begin
  {$ifdef CD_OHOS}
  { 可见性一变，这块区域就必须重画一次 —— 两个方向都要。

    隐藏：LCL 在 Visible := False 时只走 CM_VISIBLECHANGED -> UpdateShowing ->
    ShowHide，没有任何一次 Invalidate（Win32/X11 靠窗口系统补画露出来的
    背景，CustomDrawn 没有这层）。而这个后端只在损坏矩形里重绘，于是被隐藏
    控件的像素就一直留在后台缓冲里：ComboBox 的下拉列表收起之后仍然"挂"在
    屏幕上，就是这个原因。

    显示：反过来一样。新出现的控件（下拉列表、刚切到可见的按钮）如果不让
    它那块区域失效，它这次根本不会被画出来 —— 表现为"点了没反应"。 }
  if (AWinControl = nil) or (not AWinControl.HandleAllocated) then Exit;
  CDNormalizeControlPaletteColor(AWinControl);
  lCDWinControl := TCDWinControl(AWinControl.Handle);
  lParentIsForm := (AWinControl.Parent <> nil) and (AWinControl.Parent is TCustomForm);
  if (lCDWinControl.Region = nil) or (AWinControl.Parent = nil)
    or (not AWinControl.Parent.HandleAllocated) or lParentIsForm then
  begin
    { 父是窗体的控件只登记在窗体的 Children 列表里（AddCDWinControlToForm），
      不在 Region.Childs 里，无需摘挂；刷新子树矩形这一步对它们同样必要。 }
    CDOhosRefreshRegionRects(lCDWinControl);
    CDWidgetset.InvalidateRect(AWinControl.Handle, nil, True);
    Exit;
  end;
  lCDParent := TCDWinControl(AWinControl.Parent.Handle);

  if AWinControl.Visible then
  begin
    { 显示：先按当前位置刷新整棵子树的矩形，再按 Z 序挂回父区域树。
      摘下期间其它兄弟的区域可能在 Childs 里增删过，所以按 Children 列表
      里排在前面的兄弟数决定插回的位置，保持相对 Z 序不变。 }
    CDOhosRefreshRegionRects(lCDWinControl);
    if (lCDParent.Region <> nil) and (lCDParent.Region.Childs <> nil)
      and (lCDParent.Region.Childs.IndexOf(lCDWinControl.Region) < 0) then
    begin
      lRegionIdx := lCDParent.Region.Childs.Count;
      if lCDParent.Children <> nil then
      begin
        lChildIdx := lCDParent.Children.IndexOf(lCDWinControl);
        if lChildIdx >= 0 then
        begin
          lRegionIdx := 0;
          for I := 0 to lChildIdx - 1 do
            if lCDParent.Region.Childs.IndexOf(
                 TCDWinControl(lCDParent.Children[I]).Region) >= 0 then
              Inc(lRegionIdx);
        end;
      end;
      lCDParent.Region.Childs.Insert(lRegionIdx, lCDWinControl.Region);
    end;
  end
  else
  begin
    { 隐藏：从父区域树里摘掉整个子树。留着的话，隐藏控件会带着旧坐标
      继续参与命中测试（点到看不见的控件上）和裁剪（该重画的地方被
      跳过，露出来的就是上一帧的残影）。 }
    if (lCDParent.Region <> nil) and (lCDParent.Region.Childs <> nil) then
      lCDParent.Region.Childs.Remove(lCDWinControl.Region);
  end;

  CDWidgetset.InvalidateRect(AWinControl.Handle, nil, True);
  {$else}
  {$endif}
end;

end.
