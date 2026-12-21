{
  LCL OHOS Widgetset
  Author: 秋风(QQ:315795176)
  HarmonyOS-only LCL widgetset derived from Lazarus CustomDrawn.
  Android / Cocoa / Win32 / X11 platform code has been removed.
}
{ customdrawnwinapi_ohos.inc - OHOS platform implementations of LCLIntf.

  Wayland-equivalent pattern: fonts come from the FreeType drawer (no native
  text API), so most methods stay as inherited CustomDrawn implementations.
  Only the OHOS-specific geometry and server metrics are supplied here.
}

{$ifndef CD_UseNativeText}
const
  { TrueType faces shipped with HarmonyOS.  All of them use glyf outlines,
    which is what the bundled EasyLazFreeType engine understands (it cannot
    parse CFF/OTTO outlines).  The Simplified Chinese face also carries a
    complete Latin set, so it doubles as the universal default. }
  OHOSFontFiles: array[0..2] of string = (
    '/system/fonts/HarmonyOS_Sans_SC.ttf',
    '/system/fonts/HarmonyOS_Sans_TC.ttf',
    '/system/fonts/HarmonyOS_Sans.ttf');

function OHOSPickFontFile: string;
var
  I: Integer;
begin
  for I := Low(OHOSFontFiles) to High(OHOSFontFiles) do
    if FileExists(OHOSFontFiles[I]) then
      Exit(OHOSFontFiles[I]);
  Result := '';
end;
{$endif}

{ ---------------------------------------------------------------------------
  Text rendering for the CustomDrawn drawers.

  The drawers position text with GDI semantics (Y = top of the text box) and
  hand it to CDTextOutSafe, which calls CDWLTextOutProc when it is installed.
  TLazCanvas itself cannot rasterise text, so without this callback every
  custom drawn caption (buttons, check boxes, group boxes, tabs) comes out
  blank.
  --------------------------------------------------------------------------- }

function CDOhosFontAscent(const AFontPath: string; APointSize: Integer): Integer;
var
  F: TFreeTypeFont;
begin
  Result := 0;
  if (AFontPath = '') or (APointSize <= 0) then Exit;
  F := TFreeTypeFont.Create;
  try
    F.Name := AFontPath;
    F.SizeInPoints := APointSize;
    F.Hinted := False;
    F.ClearType := False;
    F.Quality := grqHighQuality;
    Result := Round(F.Ascent);
  finally
    F.Free;
  end;
end;

function CDOhosCaptionMiddle(APixelHeight: Integer): Integer;
var
  LF: TLogFont;
  FontPath: string;
  F: TFreeTypeFont;
begin
  Result := 0;
  if APixelHeight <= 0 then Exit;
  FillChar(LF, SizeOf(LF), 0);
  LF.lfHeight := -APixelHeight;
  StrPCopy(LF.lfFaceName, 'default');
  FontPath := CDWidgetSet.BackendGetFontPath(LF, '');
  if FontPath = '' then Exit;
  F := TFreeTypeFont.Create;
  try
    F.Name := FontPath;
    F.SizeInPoints := MulDiv(APixelHeight, 72, 96);
    F.Hinted := False;
    F.ClearType := False;
    F.Quality := grqHighQuality;
    Result := Round(F.TextHeight('Wg')) div 2;
  finally
    F.Free;
  end;
end;

procedure CDOhosTextOut(ACanvas: TFPCustomCanvas; X, Y: Integer; const S: string);
var
  LC: TLazCanvas;
  FontPath: string;
  PointSize: Integer;
  LF: TLogFont;
  F: TFreeTypeFont;
  D: TIntfFreeTypeDrawer;
  C: TFPColor;
