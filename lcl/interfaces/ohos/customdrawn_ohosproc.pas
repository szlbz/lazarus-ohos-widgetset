{
  LCL OHOS Widgetset
  Author: 秋风(QQ:315795176)
  HarmonyOS-only LCL widgetset derived from Lazarus CustomDrawn.
  Android / Cocoa / Win32 / X11 platform code has been removed.
}
{ customdrawn_ohosproc.pas - OHOS widgetset window state.

  Follows the Wayland backend pattern: one instance per form, stored directly
  in AWinControl.Handle. It owns:

  * the OHNativeWindow obtained from the XComponent surface callback
  * the CustomDrawn form backbuffer (inherited TCDForm.Image / Canvas)
  * the request -> paint -> flush cycle against the OHOS BufferQueue

  Reference: OpenHarmony NDK external_window.h / native_buffer.h
}
unit customdrawn_ohosproc;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, ctypes, BaseUnix, GraphType, fpimage, IntfGraphics,
  lazcanvas, lazregions, Controls, Forms, customdrawnproc, ohoscore;

type
  { Per-buffer damage bookkeeping.

    BufferQueue hands out several buffers in rotation, and a flush only writes
    the rectangle it was given.  A single shared damage rectangle is therefore
    not enough: the frame that showed a popup / drop-down list went into one
    buffer, the next frame (small damage, e.g. a caret blink) went into another
    one, and that second buffer never received the list -- so the screen
    alternates between "list present" and "list absent" every frame.  That is
    the constant flicker, and the same mechanism is what made a closed
    drop-down list appear to linger.

    So every buffer remembers what it still owes: a pending rectangle, or
    "everything" for a buffer that was never written.  Present copies that
    union, not just this frame's rectangle. }
  TOHOSBufferState = record
    Fd: LongInt;
    Full: Boolean;
    HasDirty: Boolean;
    Dirty: TRect;
    { mmap 缓存：每帧 mmap 8MB 再 munmap，写入时每一页都触发一次缺页，
      实测光这一项就让 FlushBuffer 阶段每帧花 17~26ms（真正拷 6.6MB 只要
      2~3ms）。映射按 fd 缓存，只在窗口销毁时释放。 }
    MapPtr: Pointer;
    MapLen: PtrUInt;
  end;
  POHOSBufferState = ^TOHOSBufferState;

  { The LCL CustomDrawn widgetset stores this pointer in TWinControl.Handle.
    Two things are then done with that handle by the generic CustomDrawn code:

      1) TCDWidgetSet.SetProp casts it to TCDBaseControl and touches Props[],
         so the object must at least derive from TCDBaseControl.
      2) TCDWidgetSet.GetDC casts it to TCDForm and reads .Canvas to obtain the
         form DC, and RenderForm() casts it to TCDForm to read ScrollY and
         LCLForm.

    Both constraints are satisfied only by deriving from TCDForm (this is
    exactly what the X11 backend does with TX11WindowInfo = class(TCDForm)).
    Deriving from TCDWinControl instead makes GetDC fall through to the
    ScreenDC fallback, which produced
      EOutOfResources: Error creating device context for .TDemoForm

    Deriving from TCDNonNativeForm (a TCDForm descendant) additionally makes
    this object the "non native form" that the input code dispatches through:
    CustomDrawn's mouse helpers all start from GetCurrentForm(), which is only
    set by ShowForm(), and the object must be registered with
    AddFormWithCDHandle().  Without that every pointer event was dropped. }
  TOHOSWindowInfo = class(TCDNonNativeForm)
  private
    FNativeWindow: OHNativeWindow;
    FWidth, FHeight: LongInt;
    FPendingDraw: Boolean;
    { Damage tracking.  FDirty is in form (surface) pixels; FFullDirty means
      "everything changed", which also covers the very first frame and any
      resize, when the target buffer contents cannot be trusted. }
    FDirty: TRect;
    FDirtyValid: Boolean;
    FFullDirty: Boolean;
    { Surface rectangle (including the window frame, when there is one) the
      window was composited at during the last frame.  Used by the dirty-region
      compositor: when this rect changes - move, resize, show, hide - the old
      area has to be damaged so the base form's own pixels are restored there. }
    FLastRect: TRect;
    FHasLastRect: Boolean;
    { Set by the title-bar drag: the window only moved, its image content is
      unchanged, so the (expensive) LCL render can be skipped entirely. }
    FMovedOnly: Boolean;
    { What each buffer in the rotation still owes.  See TOHOSBufferState. }
    FBuffers: array[0..7] of TOHOSBufferState;
    FBufferCount: Integer;

    { 拖动期间的背景快照（见 SaveBackup）。 }
    FBackup: TLazIntfImage;
    FBackupValid: Boolean;
    FBackupRect: TRect;
    function BufferState(AFd: LongInt; ACreate: Boolean): POHOSBufferState;
    procedure DropBuffer;
  public
    constructor Create(AWinControl: TWinControl; AWindow: OHNativeWindow;
      AWidth, AHeight: LongInt);
    destructor Destroy; override;

    property NativeWindow: OHNativeWindow read FNativeWindow;
    property Width: LongInt read FWidth;
    property Height: LongInt read FHeight;
    property PendingDraw: Boolean read FPendingDraw write FPendingDraw;
    property FullDirty: Boolean read FFullDirty;
    property DirtyRect: TRect read FDirty;
    property HasDirtyRect: Boolean read FDirtyValid;

    { Merge ARect (form pixels) into the pending damage. }
    procedure AddDirtyRect(const ARect: TRect);
    procedure MarkFullDirty;
    { Replace the pending damage with exactly ARect (clamped to the surface):
      the compositor uses it to make the base form render only the dirty
      region it computed, and keeps the per-buffer damage in sync so Present
      copies just that region. }
    procedure SetRenderClip(const ARect: TRect);
    { Last composited surface rectangle (see FLastRect). }
    procedure SetLastRect(const ARect: TRect);
    procedure ClearLastRect;
    property LastRect: TRect read FLastRect;
    property HasLastRect: Boolean read FHasLastRect;
    property MovedOnly: Boolean read FMovedOnly write FMovedOnly;
    { Alias kept for the OHOS specific helpers which talk about "the control
      this window info belongs to".  TCDForm.GetWinControl already returns
      LCLForm, so this is only a convenience property. }
    property WinControl: TWinControl read GetWinControl;

    procedure SetSize(AWidth, AHeight: LongInt);

    { Copy ASource into this window's backbuffer at (ALeft, ATop), clipped.
      Used to stack popup windows (menus, combo drop-downs, dialogs) onto the
      main form, because the OHOS side owns exactly one XComponent surface and
      no system compositor: every window would otherwise fight for it. }
    procedure CompositeFrom(ASource: TLazIntfImage; ALeft, ATop: Integer);

    { Render the LCL control tree into Image/Canvas using CustomDrawn. }
    procedure Render;

    { Where this window's image was last placed on the surface.  The field
      lives in TCDNonNativeForm (DrawLeft/DrawTop) so that the window
      management helpers can read it without downcasting.  The pointer
      handler has to translate touch coordinates with exactly these values:
      LCLForm.Left/Top keep changing after the frame that produced the pixels
      (the report designer's window is repositioned while its menu strip is
      measured), and using the live values put every click one strip height
      away from what the user sees. }

    { Copy Image into an OHOS buffer and flush it. }
    function Present: Boolean;

    { 拖动标题栏期间用的背景快照：记录该窗口覆盖区域（含边框）在移动前的
      主窗体像素。移动时把它贴回旧位置、再把窗口贴到新位置即可，主窗体控件
      树一次都不用重画 —— 拖动 640x420 窗口从 46ms/帧降到 3ms 左右。 }
    procedure SaveBackup(ASource: TLazIntfImage; const ARect: TRect);
    procedure RestoreBackup(ADest: TLazIntfImage);
    procedure DropBackup;
    property BackupValid: Boolean read FBackupValid;
    property BackupRect: TRect read FBackupRect write FBackupRect;

    { 旋转队列里的每个 buffer 是否都已经拿到过完整一帧。只要有一个还处于
      Full 状态，Present 就会保守地整帧拷贝（26ms）；等它们都同步之后，
      快路径每帧只提交脏矩形。 }
    function AllBuffersSynced: Boolean;
  end;

var
  { 诊断开关：为 True 时 OHOSPaintAllPending 每帧向 hilog（tag LclPerf）
    写一条耗时分解。默认关闭，只在排查拖动/缩放卡顿时临时打开。 }
  OHOSPerfLog: Boolean = False;
  OHOSPerfRenderMS: LongInt = 0;
  OHOSPerfPresentMS: LongInt = 0;
  { Present 的三段分解：RequestBuffer / 像素拷贝 / FlushBuffer。 }
  OHOSPerfReqMS: LongInt = 0;
  OHOSPerfCopyMS: LongInt = 0;
  OHOSPerfFlushMS: LongInt = 0;

implementation

uses
  LCLProc;

constructor TOHOSWindowInfo.Create(AWinControl: TWinControl;
  AWindow: OHNativeWindow; AWidth, AHeight: LongInt);
begin
  inherited Create;
  if AWinControl is TCustomForm then
    LCLForm := TCustomForm(AWinControl);
  FNativeWindow := AWindow;
  FWidth := AWidth;
  FHeight := AHeight;
  FPendingDraw := True;
  { Nothing has been written to any buffer yet, so the first present must cover
    the whole surface. }
  FFullDirty := True;
  FDirtyValid := False;
  FDirty := Rect(0, 0, 0, 0);
  FHasLastRect := False;
  FLastRect := Rect(0, 0, 0, 0);
  FMovedOnly := False;
  FBufferCount := 0;
  FBackup := nil;
  FBackupValid := False;
  FBackupRect := Rect(0, 0, 0, 0);
  { The surface buffer is NATIVEBUFFER_PIXEL_FMT_RGBA_8888 (byte order R,G,B,A),
    so the backbuffer must use clfRGBA32.  Rendering as clfBGRA32 and blitting
    raw dwords made the LCL's clSkyBlue paintbox show up peach and its clBlue
    ellipse show up red.

    Creating it here is also required because TWinControl.GetDeviceContext may
    ask for a DC before the first paint, and GetDC only returns something usable
    when TCDForm.Canvas already exists. }
  UpdateControlLazImageAndCanvas(Image, Canvas, FWidth, FHeight, clfRGBA32);
end;

destructor TOHOSWindowInfo.Destroy;
begin
  DropBuffer;
  DropBackup;
  FreeAndNil(Canvas);
  FreeAndNil(Image);
  { NativeWindow is owned by ArkUI/XComponent; never destroy it here. }
  inherited Destroy;
end;

procedure TOHOSWindowInfo.DropBuffer;
var
  I: Integer;
begin
  for I := 0 to FBufferCount - 1 do
    if FBuffers[I].MapPtr <> nil then
    begin
      fpMUnmap(FBuffers[I].MapPtr, FBuffers[I].MapLen);
      FBuffers[I].MapPtr := nil;
      FBuffers[I].MapLen := 0;
    end;
  FBufferCount := 0;
end;

procedure TOHOSWindowInfo.SetSize(AWidth, AHeight: LongInt);
begin
  if (AWidth <= 0) or (AHeight <= 0) then Exit;
  if (AWidth = FWidth) and (AHeight = FHeight) then Exit;
  FWidth := AWidth;
  FHeight := AHeight;
  FPendingDraw := True;
  { A resize reallocates the surface buffers, so their contents are undefined. }
  MarkFullDirty;
  { The old composited rectangle no longer matches the new geometry; the
    compositor re-derives it from the live LCL bounds anyway. }
  ClearLastRect;
end;

procedure TOHOSWindowInfo.MarkFullDirty;
var
  I: Integer;
begin
  FFullDirty := True;
  FDirtyValid := False;
  { Every buffer needs the whole frame now, not only the one that happens to
    be presented next. }
  for I := 0 to FBufferCount - 1 do
    FBuffers[I].Full := True;
end;

function TOHOSWindowInfo.BufferState(AFd: LongInt; ACreate: Boolean): POHOSBufferState;
var
  I: Integer;
begin
  for I := 0 to FBufferCount - 1 do
    if FBuffers[I].Fd = AFd then Exit(@FBuffers[I]);

  Result := nil;
  if not ACreate then Exit;
  if FBufferCount >= Length(FBuffers) then
  begin
    { Table full (cannot happen with 2-3 rotating buffers): be conservative
      and treat it as a fresh one by forgetting the oldest entry. }
    if FBuffers[0].MapPtr <> nil then
      fpMUnmap(FBuffers[0].MapPtr, FBuffers[0].MapLen);
    FBuffers[0] := FBuffers[FBufferCount - 1];
    Dec(FBufferCount);
  end;
  Result := @FBuffers[FBufferCount];
  Inc(FBufferCount);
  Result^.Fd := AFd;
  { Never written before: the surface contents are undefined. }
  Result^.Full := True;
  Result^.HasDirty := False;
  Result^.Dirty := Rect(0, 0, 0, 0);
  Result^.MapPtr := nil;
  Result^.MapLen := 0;
end;

procedure TOHOSWindowInfo.AddDirtyRect(const ARect: TRect);
var
  R: TRect;
  I: Integer;
begin
  if FFullDirty then Exit;
  R := Rect(0, 0, FWidth, FHeight);
  if not IntersectRect(R, R, ARect) then Exit;
  if not FDirtyValid then
  begin
    FDirty := R;
    FDirtyValid := True;
  end
  else
    UnionRect(FDirty, FDirty, R);

  { Every buffer in the rotation has to be told as well -- they are presented
    independently and each one keeps the pixels it was given last time. }
  for I := 0 to FBufferCount - 1 do
  begin
    if FBuffers[I].Full then Continue;
    if FBuffers[I].HasDirty then
      UnionRect(FBuffers[I].Dirty, FBuffers[I].Dirty, R)
    else
    begin
      FBuffers[I].Dirty := R;
      FBuffers[I].HasDirty := True;
    end;
  end;
end;

procedure TOHOSWindowInfo.SetRenderClip(const ARect: TRect);
var
  R: TRect;
  I: Integer;
begin
  R := Rect(0, 0, FWidth, FHeight);
  if not IntersectRect(R, R, ARect) then Exit;
  FFullDirty := False;
  FDirty := R;
  FDirtyValid := True;
  { Every buffer in the rotation still owes this region as well. }
  for I := 0 to FBufferCount - 1 do
  begin
    if FBuffers[I].Full then Continue;
    if FBuffers[I].HasDirty then
      UnionRect(FBuffers[I].Dirty, FBuffers[I].Dirty, R)
    else
    begin
      FBuffers[I].Dirty := R;
      FBuffers[I].HasDirty := True;
    end;
  end;
end;

procedure TOHOSWindowInfo.SetLastRect(const ARect: TRect);
begin
  FLastRect := ARect;
  FHasLastRect := True;
end;

procedure TOHOSWindowInfo.ClearLastRect;
begin
  FHasLastRect := False;
  FLastRect := Rect(0, 0, 0, 0);
  FMovedOnly := False;
end;

procedure TOHOSWindowInfo.CompositeFrom(ASource: TLazIntfImage;
  ALeft, ATop: Integer);
var
  X0, Y0, X1, Y1, Y: Integer;
  SrcRow, DstRow: Pointer;
begin
  if (Image = nil) or (ASource = nil) then Exit;
  if (ASource.Width <= 0) or (ASource.Height <= 0) then Exit;

  X0 := ALeft;
  Y0 := ATop;
  if X0 < 0 then X0 := 0;
  if Y0 < 0 then Y0 := 0;
  X1 := ALeft + ASource.Width;
  if X1 > FWidth then X1 := FWidth;
  Y1 := ATop + ASource.Height;
  if Y1 > FHeight then Y1 := FHeight;
  if (X1 <= X0) or (Y1 <= Y0) then Exit;

  for Y := Y0 to Y1 - 1 do
  begin
    SrcRow := Pointer(PtrUInt(ASource.GetDataLineStart(Y - ATop)) +
      PtrUInt(X0 - ALeft) * 4);
    DstRow := Pointer(PtrUInt(Image.GetDataLineStart(Y)) + PtrUInt(X0) * 4);
    Move(SrcRow^, DstRow^, PtrUInt(X1 - X0) * 4);
  end;
end;

procedure TOHOSWindowInfo.Render;
var
  R: TRect;
  T0: QWord;
begin
  if LCLForm = nil then Exit;
  T0 := GetTickCount64;
  FMovedOnly := False;
  UpdateControlLazImageAndCanvas(Image, Canvas, FWidth, FHeight, clfRGBA32);

  { Only the damage rectangle may be touched.  The shared renderer reads these
    two globals to skip controls outside the rectangle, and erases just that
    part of the background. }
  if (not FFullDirty) and FDirtyValid then
  begin
    R := FDirty;
    CDOhosClipRect := R;
    CDOhosClipValid := True;
  end
  else
  begin
    R := Rect(0, 0, FWidth, FHeight);
    CDOhosClipValid := False;
  end;

  RenderForm(Image, Canvas, LCLForm);
  CDOhosClipValid := False;
  if OHOSPerfLog then
    Inc(OHOSPerfRenderMS, LongInt(GetTickCount64 - T0));
end;

function TOHOSWindowInfo.Present: Boolean;
var
  Buf: OHNativeWindowBuffer;
  FenceFd: cint;
  FlushRegion: TOHOSRegion;
  FlushRect: TOHOSRegionRect;
  Handle: PBufferHandle;
  Mapped: Pointer;
  MapSize, MapLen, RowBytes, LineBytes: PtrUInt;
  DstW, DstH, X, Y, SrcY: LongInt;
  XMap: array of LongInt;
  SrcRow, DstRow: Pointer;
  SrcPix, DstPix: PDWord;
  R: TRect;
  DoFull: Boolean;
  SrcX0, SrcY0, SrcX1, SrcY1: LongInt;
  DstX0, DstY0, DstX1, DstY1: LongInt;
  St: POHOSBufferState;
  T0: QWord;
  T1, T2: QWord;
begin
  Result := False;
  if FNativeWindow = nil then Exit;
  if (FWidth <= 0) or (FHeight <= 0) then Exit;
  T0 := GetTickCount64;

  FenceFd := -1;
  Buf := nil;
  if OH_NativeWindow_NativeWindowRequestBuffer(FNativeWindow, Buf, FenceFd) <> 0 then
  begin
    OHOSLogMsg('LclPresent', 'reqbuf FAILED');
    Exit;
  end;
  if Buf = nil then
    Exit;
  T1 := GetTickCount64;

  Handle := OH_NativeWindow_GetBufferHandleFromNative(Buf);
  if Handle = nil then
  begin
    OH_NativeWindow_NativeWindowAbortBuffer(FNativeWindow, Buf);
    Exit;
  end;

  if Image = nil then
  begin
    OH_NativeWindow_NativeWindowAbortBuffer(FNativeWindow, Buf);
    Exit;
  end;

  { The surface decides the real output geometry; the LCL form is usually much
    smaller (it sizes itself in logical units), so scale the composed frame up
    to the whole surface instead of painting into one corner. }
  DstW := Handle^.width;
  DstH := Handle^.height;
  if (DstW <= 0) or (DstH <= 0) then
  begin
    DstW := FWidth;
    DstH := FHeight;
  end;

  { Decide how much to copy.  A buffer that was never written, or that missed
    an earlier update, needs its own pending union -- not merely this frame's
    damage rectangle.  Otherwise the rotating buffers drift apart and the
    screen flickers between "has the popup / drop-down" and "does not". }
  St := BufferState(Handle^.fd, True);
  DoFull := (St = nil) or St^.Full or (not St^.HasDirty);
  if DoFull then
  begin
    SrcX0 := 0; SrcY0 := 0; SrcX1 := FWidth; SrcY1 := FHeight;
  end
  else
  begin
    R := St^.Dirty;
    if R.Left < 0 then R.Left := 0;
    if R.Top < 0 then R.Top := 0;
    if R.Right > FWidth then R.Right := FWidth;
    if R.Bottom > FHeight then R.Bottom := FHeight;
    { Anything above ~60% of the surface is cheaper to do in one pass. }
    if (R.Right <= R.Left) or (R.Bottom <= R.Top) or
       (Int64(R.Right - R.Left) * (R.Bottom - R.Top) * 10 >= Int64(FWidth) * FHeight * 6) then
    begin
      DoFull := True;
      SrcX0 := 0; SrcY0 := 0; SrcX1 := FWidth; SrcY1 := FHeight;
    end
    else
    begin
      SrcX0 := R.Left; SrcY0 := R.Top; SrcX1 := R.Right; SrcY1 := R.Bottom;
    end;
  end;

  { Map the source rectangle onto the destination surface.  Start edges round
    down and end edges round up so no scaled pixel is left half-updated. }
  if DoFull then
  begin
    DstX0 := 0; DstY0 := 0; DstX1 := DstW; DstY1 := DstH;
  end
  else
  begin
    DstX0 := LongInt((Int64(SrcX0) * DstW) div FWidth);
    DstY0 := LongInt((Int64(SrcY0) * DstH) div FHeight);
    DstX1 := LongInt((Int64(SrcX1) * DstW + FWidth - 1) div FWidth);
    DstY1 := LongInt((Int64(SrcY1) * DstH + FHeight - 1) div FHeight);
    if DstX1 > DstW then DstX1 := DstW;
    if DstY1 > DstH then DstY1 := DstH;
  end;

  LineBytes := PtrUInt(DstW) * 4;
  RowBytes := PtrUInt(Handle^.stride);
  if RowBytes < LineBytes then RowBytes := LineBytes;
  MapSize := RowBytes * PtrUInt(DstH);
  MapLen := MapSize;

  Mapped := nil;
  if (St <> nil) and (St^.MapPtr <> nil) and (St^.MapLen >= MapSize) then
    Mapped := St^.MapPtr
  else
  begin
    Mapped := fpMMap(nil, MapLen, PROT_READ or PROT_WRITE,
      MAP_SHARED, Handle^.fd, 0);
    if (Mapped = Pointer(PtrInt(-1))) or (Mapped = nil) then
    begin
      Mapped := nil;
      OH_NativeWindow_NativeWindowAbortBuffer(FNativeWindow, Buf);
      Exit;
    end;
    if St <> nil then
    begin
      if St^.MapPtr <> nil then
        fpMUnmap(St^.MapPtr, St^.MapLen);
      St^.MapPtr := Mapped;
      St^.MapLen := MapLen;
    end;
  end;

  if (DstW = FWidth) and (DstH = FHeight) then
  begin
    { 1:1 fast path: copy whole rows, only the damaged column span. }
    for Y := SrcY0 to SrcY1 - 1 do
    begin
      SrcRow := Pointer(PtrUInt(Image.GetDataLineStart(Y)) + PtrUInt(SrcX0) * 4);
      DstRow := Pointer(PtrUInt(Mapped) + PtrUInt(Y) * RowBytes + PtrUInt(SrcX0) * 4);
      Move(SrcRow^, DstRow^, PtrUInt(SrcX1 - SrcX0) * 4);
    end;
  end
  else
  begin
    { Nearest-neighbour upscale.  Building the X map once keeps the inner loop
      to a single indexed dword read/write per pixel. }
    SetLength(XMap, DstW);
    for X := 0 to DstW - 1 do
      XMap[X] := LongInt((Int64(X) * FWidth) div DstW);
    for Y := DstY0 to DstY1 - 1 do
    begin
      SrcY := LongInt((Int64(Y) * FHeight) div DstH);
      if SrcY >= FHeight then SrcY := FHeight - 1;
      SrcRow := Image.GetDataLineStart(SrcY);
      DstRow := Pointer(PtrUInt(Mapped) + PtrUInt(Y) * RowBytes);
      SrcPix := PDWord(SrcRow);
      DstPix := PDWord(DstRow);
      for X := DstX0 to DstX1 - 1 do
        DstPix[X] := SrcPix[XMap[X]];
    end;
    XMap := nil;
  end;

  { 映射保留在 St^.MapPtr 里复用，这里不再 munmap。 }
  T2 := GetTickCount64;

  { 诊断：RequestBuffer 到底在等什么。看 fd 是否在 2~3 个值之间轮转（缓冲
    池深度），以及等待是否与固定 fd 相关。只在耗时超过 8ms 时记录。 }
  if OHOSPerfLog and ((T1 - T0) >= 8) then
    OHOSLogMsg('LclBuf', Format('req=%dms fd=%d %dx%d stride=%d full=%s',
      [LongInt(T1 - T0), Handle^.fd, DstW, DstH, Handle^.stride,
       BoolToStr(DoFull, True)]));

  if DoFull then
  begin
    FlushRegion.rects := nil;
    FlushRegion.rectNumber := 0;  { full buffer }
  end
  else
  begin
    FlushRect.x := DstX0;
    FlushRect.y := DstY0;
    FlushRect.w := cuint32(DstX1 - DstX0);
    FlushRect.h := cuint32(DstY1 - DstY0);
    FlushRegion.rects := @FlushRect;
    FlushRegion.rectNumber := 1;
  end;

  if OH_NativeWindow_NativeWindowFlushBuffer(FNativeWindow, Buf,
    FenceFd, FlushRegion) <> 0 then
  begin
    OHOSLogMsg('LclPresent', 'flush FAILED');
    OH_NativeWindow_NativeWindowAbortBuffer(FNativeWindow, Buf);
    Exit;
  end;

  { This buffer is up to date now; the others still owe whatever they missed. }
  if St <> nil then
  begin
    St^.Full := False;
    St^.HasDirty := False;
    St^.Dirty := Rect(0, 0, 0, 0);
  end;

  FPendingDraw := False;
  FFullDirty := False;
  FDirtyValid := False;
  if OHOSPerfLog then
  begin
    Inc(OHOSPerfReqMS, LongInt(T1 - T0));
    Inc(OHOSPerfCopyMS, LongInt(T2 - T1));
    Inc(OHOSPerfFlushMS, LongInt(GetTickCount64 - T2));
    Inc(OHOSPerfPresentMS, LongInt(GetTickCount64 - T0));
  end;
  Result := True;
end;

procedure TOHOSWindowInfo.SaveBackup(ASource: TLazIntfImage; const ARect: TRect);
var
  R: TRect;
  W, H, Y: Integer;
  Raw: TRawImage;
begin
  DropBackup;
  if ASource = nil then Exit;
  R := ARect;
  if R.Left < 0 then R.Left := 0;
  if R.Top < 0 then R.Top := 0;
  if R.Right > ASource.Width then R.Right := ASource.Width;
  if R.Bottom > ASource.Height then R.Bottom := ASource.Height;
  W := R.Right - R.Left;
  H := R.Bottom - R.Top;
  if (W <= 0) or (H <= 0) then Exit;

  FBackup := TLazIntfImage.Create(0, 0);
  Raw.Init;
  Raw.Description.Init_BPP32_R8G8B8A8_BIO_TTB(W, H);
  Raw.CreateData(True);
  FBackup.SetRawImage(Raw, True);

  for Y := 0 to H - 1 do
    Move(Pointer(PtrUInt(ASource.GetDataLineStart(R.Top + Y)) +
      PtrUInt(R.Left) * 4)^, FBackup.GetDataLineStart(Y)^, PtrUInt(W) * 4);

  FBackupRect := R;
  FBackupValid := True;
end;

procedure TOHOSWindowInfo.RestoreBackup(ADest: TLazIntfImage);
var
  Y, W: Integer;
begin
  if (not FBackupValid) or (FBackup = nil) or (ADest = nil) then Exit;
  W := FBackup.Width;
  if (FBackupRect.Left < 0) or (FBackupRect.Left + W > ADest.Width) then Exit;
  for Y := 0 to FBackup.Height - 1 do
  begin
    if (FBackupRect.Top + Y < 0) or (FBackupRect.Top + Y >= ADest.Height) then Continue;
    Move(FBackup.GetDataLineStart(Y)^,
      Pointer(PtrUInt(ADest.GetDataLineStart(FBackupRect.Top + Y)) +
        PtrUInt(FBackupRect.Left) * 4)^, PtrUInt(W) * 4);
  end;
end;

procedure TOHOSWindowInfo.DropBackup;
begin
  FreeAndNil(FBackup);
  FBackupValid := False;
  FBackupRect := Rect(0, 0, 0, 0);
end;

function TOHOSWindowInfo.AllBuffersSynced: Boolean;
var
  I: Integer;
begin
  Result := FBufferCount > 0;
  if not Result then Exit;
  for I := 0 to FBufferCount - 1 do
    if FBuffers[I].Full then Exit(False);
end;

end.
