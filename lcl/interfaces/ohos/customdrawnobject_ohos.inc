{
  LCL OHOS Widgetset
  Author: 秋风(QQ:315795176)
  HarmonyOS-only LCL widgetset derived from Lazarus CustomDrawn.
  Android / Cocoa / Win32 / X11 platform code has been removed.
}
{ customdrawnobject_ohos.inc - OHOS widgetset application object.

  Follows the Wayland backend pattern: the platform branch supplies
  BackendCreate/Destroy, AppInit/Run, the message pump and timer support.
  Input events are pushed from the ArkTS/NAPI shell into a queue by
  OHOSHandlePointer, then drained on the LCL main thread.
}

procedure TCDWidgetSet.BackendCreate;
begin
  { Create the dummy screen DC.  TCDWidgetSet.GetDC falls back to ScreenDC
    whenever a window has no canvas yet (and always for the GetDC(0) case, which
    the LCL performs once during startup).  Without it GetDC returns 0 and
    TWinControl.GetDeviceContext raises
    "EOutOfResources: Error creating device context for .TForm". }
  if ScreenDC = nil then
  begin
    ScreenBitmapRawImage.Init;
    ScreenBitmapHeight := 100;
    ScreenBitmapWidth := 100;
    ScreenBitmapRawImage.Description.Init_BPP32_R8G8B8A8_BIO_TTB(
      ScreenBitmapWidth, ScreenBitmapHeight);
    ScreenBitmapRawImage.CreateData(True);
    ScreenImage := TLazIntfImage.Create(0, 0);
    ScreenImage.SetRawImage(ScreenBitmapRawImage);
    ScreenDC := TLazCanvas.Create(ScreenImage);
    { 必须与 Surface 缓冲、各窗口 Image 完全一致（都是 R8G8B8A8）。
      原先是 clfARGB32（A8R8G8B8），于是每一个控件缓存往主窗体贴图时
      CanvasCopyRect 的"同格式直接 Move"快路径不成立，退化成逐像素
      FPColor 转换：一个 1314x654 的 TDBGrid 每贴一次要 67ms，拖动窗口
      整帧 146ms（≈7 FPS），而真正的拷贝只需要几毫秒。 }
    ScreenFormat := clfRGBA32;
  end;

  if FOHOSWindowList <> nil then Exit;
  FOHOSWindowList := TFPList.Create;
  FOHOSTerminating := False;
  OHOSNativeWindow := nil;
  OHOSWindowWidth := 0;
  OHOSWindowHeight := 0;
end;

procedure TCDWidgetSet.BackendDestroy;
var
  I: Integer;
begin
  { Release the dummy screen DC and image }
  FreeAndNil(ScreenDC);
  FreeAndNil(ScreenImage);

  if FOHOSWindowList = nil then Exit;
  for I := 0 to FOHOSWindowList.Count - 1 do
    TObject(FOHOSWindowList[I]).Free;
  FreeAndNil(FOHOSWindowList);
end;

procedure TCDWidgetSet.AppInit(var ScreenInfo: TScreenInfo);
begin
  { Record the thread that runs the LCL. On OHOS this is the thread started by
    OHOS_LCL_Start (BeginThread), not the thread the RTL recorded as
    MainThreadID when the library was loaded. FPC's CheckSynchronize and
    TThread.Synchronize use MainThreadID as the GUI-thread test, so point it
    at the LCL thread; otherwise CheckSynchronize (called from
    AppProcessMessages) raises EThread on this thread. }
  FLCLThreadID := GetCurrentThreadID;
  MainThreadID := FLCLThreadID;
  ScreenInfo.PixelsPerInchX := 96;
  ScreenInfo.PixelsPerInchY := 96;
  ScreenInfo.ColorDepth := 32;
  ScreenInfo.Initialized := True;
  { HarmonyOS 只给 DPI，不给字号：Screen.SystemFont 的 Height 一直是 0。
    所有"继承字体"的控件于是也拿不到字号，而 TCustomEdit.AdjustHeight 这类
    按 |Font.Height| 算高度的代码会把控件压成一两像素 —— 设计器工具栏上那个
    页码输入框（LFM 写的高度 61）就只剩下一条。这里补一个 10pt 的默认 UI
    字体（96dpi 下 13px，与页面其它按 16px 算出来的文字量级一致）。 }
  if Assigned(Screen) and (Screen.SystemFont.Height = 0) then
  begin
    Screen.SystemFont.Name := 'default';
    Screen.SystemFont.Size := 10;
  end;
end;

function TCDWidgetSet.OHOSFindWindowInfo(AWinControl: Pointer): TOHOSWindowInfo;
var
  I: Integer;
begin
  Result := nil;
  if FOHOSWindowList = nil then Exit;
  { AWinControl is really an HWND: the pointer stored in TWinControl.Handle,
    which for this backend is the TOHOSWindowInfo itself.  Comparing it against
    the TOHOSWindowInfo.WinControl field instead (as this used to do) can never
    match, which made every BackendInvalidateRect / BackendGetWindowSize call
    fail silently - nothing ever repainted after the first frame. }
  for I := 0 to FOHOSWindowList.Count - 1 do
    if Pointer(FOHOSWindowList[I]) = AWinControl then
      Exit(TOHOSWindowInfo(FOHOSWindowList[I]));
end;

function TCDWidgetSet.OHOSSendWheelMsg(ATarget: TControl; AX, AY,
  ADelta: Integer; AHorizontal: Boolean): Boolean;
var
  Mess: TLMMouseEvent;
begin
  Result := False;
  if ATarget = nil then Exit;
  { LCLMessageGlue 只有竖滚轮那一个封装，而且坐标参数是 SmallInt；两条消息
    都自己构造，横轴（触控板、Shift+滚轮）才能走同一条路。TControl 在
    WMMouseHWheel 里转成 DoMouseWheelHorz。 }
  FillChar(Mess, SizeOf(Mess), 0);
  if AHorizontal then Mess.Msg := LM_MOUSEHWHEEL else Mess.Msg := LM_MOUSEWHEEL;
  Mess.X := AX;
  Mess.Y := AY;
  Mess.WheelDelta := ADelta;
  Mess.State := [];
  { DeliverMessage 返回 Message.Result：控件（或 OnMouseWheel 处理器）收下时
    WMMouseWheel 才把它置 1。 }
  Result := DeliverMessage(ATarget, Mess) <> 0;
end;

procedure TCDWidgetSet.OHOSHandleWheel(AX, AY: Single; ADelta: Integer;
  AHorizontal: Boolean);
{ 滚轮。坐标与 OHOSHandlePointer 同一套：AX/AY 是 surface 坐标，先减去当前
  窗体的绘制偏移换成窗口图像坐标（含菜单条），命中测试与 FormPosToControlPos
  都吃这个空间。 }
var
  CurForm: TCDNonNativeForm;
  BaseForm: TOHOSWindowInfo;
  IsPopup: Boolean;
  X, Y, Step: LongInt;
  Target: TWinControl;
  C: TControl;
  Scrolled: TScrollingWinControl;
  P: TPoint;
