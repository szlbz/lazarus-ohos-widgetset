{
  LCL OHOS Widgetset
  Author: 秋风(QQ:315795176)
  HarmonyOS-only LCL widgetset derived from Lazarus CustomDrawn.
  Android / Cocoa / Win32 / X11 platform code has been removed.
}
{ customdrawnwsforms_ohos.inc - OHOS form widgetset implementation.

  Wayland-equivalent pattern: AWinControl.Handle is the TOHOSWindowInfo
  pointer. Forms render into an offscreen TLazIntfImage via CustomDrawn,
  then OHOSPaintAllPending flushes the image to the OHOS BufferQueue.
}

{ OHOS additions are pulled in via the parent unit's uses clause
  (customdrawnwsforms.pp); only units not already used there are
  listed here if needed. }

class function TCDWSCustomForm.DoCreateHandle(const AWinControl: TWinControl;
  const AParams: TCreateParams): TLCLHandle;
var
  WI: TOHOSWindowInfo;
  W, H: LongInt;
begin
  W := 0;
  H := 0;
  if AWinControl is TCustomForm then
  begin
    W := TCustomForm(AWinControl).ClientWidth;
    H := TCustomForm(AWinControl).ClientHeight;
  end;
  if W <= 0 then W := AParams.Width;
  if H <= 0 then H := AParams.Height;
  if W <= 0 then W := OHOSWindowWidth;
  if H <= 0 then H := OHOSWindowHeight;
  if W <= 0 then W := 480;
  if H <= 0 then H := 800;

  { 内嵌窗体（Parent <> nil，例如控件画廊）不是顶层窗口，它的背景应当跟
    宿主调色板走。应用代码常把它设成 clWhite；这个显式值会把整页冻在白色，
    而里面的控件由 drawer 现取调色板重画，于是深色下出现“页面白、控件黑”。
    这里把内嵌窗体的默认白底归一成 clForm（调色板 Form 色），子面板的
    ParentColor 会随 CM_PARENTCOLORCHANGED 一起更新。 }
  if (AWinControl is TCustomForm) and (AWinControl.Parent <> nil)
     and (TCustomForm(AWinControl).Color = clWhite) then
    TCustomForm(AWinControl).Color := clForm;

  WI := TOHOSWindowInfo.Create(AWinControl, OHOSNativeWindow, W, H);
  CDWidgetSet.FOHOSWindowList.Add(WI);
  { Cache the caption for the title bar.  At this point the handle is not yet
    assigned, so reading Caption goes through TControl.RealGetText (the plain
    FText) instead of this widgetset's GetText - which returns '' and would
    recurse forever if called back. Later changes arrive through SetText. }
  if AWinControl is TCustomForm then
    WI.CaptionCache := TCustomForm(AWinControl).Caption;
  { A TMainMenu is drawn as a strip at the top of the form image (see
    TCDForm.MenuHeight), so the surface has to be that much taller than the
    client area the LCL asked for. }
  CDUpdateMenuGeometry(WI);
  if WI.MenuHeight > 0 then
    WI.SetSize(W, H + WI.MenuHeight);
  { Register with the CustomDrawn "non native form" list so that
    GetCurrentForm() returns it - that is the entry point every mouse/touch
    helper uses to find the control under the pointer. }
  AddFormWithCDHandle(WI);
  Result := TLCLHandle(Pointer(WI));
end;

class procedure TCDWSCustomForm.DoShowHide(const AWinControl: TWinControl);
var
  WI: TOHOSWindowInfo;