begin
  if not (ACanvas is TLazCanvas) then
  begin
    ACanvas.TextOut(X, Y, S);
    Exit;
  end;
  LC := TLazCanvas(ACanvas);
  if (S = '') or (LC.Image = nil) then Exit;

  FontPath := '';
  PointSize := 0;
  if LC.Font <> nil then
  begin
    FontPath := LC.Font.Name;
    PointSize := Abs(LC.Font.Size);
  end;
  if PointSize <= 0 then PointSize := 10;
  if (FontPath = '') or (LowerCase(ExtractFileExt(FontPath)) <> '.ttf') then
  begin
    FillChar(LF, SizeOf(LF), 0);
    LF.lfHeight := -PointSize;
    StrPCopy(LF.lfFaceName, 'default');
    FontPath := CDWidgetSet.BackendGetFontPath(LF, '');
  end;
  if FontPath = '' then
  begin
    LC.TextOut(X, Y, S);
    Exit;
  end;

  { Convert the GDI top-of-text-box coordinate the drawers pass into the
    baseline this rasteriser expects. }
  Inc(Y, CDOhosFontAscent(FontPath, PointSize));

  if LC.Font <> nil then
    C := LC.Font.FPColor
  else
    C := colBlack;

  F := TFreeTypeFont.Create;
  try
    F.Name := FontPath;
    F.SizeInPoints := PointSize;
    F.Hinted := False;
    F.ClearType := False;
    F.Quality := grqHighQuality;
    D := TIntfFreeTypeDrawer.Create(TLazIntfImage(LC.Image));
    try
      D.DrawText(S, F, X, Y, C);
    finally
      D.Free;
    end;
  finally
    F.Free;
  end;
end;

function TCDWidgetSet.BackendGetClientBounds(handle: HWND; var ARect: TRect): Boolean;
var
  WI: TOHOSWindowInfo;
begin
  WI := OHOSFindWindowInfo(Pointer(handle));
  if WI = nil then Exit(False);
  ARect := Rect(0, 0, WI.Width, WI.Height);
  Result := True;
end;

function TCDWidgetSet.BackendGetWindowSize(Handle: HWND; var Width, Height: Integer): Boolean;
var
  WI: TOHOSWindowInfo;
begin
  WI := OHOSFindWindowInfo(Pointer(handle));
  if WI = nil then Exit(False);
  Width := WI.Width;
  Height := WI.Height;
  Result := True;
end;

function TCDWidgetSet.BackendGetWindowRelativePosition(Handle: HWND;
  var Left, Top: Integer): Boolean;
begin
  Left := 0;
  Top := 0;
  Result := True;
end;

function TCDWidgetSet.BackendInvalidateRect(aHandle: HWND; Rect: PRect;
  bErase: Boolean): Boolean;
var
  WI: TOHOSWindowInfo;
  lObject: TObject;
  lForm: TCustomForm;
  Direct: Boolean;
  lCDW: TCDWinControl;
  R: TRect;
  P: TPoint;
begin
  Result := False;
  if aHandle = 0 then Exit;

  lCDW := nil;
  WI := OHOSFindWindowInfo(Pointer(aHandle));
  Direct := WI <> nil;
  if WI = nil then
  begin
    { Not a form handle: TCDWSWinControl.Invalidate passes the *control* handle
      here, and CustomDrawn repaints whole forms, so resolve the owning form.
      Without this every control-level Invalidate was silently dropped and the
      surface never refreshed after a click. }
    lObject := TObject(aHandle);
    if lObject is TCDWinControl then
    begin
      lCDW := TCDWinControl(lObject);
      lForm := Forms.GetParentForm(lCDW.WinControl, False);
      if lForm <> nil then
        WI := OHOSFindWindowInfo(Pointer(lForm.Handle));
    end;
  end;

  if WI = nil then Exit;
  WI.PendingDraw := True;
  if Direct then
  begin
    { The form itself: its rectangle is already in form coordinates.  A nil
      rectangle means "the whole client area". }
    if Rect <> nil then
      WI.AddDirtyRect(Rect^)
    else
      WI.MarkFullDirty;
  end
  else if lCDW <> nil then
  begin
    { Control level invalidation: the rectangle is control-local.  Map it to
      form coordinates through the control's own position so that, for example,
      selecting a grid row repaints that grid only instead of the whole form.
      Region.Rect is not reliable here - it is nil until the control has been
      painted once. }
    P := FindControlPositionRelativeToTheForm(lCDW.WinControl);
    if Rect <> nil then
    begin
      R.Left := Rect^.Left + P.X;
      R.Top := Rect^.Top + P.Y;
      R.Right := Rect^.Right + P.X;
      R.Bottom := Rect^.Bottom + P.Y;
    end
    else
    begin
      R.Left := P.X;
      R.Top := P.Y;
      R.Right := P.X + lCDW.WinControl.Width;
      R.Bottom := P.Y + lCDW.WinControl.Height;
    end;
    WI.AddDirtyRect(R);
  end
  else
    WI.MarkFullDirty;
  Result := True;