begin
  if ADelta = 0 then Exit;
  CurForm := GetCurrentForm();
  if (CurForm = nil) or (CurForm.LCLForm = nil) then Exit;
  X := Round(AX);
  Y := Round(AY);

  BaseForm := nil;
  if (FOHOSWindowList <> nil) and (FOHOSWindowList.Count > 0) then
    BaseForm := TOHOSWindowInfo(FOHOSWindowList[0]);
  IsPopup := (BaseForm <> nil) and (CurForm <> TCDNonNativeForm(BaseForm));
  if (FOHOSWindowList <> nil) and (FOHOSWindowList.Count > 1) and IsPopup then
  begin
    Dec(X, TOHOSWindowInfo(CurForm).DrawLeft);
    Dec(Y, TOHOSWindowInfo(CurForm).DrawTop);
  end;

  { 菜单条是窗口装饰，不是内容：滚轮在上面没有意义。 }
  if (CurForm.MenuHeight > 0) and (Y >= 0) and (Y < CurForm.MenuHeight) then Exit;
  if (X < 0) or (Y < 0)
     or (X >= CurForm.LCLForm.Width) or (Y >= CurForm.LCLForm.Height) then Exit;

  { Shift+滚轮转横向这里先不做：OHOS 侧的 Shift 状态还没有跟踪
    （OHOSHandlePointer 传的是空集合），判断条件永远是 False。等键盘修饰键
    状态接进来再打开。 }

  Target := FindControlWhichReceivedEvent(CurForm.LCLForm, CurForm.Children,
    X, Y);
  if Target = nil then Target := CurForm.LCLForm;
  P := FormPosToControlPos(Target, X, Y);
  if OHOSSendWheelMsg(Target, P.X, P.Y, ADelta, AHorizontal) then
  begin
    OHOSPaintAllPending;
    Exit;
  end;

  { 没人消费。TControl.WMMouseWheel 在 DoMouseWheel 返回 False 之后只调
    inherited，到 TWinControl 就到头了 —— LCL 不会把滚轮冒泡给父控件。原生
    widgetset 不需要这一层（GTK/Qt 的视口在自己的控件内部滚），CustomDrawn
    没有原生视口，所以滚在 TScrollBox 的子控件上（或它自己的宿主滚动条上，
    那条也没有滚轮处理）会被直接丢掉。这里向上找最近的滚动容器自己滚。 }
  C := Target;
  while (C <> nil) and (not (C is TScrollingWinControl)) do
    C := C.Parent;
  if C = nil then Exit;
  Scrolled := TScrollingWinControl(C);
  Step := Mouse.WheelScrollLines;
  if Step <= 0 then Step := 3;
  Step := Step * 16;              { 默认 96dpi 下大约 WheelScrollLines 行 }
  if ADelta > 0 then Step := -Step;  { 向上滚 = 内容往回走 }
  if AHorizontal then
    Scrolled.HorzScrollBar.Position := Scrolled.HorzScrollBar.Position + Step
  else
    Scrolled.VertScrollBar.Position := Scrolled.VertScrollBar.Position + Step;
  OHOSPaintAllPending;
end;

procedure TCDWidgetSet.OHOSHandlePointer(AAction, AId: LongInt; AX, AY: Single);
var
  CurForm: TCDNonNativeForm;
  BaseForm: TOHOSWindowInfo;
  IsPopup, lHandled: Boolean;
  X, Y, SurfX, SurfY: LongInt;
  I: Integer;
begin
  CurForm := GetCurrentForm();
  if CurForm = nil then Exit;
  X := Round(AX);
  Y := Round(AY);

  { A press outside an open drop-down closes it, and that press goes no
    further - the same thing a native menu does. The generic "the press is
    outside the window it hit" test further below cannot do this job: a
    drop-down is a small window, so hit testing at any other place returns the
    form underneath, and the test then compared the press with *that* form's
    bounds and never fired. Whether a drop-down closed at all depended on
    where the finger landed, which is exactly how it behaved. }
  if (AAction = OHOS_MOUSE_ACTION_DOWN) and CDClosePopupFormsOutside(X, Y) then
  begin
    { The menu bar keeps the entry that opened the drop-down highlighted; with
      the drop-down gone the highlight has to go too, and this press will not
      reach the code below that normally clears it. }
    OHOSClearMenuHover;
    { 隐藏下拉窗口后不再强制所有窗口整幅重画：合成器通过 LastRect 记录了它
      上一帧的合成矩形，隐藏即被算进脏区域，主窗体只在那一块重画并恢复
      内容 —— 旧行为（整幅 MarkFullDirty）由脏区域路径替代。 }
    OHOSPaintAllPending;
    Exit;
  end;

  { OHOS 窗口管理：标题栏拖动 / 缩放边带 / 关闭按钮 / 点击置顶。

    必须在所有坐标换算之前做：框画在窗口图像四周，区域判定用的是 surface
    坐标（与 CDOhosDrawWindowFrame 同一组 DrawLeft/DrawTop）；再往下 X/Y 就
    被换成"当前窗体客户区"坐标了。处理过的动作 lHandled = True，下面的
    控件树分发、菜单条与"点外关弹窗"逻辑全部让路。点击置顶改写 CurForm
    （var 参数），随后的换算自然按新窗口取偏移。 }
  lHandled := False;
  if CurForm <> nil then
    OHOSWindowFrameInput(AAction, CurForm, X, Y, lHandled);

  { 弹出式窗口（下拉列表 / 菜单 / 对话框）有自己的 Left/Top，而 CustomDrawn
    的命中测试与坐标传递都按"当前窗体的客户区"来算。不减掉这个偏移，点在下
    拉列表上的触摸会落到列表下方，永远选不中任何一项。 }
  BaseForm := nil;
  if (FOHOSWindowList <> nil) and (FOHOSWindowList.Count > 0) then
    BaseForm := TOHOSWindowInfo(FOHOSWindowList[0]);
  IsPopup := (BaseForm <> nil) and (CurForm <> TCDNonNativeForm(BaseForm));
  if (FOHOSWindowList <> nil) and (FOHOSWindowList.Count > 1)
    and IsPopup
    and (CurForm.LCLForm <> nil) then
  begin
    { Window-local coordinates for the popup, surface coordinates for the
      menu bar of the form underneath it.  The offsets are the ones the last
      composite used, not the live LCL values. }
    SurfX := X + TOHOSWindowInfo(CurForm).DrawLeft;
    SurfY := Y + TOHOSWindowInfo(CurForm).DrawTop;
    Dec(X, TOHOSWindowInfo(CurForm).DrawLeft);
    Dec(Y, TOHOSWindowInfo(CurForm).DrawTop);
  end
  else
  begin
    SurfX := X;
    SurfY := Y;
  end;

  { The menu strip is non-client area: a press there opens the entry's
    drop-down (or just highlights it) and never reaches the control tree.
    drop-down (or just highlights it) and never reaches the control tree.

    It belongs to the window the pointer is over - which is not necessarily
    FOHOSWindowList[0]. The report designer is a *second* window on top of the
    main form, so testing the base form's strip (height 0) never matched and
    the strip was dead. X/Y are window-local here, the same space the strip is
    painted in. Window-frame handling above has priority: a managed window
    with a menu is being dragged, not opening a menu entry. }
  if (not lHandled) and (CurForm <> nil) and (CurForm.MenuHeight > 0)
    and (Y >= 0) and (Y < CurForm.MenuHeight) then
  begin
    case AAction of
      OHOS_MOUSE_ACTION_DOWN:
        lHandled := CDMenuBarMouseDown(CurForm, X, Y);
      OHOS_MOUSE_ACTION_UP:
        lHandled := CDMenuBarMouseUp(CurForm, X, Y);
      OHOS_MOUSE_ACTION_MOVE:
        lHandled := CDMenuBarMouseMove(CurForm, X, Y);
    end;
  end;

  { A press or a move outside the strip drops the highlight the strip keeps on
    the entry whose drop-down was last opened. The hover index is only
    refreshed from events inside the strip, so once the pointer left it - and
    the drop-down swallowed the following events - the entry stayed lit for the
    rest of the session. }
  if (CurForm <> nil) and (CurForm.MenuHoverIndex >= 0)
    and ((CurForm.MenuHeight <= 0) or (Y < 0) or (Y >= CurForm.MenuHeight)) then
  begin
    CurForm.MenuHoverIndex := -1;
    if CurForm.LCLForm <> nil then
      CurForm.LCLForm.Invalidate;
  end;

  { Menus and drop-downs are modal: a press outside the open popup dismisses
    it. Without this a menu stayed on screen until an entry was picked.
    只对真正的弹出式窗口生效 —— 受管窗口（无模式窗体）即使在框外的局部
    坐标（标题栏 Y<0 之类）也绝不能被这里隐藏，它们的框动作在上面已经
    吞掉了。 }
  if (not lHandled) and IsPopup and (AAction = OHOS_MOUSE_ACTION_DOWN)
    and ((CurForm.LCLForm = nil)
      or CDOhosIsPopupForm(CurForm.LCLForm))
    and ((X < 0) or (Y < 0)
      or (X >= CurForm.LCLForm.Width) or (Y >= CurForm.LCLForm.Height)) then
  begin
    CurForm.LCLForm.Hide;
    CurForm := BaseForm;
    if CurForm = nil then
    begin
      OHOSPaintAllPending;
      Exit;
    end;
    X := SurfX;
    Y := SurfY;
  end;

  { No Exit in any branch above: the flush at the bottom has to run for every
    event, especially for the press that just opened a drop-down. }
  { 控件树命中测试（FindControlWhichReceivedEvent / Region.Rect）与
    FormPosToControlPos 都工作在"窗口图像坐标"（含顶部菜单条，渲染时
    BaseWindowOrg 已 Inc(MenuHeight)），所以这里必须保持图像坐标分发。
    曾经在这里 Dec(Y, MenuHeight) 换成客户区坐标 —— 与上面两处的坐标空间
    各错开一个菜单条高度，结果是唯一带菜单的窗体（报表设计器）上所有控件
    都够不着：工具栏第一排被当成菜单条上方的空白，Close 永远点不中。
    菜单条自身的点击在上面用图像坐标单独处理，不经过这里。 }
  if not lHandled then
    case AAction of
      OHOS_MOUSE_ACTION_DOWN:
        CallbackMouseDown(CurForm, X, Y, mbLeft, []);
      OHOS_MOUSE_ACTION_MOVE:
        CallbackMouseMove(CurForm, X, Y, []);
      OHOS_MOUSE_ACTION_UP:
        CallbackMouseUp(CurForm, X, Y, mbLeft, []);
    end;