begin
  WI := TOHOSWindowInfo(Pointer(AWinControl.Handle));
  if WI = nil then Exit;
  { A window that has just appeared has no trustworthy pixels behind it: any
    damage rectangle recorded before it was shown describes an empty region,
    and the renderer would then skip every control inside the new window,
    leaving a blank frame. Full dirty forces one complete render. }
  WI.MarkFullDirty;
  WI.PendingDraw := True;
  if AWinControl.Visible then
  begin
    { 内嵌窗体即使句柄创建时 Parent 还没接上，显示时一定已挂在宿主里。
      这里再归一一次白底：窗体 Color 改成 clForm 后，ParentColor 的子面板
      会收到 CM_PARENTCOLORCHANGED，整页背景跟当前调色板一起变。 }
    if (AWinControl is TCustomForm)
       and (GetCDFlatPaletteKind <> fpkLightBlue)
       and (TCustomForm(AWinControl).Color = clWhite) then
      TCustomForm(AWinControl).Color := clForm;
    { ShowForm also assigns lCurrentForm, which is what routes input events. }
    WI.Visible := True;
    ShowForm(WI);
  end
  else
  begin
    { 隐藏时必须走 HideForm，不能只把 Visible 置 False：HideForm 会把
      lCurrentForm 换成下面最上层的可见窗体。只置标志的话，lCurrentForm 仍旧
      指着这个窗体 —— 对话框关闭之后的下一次触摸会被送到它那里，而它已经被
      销毁，命中测试在它那些已释放的子控件上取字段，直接 SIGSEGV。 }
    HideForm(WI);
    CDWidgetSet.OHOSMarkBaseDirty;
    { 下拉收起来时菜单条上那条高亮也该灭掉 —— 它只是"这个下拉是它开的"的提示。
      选中某项、点在外面、按 Esc 收下拉最后都走到这里。 }
    CDWidgetSet.OHOSClearMenuHover;
  end;
end;

class function TCDWSCustomForm.CreateHandle(const AWinControl: TWinControl;
  const AParams: TCreateParams): TLCLHandle;
begin
  Result := DoCreateHandle(AWinControl, AParams);
end;

class procedure TCDWSCustomForm.DestroyHandle(const AWinControl: TWinControl);
var
  WI: TOHOSWindowInfo;
begin
  WI := TOHOSWindowInfo(Pointer(AWinControl.Handle));
  if WI = nil then Exit;
  { 这个窗体的像素已经合成进主窗体缓冲，窗体消失后必须让主窗体整幅重画，
    否则下拉列表 / 菜单会留在屏幕上（"选完还在"的另一个来源）。 }
  if (CDWidgetSet.FOHOSWindowList <> nil) and
     (CDWidgetSet.FOHOSWindowList.Count > 1) then
    CDWidgetSet.OHOSMarkBaseDirty;
  if CDWidgetSet.FOHOSWindowList <> nil then
    CDWidgetSet.FOHOSWindowList.Remove(WI);
  { 从 CustomDrawn 的 Z 序列表里注销，否则它会一直被当成"当前窗体"的候选。 }
  RemoveFormWithCDHandle(TCDForm(WI));
  { 焦点指针可能指着这个窗格里刚被销毁的控件。对话框关闭后 CDSetFocusToControl
    还会先给那个野指针发 LM_KILLFOCUS（HandleNeeded → DeliverMessage），直接
    崩在已释放的 Surface 上。窗体销毁是唯一能确定"这个指针不可信"的时刻，就
    在这里清掉；下一次点击会重新给新控件设焦点。 }
  CDWidgetSet.FocusedControl := nil;
  CDWidgetSet.FocusedIntfControl := nil;
  if GetCurrentForm() = nil then
    if (CDWidgetSet.FOHOSWindowList <> nil)
      and (CDWidgetSet.FOHOSWindowList.Count > 0) then
      ShowForm(TOHOSWindowInfo(CDWidgetSet.FOHOSWindowList[0]));
  { Detach from the LCL form first: Render()/Present() bail out when LCLForm is
    nil, which keeps a stale window info harmless if a paint is still queued. }
  WI.LCLForm := nil;
  { Not freed on purpose: CustomDrawn keeps this object in NonNativeForms and in
    lCurrentForm, and it exposes no unregister call, so freeing here would leave
    dangling pointers behind.  The whole list is torn down in BackendDestroy. }
end;

class procedure TCDWSCustomForm.SetBounds(const AWinControl: TWinControl;
  const ALeft, ATop, AWidth, AHeight: Integer);
var
  WI: TOHOSWindowInfo;
