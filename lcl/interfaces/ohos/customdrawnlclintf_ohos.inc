{
  LCL OHOS Widgetset
  Author: 秋风(QQ:315795176)
  HarmonyOS-only LCL widgetset derived from Lazarus CustomDrawn.
  Android / Cocoa / Win32 / X11 platform code has been removed.
}
{ customdrawnlclintf_ohos.inc - OHOS widgetset LCL interface extras. }

function TCDWidgetSet.IsMobilePlatform: Boolean;
begin
  Result := True;
end;

procedure TCDWidgetSet.HideVirtualKeyboard;
begin
  { IME is handled by the ArkTS shell; no-op on the Pascal side. }
end;

function TCDWidgetSet.AskUser(const DialogCaption, DialogMessage: string;
  DialogType: LongInt; Buttons: TDialogButtons; HelpCtx: LongInt): LongInt;
begin
  { These two used to return 0 straight away, which made every prompt silently
    do nothing: ShowMessage / MessageDlg / QuestionDlg came back at once with
    mrNone and no window ever appeared.  HarmonyOS gives us no native dialog,
    but the LCL has a widgetset-independent one (a plain TForm built by
    CreateMessageDialog, driven by the modal loop in TCustomForm.ShowModal) and
    these dialogs are ordinary forms, so they render and take input on this
    backend the same way the designer form does.

    That implementation is reached through PromptDialogFunction /
    QuestionDialogFunction, which Dialogs assigns at unit initialisation.  The
    base class is exactly the code that dispatches to it - the same thing the
    Win32 build of customdrawn does - so defer to it instead of swallowing the
    call. }
  Result := inherited AskUser(DialogCaption, DialogMessage, DialogType,
    Buttons, HelpCtx);
end;

function TCDWidgetSet.PromptUser(const DialogCaption: string;
  const DialogMessage: string; DialogType: LongInt; Buttons: PLongInt;
  ButtonCount: LongInt; DefaultIndex: LongInt; EscapeResult: LongInt): LongInt;
begin
  { ShowMessage and MessageDlg land here.  See AskUser above. }
  Result := inherited PromptUser(DialogCaption, DialogMessage, DialogType,
    Buttons, ButtonCount, DefaultIndex, EscapeResult);
end;

procedure TCDWidgetSet.ShowVirtualKeyboard;
begin
  { IME is handled by the ArkTS shell; no-op on the Pascal side. }
end;

function TCDWidgetSet.RawImage_FromDevice(out ARawImage: TRawImage;
  ADC: HDC; const ARect: TRect): Boolean;
begin
  Result := False;
end;