end;

{ OHOS 窗口管理：标题栏拖动 / 缩放边带 / 关闭按钮 / 点击置顶。

  在 OHOSHandlePointer 的客户区分发之前调用。所有区域判定都用 surface 坐标
  与上一次合成记录的 DrawLeft/DrawTop —— 与画框（CDOhosDrawWindowFrame）是
  同一组数字，手指按到什么就是什么。看过的区域：

    标题栏     按下开始拖动，MOVE 更新 LCLForm 的 Left/Top 后整幅重合成
    关闭按钮   走 TCustomForm.Close（模态窗体转成 mrCancel，普通窗体走
               OnCloseQuery / Hide，与 LCL 语义一致）
    边带       仅 bsSizeable：8 个方向（四边 + 四角），按住边框缩放
    客户区     点击置顶：把命中的受管窗口排到合成序列最上并接管输入

  模态期间（fsModal）点击其它窗口不改变焦点 —— 与应用级模态一致。主窗体
  永远留在 FOHOSWindowList 第 0 位，点击置顶只移动 1..Count-1 的项。 }
procedure TCDWidgetSet.OHOSWindowFrameInput(AAction: LongInt;
  var ACurForm: TCDNonNativeForm; AX, AY: Integer; out AHandled: Boolean);
var
  WI, W, Base: TOHOSWindowInfo;
  I, NewL, NewT, NewW, NewH, DX, DY: Integer;
  lModal, lHoverChanged, lNewHover: Boolean;
  CR: TRect;