end;

function TCDWidgetSet.GetDeviceCaps(DC: HDC; Index: Integer): Integer;
const
  DESKTOPHORZRES = 118;
  DESKTOPVERTRES = 117;
begin
  case Index of
    LOGPIXELSX, LOGPIXELSY: Result := 96;
    DESKTOPHORZRES: Result := OHOSWindowWidth;
    DESKTOPVERTRES: Result := OHOSWindowHeight;
  else
    Result := 0;
  end;
end;

function TCDWidgetSet.GetSystemMetrics(nIndex: Integer): Integer;
begin
  case nIndex of
    SM_CXSCREEN: Result := OHOSWindowWidth;
    SM_CYSCREEN: Result := OHOSWindowHeight;
    { TStringGrid 用这两项从客户区里扣掉滚动条占的宽度/高度，值必须和
      TCDScrollBars.CreateBar 里设的厚度一致，否则表格会画到滚动条下面。 }
    SM_CXVSCROLL: Result := CDScale(16);
    SM_CYHSCROLL: Result := CDScale(16);
  else
    Result := 0;
  end;
end;

function TCDWidgetSet.GetKeyState(nVirtKey: Integer): Smallint;
begin
  Result := 0;
end;

function TCDWidgetSet.BackendGetFontPath(const LogFont: TLogFont;
  const LongFontName: string): string;
begin
  { The CustomDrawn FreeType drawer has no font substitution engine here, so
    every family request resolves to the same system face.  Returning an empty
    string is NOT an option: TFreeTypeFont.LoadFace would then try to look the
    empty name up in a nil collection and crash with SIGSEGV@0 while laying out
    the first piece of text. }
  Result := OHOSPickFontFile;
end;

function TCDWidgetSet.ClientToScreen(Handle: HWND; var P: TPoint): Boolean;
begin
  Result := False;
end;

function TCDWidgetSet.ClipboardGetData(ClipboardType: TClipboardType;
  FormatID: TClipboardFormat; Stream: TStream): Boolean;
begin
  Result := False;
end;

function TCDWidgetSet.ClipboardGetOwnerShip(ClipboardType: TClipboardType;
  OnRequestProc: TClipboardRequestEvent; FormatCount: integer;
  Formats: PClipboardFormat): Boolean;
begin
  Result := False;
end;

procedure TCDWidgetSet.BackendListFontPaths(var AFontPaths: TStringList;
  var AFontList: THashedStringList);
begin
  if AFontPaths = nil then AFontPaths := TStringList.Create;
  if AFontList = nil then AFontList := THashedStringList.Create;

  { /system/fonts holds several hundred files, some larger than 20 MB, and
    FontsScanForTTF would open every single one of them during startup.  Only
    register the handful of TrueType faces we actually want to expose; the full
    names are the ones the HarmonyOS font config uses. }
  if FileExists(OHOSFontFiles[0]) then
    AFontList.Add('HarmonyOS Sans SC=' + OHOSFontFiles[0]);
  if FileExists(OHOSFontFiles[1]) then
    AFontList.Add('HarmonyOS Sans TC=' + OHOSFontFiles[1]);
  if FileExists(OHOSFontFiles[2]) then
    AFontList.Add('HarmonyOS Sans=' + OHOSFontFiles[2]);
  { A non-zero AFontPaths.Count stops GenericAppInit from scanning again. }
  AFontPaths.Add('/system/fonts/');
end;

function TCDWidgetSet.EnumFontFamiliesEx(DC: HDC; lpLogFont: PLogFont;
  Callback: FontEnumExProc; Lparam: LParam; Flags: dword): LongInt;