begin
  WI := TOHOSWindowInfo(Pointer(AWinControl.Handle));
  if WI = nil then Exit;
  { The OHOS surface has no client/non-client split on our side: the whole
    XComponent area becomes the form window, and its client area is that minus
    the menu strip. AHeight is the form's window height (the LCL subtracts the
    strip when it reads ClientRect through GetClientRect), so never pass
    ClientHeight here -- that would shrink the image by one strip per call. }
  if AWinControl is TCustomForm then
    CDUpdateMenuGeometry(WI);
  WI.SetSize(AWidth, AHeight);
end;

class procedure TCDWSCustomForm.SetBorderIcons(const AForm: TCustomForm;
  const ABorderIcons: TBorderIcons);
begin
end;

class procedure TCDWSCustomForm.SetFormBorderStyle(const AForm: TCustomForm;
  const AFormBorderStyle: TFormBorderStyle);
begin
end;

class procedure TCDWSCustomForm.SetIcon(const AForm: TCustomForm;
  const Small, Big: HICON);
begin
end;

class procedure TCDWSCustomForm.SetShowInTaskbar(const AForm: TCustomForm;
  const AValue: TShowInTaskbar);
begin
end;

class procedure TCDWSCustomForm.ShowModal(const ACustomForm: TCustomForm);
begin
  { 空实现是刻意的：HarmonyOS 侧没有"模态"这种东西，TCustomForm.ShowModal 自己
    会跑 `repeat AppProcessMessages; Application.Idle until ModalResult <> 0`
    这个循环，输入也天然只会落在最上层窗口（ShowForm 把它设成了 lCurrentForm，
    命中测试不会往下穿透）。这里只负责确认 mdl 框已经建好，不做任何阻塞。 }
end;

class procedure TCDWSCustomForm.ShowHide(const AWinControl: TWinControl);
begin
  DoShowHide(AWinControl);
end;

class function TCDWSCustomForm.GetText(const AWinControl: TWinControl;
  var AText: String): Boolean;
begin
  { 这里绝不能写 AText := AWinControl.Caption。

    TControl.Caption 的 getter 就是 GetText，而 TWinControl.RealGetText 又转发
    到 widgetset 的 GetText —— 取 Caption 会立刻回到这个函数，无限递归，最后
    栈溢出（SIGSEGV，栈保护页）。表现为：对话框一弹出来就"没有响应"，然后进程
    直接崩掉。其它后端（win/android）在这里一律返回空串，这里照做。 }
  AText := '';
  Result := True;
end;

class function TCDWSCustomForm.GetTextLen(const AWinControl: TWinControl;
  var ALength: Integer): Boolean;
begin
  { 同上：读 AWinControl.Caption 会递归回 GetText。 }
  ALength := 0;
  Result := True;
end;

class procedure TCDWSCustomForm.SetText(const AWinControl: TWinControl;
  const AText: String);
begin
  { 标题更新到缓存里，供 CDOhosDrawWindowFrame 画标题栏。句柄尚未分配时
    DoCreateHandle 会再读一次 Caption，这里只处理句柄已存在的情况。 }
  if (AWinControl is TCustomForm) and AWinControl.HandleAllocated then
    TOHOSWindowInfo(Pointer(AWinControl.Handle)).CaptionCache := AText;
end;

class function TCDWSCustomForm.GetClientBounds(const AWinControl: TWinControl;
  var ARect: TRect): Boolean;
var
  WI: TOHOSWindowInfo;
begin
  WI := TOHOSWindowInfo(Pointer(AWinControl.Handle));
  if WI = nil then Exit(False);
  { The window image is the whole form; a TMainMenu reserves its strip at the
    top, exactly like the non-client area of a native window. The LCL must see
    the smaller client area, otherwise alClient / alBottom controls would be
    laid out underneath the menu. }
  ARect := Rect(0, 0, WI.Width, WI.Height - WI.MenuHeight);
  Result := True;
end;

class function TCDWSCustomForm.GetClientRect(const AWinControl: TWinControl;
  var ARect: TRect): Boolean;
var
  WI: TOHOSWindowInfo;
begin
  WI := TOHOSWindowInfo(Pointer(AWinControl.Handle));
  if WI = nil then Exit(False);
  ARect := Rect(0, 0, WI.Width, WI.Height - WI.MenuHeight);
  Result := True;
end;