begin
  AHandled := False;
  if (FOHOSWindowList = nil) or (FOHOSWindowList.Count = 0) then Exit;
  Base := TOHOSWindowInfo(FOHOSWindowList[0]);
  if Base = nil then Exit;

  { 关闭按钮悬停：指针落在受管窗口的关闭按钮上时点亮红底，移开复原。
    只在状态变化时请求重画；MOVE 时立即合成一帧，不必等下一次刷新。
    拖动标题栏/缩放框期间不跟踪（FDragWI <> nil）。 }
  if FDragWI = nil then
  begin
    lHoverChanged := False;
    for I := 1 to FOHOSWindowList.Count - 1 do
    begin
      WI := TOHOSWindowInfo(FOHOSWindowList[I]);
      if (WI = nil) or (WI.LCLForm = nil) then Continue;
      lNewHover := WI.Visible and (not WI.Maximized)
        and CDOhosIsManagedWindow(WI.LCLForm)
        and (CDOhosFrameZoneAt(WI, AX, AY) = CDOhzClose);
      if lNewHover <> WI.CloseBtnHover then
      begin
        WI.CloseBtnHover := lNewHover;
        WI.PendingDraw := True;
        Base.PendingDraw := True;
        lHoverChanged := True;
      end;
    end;
    if lHoverChanged and (AAction = OHOS_MOUSE_ACTION_MOVE) then
      OHOSPaintAllPending;
  end;

  if AAction = OHOS_MOUSE_ACTION_DOWN then
  begin
    { 1) 命中当前受管窗口的框区域？主窗体（第 0 项）是应用的根 surface，永远
        不参与框命中，否则它自己的四边会被当成缩放带；弹出式窗口（下拉/菜单）
        有自己的"点外关闭"逻辑，也不在这里处理。 }
    if (ACurForm <> nil) and (ACurForm <> TCDNonNativeForm(Base))
      and CDOhosIsManagedWindow(ACurForm.LCLForm) then
    begin
      case CDOhosFrameZoneAt(ACurForm, AX, AY) of
        CDOhzClose:
          begin
            ACurForm.LCLForm.Close;
            AHandled := True;
            { Close 可能已经藏掉/释放了窗口并换掉当前窗体。 }
            ACurForm := GetCurrentForm();
            Exit;
          end;
        CDOhzTitle:
          begin
            FDragWI := ACurForm;
            { 旧快照可能已经过期（主窗体内容改过），本次拖动重新生成 }
            if ACurForm is TOHOSWindowInfo then
              TOHOSWindowInfo(ACurForm).DropBackup;
            FDragZone := CDOhzTitle;
            FDragOffX := AX - ACurForm.DrawLeft;
            FDragOffY := AY - ACurForm.DrawTop;
            AHandled := True;
            Exit;
          end;
        CDOhzLeft..CDOhzBottomRight:
          begin
            FDragWI := ACurForm;
            FDragZone := CDOhosFrameZoneAt(ACurForm, AX, AY);
            FDragOrig := Rect(ACurForm.LCLForm.Left, ACurForm.LCLForm.Top,
              ACurForm.LCLForm.Left + ACurForm.LCLForm.Width,
              ACurForm.LCLForm.Top + ACurForm.LCLForm.Height);
            FDragOffX := AX;
            FDragOffY := AY;
            AHandled := True;
            Exit;
          end;
      end;
    end;

    { 2) 点击置顶（仅无模态时生效 —— 模态对话框开着时，点击它后面的窗口
        不能把输入焦点偷走；下拉/菜单打开时也不参与）。命中点所在的最上层
        受管窗口提到最前，并成为输入焦点窗口。 }
    lModal := (ACurForm <> nil) and (ACurForm.LCLForm <> nil)
      and (fsModal in ACurForm.LCLForm.FormState);
    W := nil;
    if not lModal then
    begin
      for I := FOHOSWindowList.Count - 1 downto 1 do
      begin
        WI := TOHOSWindowInfo(FOHOSWindowList[I]);
        if (WI = nil) or (not WI.Visible) or (WI.LCLForm = nil) then Continue;
        if not CDOhosIsManagedWindow(WI.LCLForm) then Continue;
        if WI.Maximized then Continue;
        { 扫描矩形要包含缩放 grab 带（frameRect 外侧 8px）：只按 frameRect
          判定的话，按在边缘带上的那一指永远落空，缩放就只在贴着边框内侧
          1px 的窄缝里才可能触发。 }
        CR := CDOhosFrameRect(WI);
        InflateRect(CR, CDOhosGrabWidth, CDOhosGrabWidth);
        if PtInRect(CR, Point(AX, AY)) then
        begin
          W := WI;
          Break;
        end;
      end;
      if W = nil then
      begin
        { 点在所有受管窗口之外：若当前窗体是普通受管窗口（无模式窗口盖着
          主窗体的情形），主窗体拿回输入焦点。 }
        if (ACurForm <> TCDNonNativeForm(Base))
          and CDOhosIsManagedWindow(ACurForm.LCLForm) then
          W := Base;
      end;
      if (W <> nil) and (W <> ACurForm) then
      begin
        I := FOHOSWindowList.IndexOf(W);
        { 主窗体永远留在第 0 位：合成循环从这里开始，移走会破坏整个模型。 }
        if I >= 1 then
          FOHOSWindowList.Move(I, FOHOSWindowList.Count - 1);
        ShowForm(W);
        ACurForm := W;
        { Z 序变了：主窗体缓冲必须整幅重画，再按新顺序合成。 }
        Base.MarkFullDirty;
        Base.PendingDraw := True;
        OHOSPaintAllPending;
      end;

      { 3) 这次按下落在刚命中的受管窗口的标题栏 / 关闭钮 / 缩放带上：顺带
          执行框动作并吞掉事件。必须吞掉 —— 坐标换算会把标题栏映射成窗口
          局部 Y<0，下面的"弹窗外按下即关闭"逻辑会把窗口整个隐藏掉。 }
      if (W <> nil) and (W <> Base) and (not W.Maximized)
        and CDOhosIsManagedWindow(W.LCLForm) then
      begin
        case CDOhosFrameZoneAt(W, AX, AY) of
          CDOhzClose:
            begin
              W.LCLForm.Close;
              AHandled := True;
              ACurForm := GetCurrentForm();
              Exit;
            end;
          CDOhzTitle:
            begin
              FDragWI := W;
              if W is TOHOSWindowInfo then
                TOHOSWindowInfo(W).DropBackup;
              FDragZone := CDOhzTitle;
              FDragOffX := AX - W.DrawLeft;
              FDragOffY := AY - W.DrawTop;
              AHandled := True;
              Exit;
            end;
          CDOhzLeft..CDOhzBottomRight:
            begin
              FDragWI := W;
              FDragZone := CDOhosFrameZoneAt(W, AX, AY);
              FDragOrig := Rect(W.LCLForm.Left, W.LCLForm.Top,
                W.LCLForm.Left + W.LCLForm.Width,
                W.LCLForm.Top + W.LCLForm.Height);
              FDragOffX := AX;
              FDragOffY := AY;
              AHandled := True;
              Exit;
            end;
        end;
        { 客户区命中：置顶完成即可，事件继续走客户区分发（转换块用新
          CurForm 的 DrawLeft/DrawTop），这样窗口里的控件一次点击就响应。 }
      end;
    end;
    { DOWN 分支到此结束，后面的 MOVE/UP 段与它无关。 }
  end;

  if AAction = OHOS_MOUSE_ACTION_MOVE then
  begin
    if FDragWI = nil then Exit;
    if FDragWI.LCLForm = nil then
    begin
      FDragWI := nil;
      FDragZone := CDOhzNone;
      Exit;
    end;
    if FDragZone = CDOhzTitle then
    begin
      NewL := AX - FDragOffX;
      NewT := AY - FDragOffY;
      { 标题栏始终留在 surface 里。 }
      if NewT < CDOhosTitleHeight + CDOhosFrameBorder then
        NewT := CDOhosTitleHeight + CDOhosFrameBorder;
      if NewT > Base.Height - CDOhosTitleHeight - 40 then
        NewT := Base.Height - CDOhosTitleHeight - 40;
      if NewL < 0 then NewL := 0;
      if NewL > Base.Width - 80 then NewL := Base.Width - 80;
      if (FDragWI.LCLForm.Left <> NewL) or (FDragWI.LCLForm.Top <> NewT) then
      begin
        FDragWI.LCLForm.SetBounds(NewL, NewT,
          FDragWI.LCLForm.Width, FDragWI.LCLForm.Height);
        { 纯移动：窗口图像内容不变，跳过 LCL 重画，直接把旧像素合成到新
          位置。旧框区域的恢复交给合成器的 LastRect 脏矩形计算。 }
        TOHOSWindowInfo(FDragWI).MovedOnly := True;
        TOHOSWindowInfo(FDragWI).PendingDraw := True;
        Base.PendingDraw := True;
        OHOSPaintAllPending;
      end;
      AHandled := True;
      Exit;
    end;
    { 缩放：以按下时的矩形为基准，按命中的边/角施加位移。 }
    DX := AX - FDragOffX;
    DY := AY - FDragOffY;
    NewL := FDragOrig.Left;
    NewT := FDragOrig.Top;
    NewW := FDragOrig.Right - FDragOrig.Left;
    NewH := FDragOrig.Bottom - FDragOrig.Top;
    case FDragZone of
      CDOhzLeft, CDOhzTopLeft, CDOhzBottomLeft:
        begin
          NewL := NewL + DX;
          NewW := NewW - DX;
        end;
      CDOhzRight, CDOhzTopRight, CDOhzBottomRight:
        NewW := NewW + DX;
    end;
    case FDragZone of
      CDOhzTop, CDOhzTopLeft, CDOhzTopRight:
        begin
          NewT := NewT + DY;
          NewH := NewH - DY;
        end;
      CDOhzBottom, CDOhzBottomLeft, CDOhzBottomRight:
        NewH := NewH + DY;
    end;
    if NewW < CDOhosMinWinWidth then
    begin
      if NewL <> FDragOrig.Left then
        NewL := NewL + (NewW - CDOhosMinWinWidth);
      NewW := CDOhosMinWinWidth;
    end;
    if NewH < CDOhosMinWinHeight then
    begin
      if NewT <> FDragOrig.Top then
        NewT := NewT + (NewH - CDOhosMinWinHeight);
      NewH := CDOhosMinWinHeight;
    end;
    if NewT < CDOhosTitleHeight + CDOhosFrameBorder then
      NewT := CDOhosTitleHeight + CDOhosFrameBorder;
    if (NewW <> FDragWI.LCLForm.Width) or (NewH <> FDragWI.LCLForm.Height)
      or (NewL <> FDragWI.LCLForm.Left) or (NewT <> FDragWI.LCLForm.Top) then
    begin
      FDragWI.LCLForm.SetBounds(NewL, NewT, NewW, NewH);
      { 缩放：内容要按新尺寸重画（不能跳过），但主窗体只在旧框 ∪ 新框的
        脏区域内重画，不再整幅。 }
      TOHOSWindowInfo(FDragWI).PendingDraw := True;
      Base.PendingDraw := True;
      OHOSPaintAllPending;
    end;
    AHandled := True;
    Exit;
  end;

  if AAction = OHOS_MOUSE_ACTION_UP then
  begin
    if FDragWI <> nil then
    begin
      FDragWI := nil;
      FDragZone := CDOhzNone;
      AHandled := True;
    end;
  end;
end;

procedure TCDWidgetSet.OHOSResizeWindows(AWidth, AHeight: LongInt);
var
  WI: TOHOSWindowInfo;
begin
  if (FOHOSWindowList = nil) or (FOHOSWindowList.Count = 0) then Exit;
  { 只跟随主窗体：弹出式窗口按自身尺寸渲染，再合成到主窗体上。把它们也拉
    成 Surface 大小会让下拉列表铺满整屏。 }
  WI := TOHOSWindowInfo(FOHOSWindowList[0]);
  WI.SetSize(AWidth, AHeight);
end;

procedure OHOSSyncChildControls(AList: TFPList); forward;

procedure OHOSSyncOneControl(CDW: TCDWinControl);
var
  W, H: Integer;
  I: Integer;
begin
  if (CDW = nil) or (CDW.WinControl = nil) then Exit;

  if CDW.CDControl <> nil then
  begin
    W := CDW.WinControl.ClientWidth;
    H := CDW.WinControl.ClientHeight;
    if (W > 0) and (H > 0)
      and ((CDW.CDControl.Width <> W) or (CDW.CDControl.Height <> H)) then
    begin
      CDW.CDControl.Align := alNone;
      CDW.CDControl.SetBounds(0, 0, W, H);
    end;
  end;

  { 递归：控件可以嵌套（面板里的日历、分组框里的单选钮…）。只同步顶层
    子控件的话，嵌套的注入控件永远停在注入那一刻的默认尺寸上（日历是
    220x190），于是 LCL 侧明明是 600x450，画出来的内容却挤在左上角一小块 ——
    看起来就是"格子太小、字压在一起"。 }
  if CDW.Children <> nil then
    for I := 0 to CDW.Children.Count - 1 do
      OHOSSyncOneControl(TCDWinControl(CDW.Children[I]));