begin
  Result := 0;
end;

function TCDWidgetSet.GetCursorPos(var lpPoint: TPoint): Boolean;
begin
  lpPoint := Point(0, 0);
  Result := True;
end;

function TCDWidgetSet.MessageBox(hWnd: HWND; lpText, lpCaption: PChar;
  uType: Cardinal): Integer;
begin
  Result := 0;
end;

function TCDWidgetSet.ScreenToClient(Handle: HWND; var P: TPoint): Integer;
begin
  Result := 0;
end;

function TCDWidgetSet.BackendSetFocus(hWnd: HWND): HWND;
begin
  Result := 0;
end;

{ ---------------------------------------------------------------------------
  Non-client scrollbars (TStringGrid / TTreeView / TCustomGrid ...)

  These LCL clients do not own a TControlScrollBar; they ask the widgetset:
  SetScrollInfo(range/page/pos) + ShowScrollBar(SB_HORZ/SB_VERT/SB_BOTH).
  customdrawn has no native non-client area, so TCDScrollBars materialises a
  pair of LCL TScrollBar children inside the control and keeps them in sync.
  The bridge existed in customdrawnproc but nothing ever called it, which is
  why grids came out with no scrollbars at all.
  --------------------------------------------------------------------------- }

{ Guard against re-entry: ApplyParams below sets Min/Max/Position on the child
  TScrollBar, and those setters call right back into SetScrollInfo -- for the
  bar itself. Without this the first grid scrollbar would spawn scrollbars
  forever. }
var
  CDScrollInfoBusy: Boolean = False;

function TCDWidgetSet.SetScrollInfo(Handle: HWND; SBStyle: Integer;
  ScrollInfo: TScrollInfo; bRedraw: Boolean): Integer;
var
  lSvc: TCDScrollBars;
  lBar: TScrollBar;
begin
  Result := 0;
  if (Handle = 0) or CDScrollInfoBusy then Exit;
  { A TScrollBar must never get scrollbars of its own -- LCL resends
    SetScrollInfo for the bars this bridge creates. }
  if (TCDBaseControl(Handle) is TCDWinControl) and
     (TCDWinControl(Handle).CDControl is TCDScrollBar) then Exit;
  lSvc := GetOrCreateScrollBars(Handle);
  if lSvc = nil then Exit;
  CDScrollInfoBusy := True;
  try
    lSvc.StoreParams(SBStyle, ScrollInfo);
  finally
    CDScrollInfoBusy := False;
  end;
  { LCL's TControlScrollBar.SetPosition uses our return value as its
    authoritative FPosition. The host TScrollBar clamps Position to a
    transient layout Max (sometimes 16), which dragged LCL back and made
    both axes unable to reach the end. LCL has already clamped nPos to its
    own Range, so echo it back like a native SetScrollInfo. }
  if (ScrollInfo.fMask and SIF_POS) <> 0 then
    Result := ScrollInfo.nPos
  else
  begin
    lBar := lSvc.GetBar(SBStyle);
    if lBar <> nil then Result := lBar.Position;
  end;
end;

function TCDWidgetSet.GetScrollInfo(Handle: HWND; BarFlag: Integer;
  var ScrollInfo: TScrollInfo): Boolean;
var
  lSvc: TCDScrollBars;
begin
  Result := False;
  if Handle = 0 then Exit;
  lSvc := FindScrollBars(Handle);
  if lSvc = nil then Exit;
  lSvc.ReadParams(BarFlag, ScrollInfo);
  Result := True;
end;

function TCDWidgetSet.ShowScrollBar(Handle: HWND; wBar: Integer;
  bShow: Boolean): Boolean;
var
  lSvc: TCDScrollBars;
begin
  Result := False;
  if Handle = 0 then Exit;
  { SB_CTL / SB_BOTH and the two kinds are the only ones LCL sends here. }
  if not (wBar in [SB_HORZ, SB_VERT, SB_BOTH]) then Exit;
  lSvc := GetOrCreateScrollBars(Handle);
  if lSvc = nil then Exit;
  lSvc.SetVisibility(wBar, bShow);
  Result := True;
end;