end;

procedure OHOSSyncChildControls(AList: TFPList);
var
  I: Integer;
begin
  if AList = nil then Exit;
  for I := 0 to AList.Count - 1 do
    OHOSSyncOneControl(TCDWinControl(AList[I]));
end;

procedure OHOSSyncInjectedControls(AWI: TOHOSWindowInfo);
begin
  { CustomDrawn mirrors native LCL controls with an injected "CD control"
    (TCDIntfButton and friends).  The mirror is injected when the control is
    first shown, and if the LCL control is resized afterwards the mirror keeps
    its old - often the default 75px - width.  That makes the control both paint
    too small and fail the "is the pointer inside?" test, so clicks are ignored.
    LCL does not re-align it for us, so re-sync here, once per frame. }
  if AWI = nil then Exit;
  OHOSSyncChildControls(AWI.Children);
end;

procedure TCDWidgetSet.OHOSMarkBaseDirty;
var
  WI: TOHOSWindowInfo;
begin
  if (FOHOSWindowList = nil) or (FOHOSWindowList.Count = 0) then Exit;
  WI := TOHOSWindowInfo(FOHOSWindowList[0]);
  if WI = nil then Exit;
  WI.MarkFullDirty;
  WI.PendingDraw := True;
end;

procedure TCDWidgetSet.OHOSClearMenuHover;
var
  I: Integer;
  WI: TOHOSWindowInfo;
begin
  if FOHOSWindowList = nil then Exit;
  for I := 0 to FOHOSWindowList.Count - 1 do
  begin
    WI := TOHOSWindowInfo(FOHOSWindowList[I]);
    if (WI = nil) or (WI.LCLForm = nil) then Continue;
    if WI.MenuHoverIndex >= 0 then
    begin
      WI.MenuHoverIndex := -1;
      WI.LCLForm.Invalidate;
    end;
  end;
end;

function TCDWidgetSet.OHOSPaintAllPending: Integer;
var
  I: Integer;
  WI, Base: TOHOSWindowInfo;
  AnyPending: Boolean;
  { 脏区域合成（多窗口路径）。 }
  lVis: array of Boolean;
  lRect: array of TRect;
  lRedraw: array of Boolean;
  lTmp: TRect;
  Damage: TRect;
  DamageValid: Boolean;
  lChanged: Boolean;
  lArea: Int64;
  TFrame: QWord;
  PrevRect, NewRect: TRect;
  lUnion: TRect;
  lOK: Boolean;

  { 把 surface 矩形 R 并进本轮脏区域（裁剪到 surface 内）。 }
  procedure AddDamage(const R: TRect);
  var
    C: TRect;
  begin
    C := Rect(0, 0, Base.Width, Base.Height);
    if not IntersectRect(C, C, R) then Exit;
    if DamageValid then
      UnionRect(Damage, Damage, C)
    else
    begin
      Damage := C;
      DamageValid := True;
    end;
  end;

  procedure LogPerf(const APath: string; AStart: QWord);
  begin
    if not OHOSPerfLog then Exit;
    OHOSLogMsg('LclPerf', Format(
      '%s total=%dms render=%dms(formpaint=%d child=%d) present=%dms' +
      '(req=%d copy=%d flush=%d) wins=%d full=%s dmg=%dx%d',
      [APath, LongInt(GetTickCount64 - AStart), OHOSPerfRenderMS,
       OHOSPerfFormPaintMS, OHOSPerfChildMS,
       OHOSPerfPresentMS, OHOSPerfReqMS, OHOSPerfCopyMS, OHOSPerfFlushMS,
       FOHOSWindowList.Count,
       BoolToStr(Base.FullDirty, True),
       Damage.Right - Damage.Left, Damage.Bottom - Damage.Top]));
  end;

begin
  Result := 0;
  if (FOHOSWindowList = nil) or (FOHOSWindowList.Count = 0) then Exit;

  { 数组第 0 项永远是主窗体（它先被创建），其余都是弹出式窗口：下拉列表、
    菜单、对话框。 }
  Base := TOHOSWindowInfo(FOHOSWindowList[0]);

  AnyPending := False;
  for I := 0 to FOHOSWindowList.Count - 1 do
    if TOHOSWindowInfo(FOHOSWindowList[I]).PendingDraw then
    begin
      AnyPending := True;
      Break;
    end;
  if not AnyPending then Exit;

  TFrame := GetTickCount64;
  OHOSPerfRenderMS := 0;
  OHOSPerfPresentMS := 0;
  OHOSPerfReqMS := 0;
  OHOSPerfCopyMS := 0;
  OHOSPerfFlushMS := 0;
  OHOSPerfFormPaintMS := 0;
  OHOSPerfChildMS := 0;

  { 0) 拖动标题栏的纯移动快路径。

     只有主窗体 + 一个受管窗口时才用：把上一帧留下的背景快照贴回旧位置、
     再把窗口贴到新位置，完全跳过 LCL 控件树重画。实测 640x420 窗口拖动
     从 46ms/帧（LMPaint 28ms 画标签 + 子控件 4ms + 提交 6ms）降到 3ms 左右。

     条件里要求 LastRect = BackupRect：快照必须是这个窗口"冻结"的那块背景。
     快照由普通合成路径在窗口重画时刷新（见下方 SaveBackup），所以拖动第一
     帧仍走普通路径，之后再进这里。 }
  if (FOHOSWindowList.Count = 2) and (not Base.FullDirty) and (Base.Image <> nil)
    and Base.AllBuffersSynced then
  begin
    WI := TOHOSWindowInfo(FOHOSWindowList[1]);
    if (WI <> nil) and WI.Visible and (WI.LCLForm <> nil) and WI.MovedOnly
      and WI.BackupValid and WI.HasLastRect
      and (WI.LastRect.Left = WI.BackupRect.Left)
      and (WI.LastRect.Top = WI.BackupRect.Top)
      and (WI.LastRect.Right = WI.BackupRect.Right)
      and (WI.LastRect.Bottom = WI.BackupRect.Bottom) then
    begin
      PrevRect := WI.LastRect;

      WI.DrawLeft := WI.LCLForm.Left;
      WI.DrawTop := WI.LCLForm.Top;
      if WI.DrawLeft < 0 then WI.DrawLeft := 0;
      if WI.DrawTop < 0 then WI.DrawTop := 0;
      CDOhosAdjustFramePos(WI, Base.Width, Base.Height);
      NewRect := CDOhosFrameRect(WI);

      WI.RestoreBackup(Base.Image);
      { 快照内容必须跟着窗口位置走：在旧位置恢复完背景后，立刻在新位置
        重新裁剪一份干净背景（此时窗口还没贴上去）。少了这一步，下一帧
        会把最初那一块背景贴到挪动后的位置，屏幕上留下斜向拖影。 }
      WI.SaveBackup(Base.Image, NewRect);
      CDOhosDrawWindowFrame(Base, WI);
      Base.CompositeFrom(WI.Image, WI.DrawLeft, WI.DrawTop);

      Damage := PrevRect;
      UnionRect(Damage, Damage, NewRect);
      Base.SetRenderClip(Damage);
      if Base.Present then Result := 1;

      WI.SetLastRect(NewRect);
      WI.MovedOnly := False;
      WI.PendingDraw := False;
      Base.PendingDraw := False;
      LogPerf('move', TFrame);
      Exit;
    end;
  end;

  { 0b) 拖动边框缩放的纯几何快路径。

     缩放只改窗口几何：窗口自己必须重画（内容区尺寸变了），但**主窗体不必**
     重画 —— 它被窗口压住那块正好是背景快照的内容，贴回来即可。实测主窗体
     LMPaint 30ms、窗口 13ms，走这条路径只剩窗口那 13ms。

     前提是主窗体本轮没有自己的真实损坏（滚动、输入等）：只要它的 dirty 完全
     落在 旧框 ∪ 新框 之内，那块像素要么由快照恢复、要么随后被窗口覆盖。 }
  if (FOHOSWindowList.Count = 2) and (FDragZone in [CDOhzLeft..CDOhzBottomRight])
    and (not Base.FullDirty) and (Base.Image <> nil) and Base.AllBuffersSynced then
  begin
    WI := TOHOSWindowInfo(FOHOSWindowList[1]);
    if (WI <> nil) and WI.Visible and (WI.LCLForm <> nil) and WI.BackupValid then
    begin
      { 缩放会走 TOHOSWindowInfo.SetSize 清掉 LastRect（内容尺寸已变，旧矩形
        不再适用），所以旧矩形改从背景快照的矩形取 —— 它就是上一帧合成过的
        那个框。 }
      if WI.HasLastRect then
        PrevRect := WI.LastRect
      else
        PrevRect := WI.BackupRect;

      WI.DrawLeft := WI.LCLForm.Left;
      WI.DrawTop := WI.LCLForm.Top;
      if WI.DrawLeft < 0 then WI.DrawLeft := 0;
      if WI.DrawTop < 0 then WI.DrawTop := 0;
      CDOhosAdjustFramePos(WI, Base.Width, Base.Height);
      NewRect := CDOhosFrameRect(WI);

      lUnion := PrevRect;
      UnionRect(lUnion, lUnion, NewRect);
      lOK := True;
      if Base.PendingDraw and Base.HasDirtyRect then
      begin
        lOK := IntersectRect(lTmp, Base.DirtyRect, lUnion);
        if lOK then
          lOK := (lTmp.Left <= Base.DirtyRect.Left) and (lTmp.Top <= Base.DirtyRect.Top)
            and (lTmp.Right >= Base.DirtyRect.Right) and (lTmp.Bottom >= Base.DirtyRect.Bottom);
      end;

      if lOK then
      begin
        WI.RestoreBackup(Base.Image);
        try
          OHOSSyncInjectedControls(WI);
          WI.Render;
        except
          on E: Exception do
            OHOSLogMsg('PaintErr', Format('resize %s: %s', [E.ClassName, E.Message]));
        end;
        { 注意顺序：先取新位置的干净背景，再把窗口贴上去。 }
        WI.SaveBackup(Base.Image, NewRect);
        CDOhosDrawWindowFrame(Base, WI);
        Base.CompositeFrom(WI.Image, WI.DrawLeft, WI.DrawTop);

        Base.SetRenderClip(lUnion);
        if Base.Present then Result := 1;
        LogPerf('resize', TFrame);

        WI.SetLastRect(NewRect);
        WI.MovedOnly := False;
        WI.PendingDraw := False;
        Base.PendingDraw := False;
        Exit;
      end;
    end;
  end;

  { 1) 只有一个窗口（主窗体）：直接送它的缓冲，保留局部刷新快路径。 }
  if FOHOSWindowList.Count = 1 then
  begin
    try
      OHOSSyncInjectedControls(Base);
      Base.Render;
    except
      on E: Exception do
        OHOSLogMsg('PaintErr', Format('base %s: %s', [E.ClassName, E.Message]));
    end;
    if Base.Present then Result := 1;
    LogPerf('single', TFrame);
    Exit;
  end;

  { 2) 多窗口：脏区域合成。

     之前只要有多窗口就强制主窗体整幅重画 + 整幅合成 + 整屏提交 —— 拖动
     一个 640x420 的窗口，每帧要重画 1920x864 的 LCL 控件树三遍（主窗体 +
     窗口自身 + 合成），SurfaceQueue 很快被喂满。现在：

       a) 每个窗口记录上一帧的合成矩形（含框）。本帧矩形变化（移动/缩放/
          显示/隐藏）或内容重画的窗口，其新旧矩形都算脏；
       b) 主窗体自身的损坏矩形也算脏；
       c) 与脏区域相交的其它可见窗口必须跟着整块重画 —— 合成是整块覆盖、
          不做逐像素裁剪，主窗体在脏区域内的重画会擦掉压在上面的窗口像素，
          上面的窗口不重画就会留下洞；连锁直到不动点；
       d) 主窗体只在脏区域内重画（Render 的 CDOhosClipRect 机制本来就支持），
          相交窗口按 Z 序整块重画，最后只提交脏矩形。
       e) 脏区域超过六成屏面、或主窗体全幅损坏（首帧 / Z 序重排 / 最大化
          窗口重画）时退回整幅路径，一次到位更便宜。 }
  SetLength(lVis, FOHOSWindowList.Count);
  SetLength(lRect, FOHOSWindowList.Count);
  SetLength(lRedraw, FOHOSWindowList.Count);
  DamageValid := False;
  Damage := Rect(0, 0, 0, 0);

  for I := 0 to FOHOSWindowList.Count - 1 do
  begin
    lVis[I] := False;
    lRect[I] := Rect(0, 0, 0, 0);
    lRedraw[I] := False;
  end;

  for I := 1 to FOHOSWindowList.Count - 1 do
  begin
    WI := TOHOSWindowInfo(FOHOSWindowList[I]);
    if WI = nil then Continue;
    lVis[I] := (WI.Image <> nil) and WI.Visible and (WI.LCLForm <> nil);
    if not lVis[I] then Continue;
    { 每帧都从 LCL 重新读取位置：窗口可能被 SetBounds/拖动移动过。负值钳到
      surface 内，受管窗口再钳一次保证框完整 —— 旧实现在合成循环里做的正是
      这两步，提前到脏矩形计算之前，绘制、命中测试、脏矩形用的都是同一组值。 }
    WI.DrawLeft := WI.LCLForm.Left;
    WI.DrawTop := WI.LCLForm.Top;
    if WI.DrawLeft < 0 then WI.DrawLeft := 0;
    if WI.DrawTop < 0 then WI.DrawTop := 0;
    CDOhosAdjustFramePos(WI, Base.Width, Base.Height);
    if CDOhosIsManagedWindow(WI.LCLForm) and (not WI.Maximized) then
      lRect[I] := CDOhosFrameRect(WI)
    else
      lRect[I] := Rect(WI.DrawLeft, WI.DrawTop,
        WI.DrawLeft + WI.Image.Width, WI.DrawTop + WI.Image.Height);
    if WI.PendingDraw then
    begin
      lRedraw[I] := True;
      { 内容重画：像素可能在窗口矩形内任何位置变化。 }
      AddDamage(lRect[I]);
    end;
    if not WI.HasLastRect then
      lRedraw[I] := True;
  end;

  for I := 1 to FOHOSWindowList.Count - 1 do
  begin
    WI := TOHOSWindowInfo(FOHOSWindowList[I]);
    if WI = nil then Continue;
    { 上一帧的合成位置空出来了（移动/缩放/隐藏）：主窗体内容必须恢复。 }
    if WI.HasLastRect and ((not lVis[I]) or
        (lRect[I].Left <> WI.LastRect.Left) or
        (lRect[I].Top <> WI.LastRect.Top) or
        (lRect[I].Right <> WI.LastRect.Right) or
        (lRect[I].Bottom <> WI.LastRect.Bottom)) then
    begin
      AddDamage(WI.LastRect);
      if lVis[I] then lRedraw[I] := True;
    end;
  end;

  { 主窗体自身的损坏矩形（LCL Invalidate）。主窗体带 FullDirty 时必须把整幅
    屏面算进脏区域：否则在"主窗体 + 至少一个隐藏窗口"（例如主菜单弹出过一次
    之后，下拉窗体关掉但对象仍在 FOHOSWindowList 里）时，本函数会因 DamageValid
    为 False 走下面的"没有可见变化"提前退出，只清 PendingDraw 而不提交，且
    FullDirty 一直留着让后续 AddDirtyRect 全部被吞 —— 主窗体从此再也不刷新，
    表现为关闭对话框/子窗体后画面停在残影上，整个界面看起来卡死。 }
  if Base.PendingDraw and Base.FullDirty then
    AddDamage(Rect(0, 0, Base.Width, Base.Height))
  else if Base.PendingDraw and Base.HasDirtyRect then
    AddDamage(Base.DirtyRect);

  { 连锁：与脏区域相交但未列入重画的窗口必须跟着整块重画。 }
  repeat
    lChanged := False;
    for I := 1 to FOHOSWindowList.Count - 1 do
      if lVis[I] and (not lRedraw[I]) then
      begin
        lTmp := Rect(0, 0, 0, 0);
        if IntersectRect(lTmp, lRect[I], Damage) then
        begin
          lRedraw[I] := True;
          AddDamage(lRect[I]);
          lChanged := True;
        end;
      end;
  until not lChanged;

  { 没有任何可见变化：清掉标志即可（只有不可见的窗口在 pending）。 }
  if not DamageValid then
  begin
    for I := 0 to FOHOSWindowList.Count - 1 do
      if TOHOSWindowInfo(FOHOSWindowList[I]) <> nil then
        TOHOSWindowInfo(FOHOSWindowList[I]).PendingDraw := False;
    Exit;
  end;

  lArea := Int64(Base.Width) * Base.Height;

  if (not Base.FullDirty) and
     (Int64(Damage.Right - Damage.Left) * (Damage.Bottom - Damage.Top) * 10
       < lArea * 6) then
  begin
    { 2a) 脏区域路径。 }
    { 主窗体的渲染裁剪 = 脏区域（base 自身 dirty ⊆ Damage），同时同步各
      旋转缓冲的欠账矩形。 }
    Base.SetRenderClip(Damage);

    for I := 0 to FOHOSWindowList.Count - 1 do
    begin
      WI := TOHOSWindowInfo(FOHOSWindowList[I]);
      if (WI = nil) or (not WI.PendingDraw) then Continue;
      if (I >= 1) and ((not lVis[I]) or WI.MovedOnly) then
      begin
        { 不可见窗口不需要像素；纯移动的窗口图像内容未变，跳过昂贵的
          LCL 重画，直接把旧像素合成到新位置。 }
        if not lVis[I] then
          WI.PendingDraw := False;
        Continue;
      end;
      try
        OHOSSyncInjectedControls(WI);
        WI.Render;
      except
        on E: Exception do
          OHOSLogMsg('PaintErr', Format('i=%d %s: %s', [I, E.ClassName, E.Message]));
      end;
    end;

    for I := 1 to FOHOSWindowList.Count - 1 do
    begin
      WI := TOHOSWindowInfo(FOHOSWindowList[I]);
      if WI = nil then Continue;
      if not lVis[I] then
      begin
        if WI.HasLastRect then WI.ClearLastRect;
        if WI.PendingDraw then WI.PendingDraw := False;
        Continue;
      end;
      if lRedraw[I] then
      begin
        if OHOSPerfLog then
          OHOSLogMsg('LclWin2', Format('dirty i=%d "%s" img=%dx%d draw=%d,%d rect=%d,%d,%d,%d damage=%d,%d,%d,%d base=%dx%d',
            [I, WI.LCLForm.Caption, WI.Image.Width, WI.Image.Height,
             WI.DrawLeft, WI.DrawTop,
             lRect[I].Left, lRect[I].Top, lRect[I].Right, lRect[I].Bottom,
             Damage.Left, Damage.Top, Damage.Right, Damage.Bottom,
             Base.Image.Width, Base.Image.Height]));
        { 合成之前把这块背景留下：拖动标题栏的后续帧直接把它贴回旧位置，
          主窗体不用再重画一次（见下面的 move-only 快路径）。此刻 Base.Image
          在 lRect[I] 区域里是主窗体自己的像素，正好是背景。 }
        if CDOhosIsManagedWindow(WI.LCLForm) then
          WI.SaveBackup(Base.Image, lRect[I]);
        if CDOhosIsManagedWindow(WI.LCLForm) and (not WI.Maximized) then
          CDOhosDrawWindowFrame(Base, WI);
        Base.CompositeFrom(WI.Image, WI.DrawLeft, WI.DrawTop);
      end;
      WI.SetLastRect(lRect[I]);
      WI.MovedOnly := False;
      WI.PendingDraw := False;
    end;

    { 只提交脏矩形：Present 按 SetRenderClip 同步进缓冲状态的欠账区域拷贝。 }
    if Base.Present then Result := 1;
    LogPerf('dirty', TFrame);
    Base.PendingDraw := False;
    Exit;
  end;

  { 2b) 全幅路径（旧行为）：脏区域过大或主窗体全幅损坏。 }
  Base.MarkFullDirty;

  for I := 0 to FOHOSWindowList.Count - 1 do
  begin
    WI := TOHOSWindowInfo(FOHOSWindowList[I]);
    if not WI.PendingDraw then Continue;
    try
      OHOSSyncInjectedControls(WI);
      WI.Render;
    except
      on E: Exception do
        OHOSLogMsg('PaintErr', Format('i=%d %s: %s', [I, E.ClassName, E.Message]));
    end;
  end;

  for I := 1 to FOHOSWindowList.Count - 1 do
  begin
    WI := TOHOSWindowInfo(FOHOSWindowList[I]);
    if (WI = nil) or (WI.Image = nil) or (not WI.Visible) then
    begin
      if (WI <> nil) and WI.HasLastRect then WI.ClearLastRect;
      if (WI <> nil) and WI.PendingDraw then WI.PendingDraw := False;
      Continue;
    end;
    if WI.LCLForm = nil then Continue;
    if OHOSPerfLog then
      OHOSLogMsg('LclWin', Format('full i=%d "%s" img=%dx%d draw=%d,%d rect=%d,%d,%d,%d lcl=%dx%d base=%dx%d',
        [I, WI.LCLForm.Caption, WI.Image.Width, WI.Image.Height, WI.DrawLeft, WI.DrawTop,
         lRect[I].Left, lRect[I].Top, lRect[I].Right, lRect[I].Bottom,
         WI.LCLForm.Width, WI.LCLForm.Height,
         Base.Image.Width, Base.Image.Height]));
    if CDOhosIsManagedWindow(WI.LCLForm) then
      WI.SaveBackup(Base.Image, lRect[I]);
    if CDOhosIsManagedWindow(WI.LCLForm) and (not WI.Maximized) then
      CDOhosDrawWindowFrame(Base, WI);
    Base.CompositeFrom(WI.Image, WI.DrawLeft, WI.DrawTop);
    WI.SetLastRect(lRect[I]);
    WI.MovedOnly := False;
    WI.PendingDraw := False;
  end;

  Base.MarkFullDirty;
  if Base.Present then Result := 1;
  LogPerf('full', TFrame);
  Base.PendingDraw := False;
end;

procedure TCDWidgetSet.AppRun(const ALoop: TApplicationMainLoop);
begin
  { ALoop is TApplication.RunLoop: it repeats HandleMessage until the app
    terminates, and HandleMessage already calls our AppProcessMessages (which
    drains events and paints).  So never wrap it in another loop and never
    expect it to return. }
  if Assigned(ALoop) then ALoop;
end;

procedure TCDWidgetSet.AppProcessMessages;
begin
  { Execute methods queued by TThread.Synchronize() on the main thread.
    Without this, a worker thread calling Synchronize() blocks forever. }
  CheckSynchronize();
  { Deliver PostMessage / cross-thread SendMessage requests. }
  CDDrainWindowMessages;
  { Events arrive on the ArkTS/NAPI thread and are queued by the app shell.
    Drain them here on the LCL thread to keep all LCL calls single-threaded. }
  if Assigned(OHOSProcessExternalEvents) then
    OHOSProcessExternalEvents;
  { LCL timers (caret blink etc.) are polled here. }
  OHOSDispatchTimers;
  { Flush pending CustomDrawn backbuffers.  AppProcessMessages is guaranteed to
    be called by the LCL message pump even when our AppRun override is
    bypassed, so this keeps the surface in sync. }
  OHOSPaintAllPending;
end;

procedure TCDWidgetSet.AppWaitMessage;
begin
  { Application.Idle(true) ends up here when there is nothing to do.  Without a
    real wait the LCL loop spins a core at 100% and starves the compositor.
    Sleep() is NOT usable here (it returns immediately on this RTL), fpSelect
    with an empty fd set is the portable way to pause.  Keep the slice short:
    it is also the worst case latency for an input event. }
  OHOSDelayMS(10);
end;

procedure TCDWidgetSet.AppTerminate;
begin
  FOHOSTerminating := True;
end;

procedure TCDWidgetSet.AppMinimize;
begin
end;

procedure TCDWidgetSet.AppRestore;
begin
end;

procedure TCDWidgetSet.AppBringToFront;
begin
end;

procedure TCDWidgetSet.AppSetIcon(const Small, Big: HICON);
begin
end;

procedure TCDWidgetSet.AppSetTitle(const ATitle: string);
begin
end;

procedure TCDWidgetSet.AppSetVisible(const AVisible: Boolean);
begin
end;

function TCDWidgetSet.AppRemoveStayOnTopFlags(const ASystemTopAlso: Boolean): Boolean;
begin
  Result := False;
end;

function TCDWidgetSet.AppRestoreStayOnTopFlags(const ASystemTopAlso: Boolean): Boolean;
begin
  Result := False;
end;

procedure TCDWidgetSet.AppSetMainFormOnTaskBar(const DoSet: Boolean);
begin
end;

function TCDWidgetSet.GetAppHandle: TLCLHandle;
begin
  Result := 0;
end;

type
  { One LCL timer.  The backend has no timer thread, so timers are polled from
    AppProcessMessages; NextTick is an absolute GetTickCount64 value. }
  POHOSTimer = ^TOHOSTimer;
  TOHOSTimer = record
    Interval: Integer;
    NextTick: QWord;
    Proc: TWSTimerProc;
  end;

function TCDWidgetSet.CreateTimer(Interval: Integer; TimerFunc: TWSTimerProc): TLCLHandle;
var
  T: POHOSTimer;
begin
  { Returning 0 here (as this used to) makes TCustomTimer.UpdateTimer raise
    EOutOfResources('No timers available').  TCustomEdit and TCustomMemo create
    a caret-blink timer as soon as they are focused, so the whole form would
    fail to build. }
  New(T);
  T^.Interval := Interval;
  if T^.Interval < 1 then T^.Interval := 1;
  T^.NextTick := GetTickCount64 + QWord(T^.Interval);
  T^.Proc := TimerFunc;
  if FOHOSTimers = nil then FOHOSTimers := TFPList.Create;
  FOHOSTimers.Add(T);
  Result := TLCLHandle(T);
end;

function TCDWidgetSet.DestroyTimer(TimerHandle: TLCLHandle): Boolean;
var
  I: Integer;
  T: POHOSTimer;
begin
  Result := False;
  if (FOHOSTimers = nil) or (TimerHandle = 0) then Exit;
  for I := 0 to FOHOSTimers.Count - 1 do
    if TLCLHandle(FOHOSTimers[I]) = TimerHandle then
    begin
      T := POHOSTimer(FOHOSTimers[I]);
      FOHOSTimers.Delete(I);
      Dispose(T);
      Exit(True);
    end;
end;

procedure TCDWidgetSet.OHOSDispatchTimers;
var
  I: Integer;
  T: POHOSTimer;
  Now_: QWord;
  Snapshot: array of POHOSTimer;
begin
  if (FOHOSTimers = nil) or (FOHOSTimers.Count = 0) then Exit;
  { The callbacks may create or destroy timers, so walk a snapshot and verify
    each entry still exists before invoking it. }
  Now_ := GetTickCount64;
  SetLength(Snapshot, FOHOSTimers.Count);
  for I := 0 to FOHOSTimers.Count - 1 do
    Snapshot[I] := POHOSTimer(FOHOSTimers[I]);

  for I := 0 to High(Snapshot) do
  begin
    T := Snapshot[I];
    if (T = nil) or (FOHOSTimers.IndexOf(T) < 0) then Continue;
    if Now_ >= T^.NextTick then
    begin
      T^.NextTick := Now_ + QWord(T^.Interval);
      if Assigned(T^.Proc) then
        T^.Proc();
    end;
  end;
end;

{ ---------------------------------------------------------------------------
  Window state

  HarmonyOS hands the app one XComponent surface and nothing else: there is no
  window manager, no title bar and no border to drag. TCustomForm.Show still
  calls ShowWindow(Handle, ShowCommands[WindowState]) (customform.inc), and up
  to now that call fell through to TWidgetSet.ShowWindow, which just returns
  False - so a form whose LFM says "WindowState = wsMaximized" (the report
  designer does) stayed at its design-time 1683x1505, with the desktop control
  gallery showing around it on PC mode.

  "Maximized" therefore means two things here, and both are needed:
    * grow the window image to the whole surface, otherwise Present() blits a
      small picture into one corner;
    * move the LCL form itself, because the compositor positions every window
      with LCLForm.Left/Top and OHOSHandlePointer translates pointer coordinates
      with the very same numbers. Resizing the image without moving the LCL form
      would draw a full-screen frame and keep routing touches as if it were
      still a 1683x1505 window at (-11,-11).
  Going through lForm.SetBounds does both: the LCL copies Left/Top/Width/Height
  and then calls TCDWSCustomForm.SetBounds, which resizes the image (and fills
  the menu strip in, since AHeight here is the window height, not the client
  height).
  --------------------------------------------------------------------------- }
function TCDWidgetSet.ShowWindow(hWnd: HWND; nCmdShow: Integer): Boolean;
var
  WI: TOHOSWindowInfo;
  lForm: TCustomForm;
  W, H: Integer;
begin
  Result := False;
  WI := OHOSFindWindowInfo(Pointer(hWnd));
  if WI = nil then Exit;
  lForm := WI.LCLForm;

  case nCmdShow of
    { SW_MAXIMIZE is the same value (3), so only one label may appear here.
      SW_SHOWFULLSCREEN shares the branch: there is no window manager on
      HarmonyOS, "fullscreen" and "maximized" both mean "cover the whole
      XComponent surface with no title strip". }
    SW_SHOWMAXIMIZED, SW_SHOWFULLSCREEN:
      begin
        W := Integer(OHOSWindowWidth);
        H := Integer(OHOSWindowHeight);
        if (W <= 0) or (H <= 0) then
        begin
          { No surface size reported yet (early startup). Fall back to the
            LCL's idea of the screen; if even that is empty there is nothing
            sensible to do. }
          W := Screen.Width;
          H := Screen.Height;
        end;
        if (W <= 0) or (H <= 0) then Exit;
        Result := True;
        { 最大化窗口铺满 surface：不画标题栏、不参与拖动/缩放/置顶。 }
        WI.Maximized := True;
        if lForm <> nil then
          lForm.SetBounds(0, 0, W, H)
        else
          WI.SetSize(W, H);
      end;

    SW_RESTORE, SW_SHOWNORMAL:
      begin
        Result := True;
        if lForm = nil then
        begin
          WI.Maximized := False;
          Exit;
        end;
        { 只有"确实处于最大化"的窗口才需要还原成 Restored*。

          原先这里只要 RestoredWidth > 0 就无脑 SetBounds(Restored*)。
          但 TCustomForm.AfterConstruction 会为每个新建窗体记录一次
          Restored*，普通对话框（InputBox 等）创建时还没算位置，记录下来的
          是 (0,0,W,H)；而 TCustomForm.Show 每次都会调用
          ShowWindow(Handle, SW_SHOWNORMAL)，于是所有新弹出的对话框刚
          摆好的屏幕居中坐标立刻被这个分支改回 (0,0)，表现为弹窗总是贴在
          左上角。非最大化窗口的 SW_SHOWNORMAL 不应改动位置/尺寸。 }
        if WI.Maximized then
        begin
          WI.Maximized := False;
          if (lForm.RestoredWidth > 0) and (lForm.RestoredHeight > 0) then
            lForm.SetBounds(lForm.RestoredLeft, lForm.RestoredTop,
              lForm.RestoredWidth, lForm.RestoredHeight);
        end;
      end;

    SW_SHOW, SW_SHOWNOACTIVATE, SW_SHOWNA:
      { Showing a window is already handled by DoShowHide; the flag itself
        carries no geometry. }
      Result := True;
  end;
end;
