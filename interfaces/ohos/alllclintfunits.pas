{
  LCL OHOS Widgetset
  Author: 秋风(QQ:315795176)
  HarmonyOS-only LCL widgetset derived from Lazarus CustomDrawn.
  Android / Cocoa / Win32 / X11 platform code has been removed.
}
{ This unit was automatically created by update_allunits }
{ OHOS backend: ensure CD_OHOS is defined even when lazbuild/IDE compiles
  the LCL package without passing -dCD_OHOS. }
{$IFNDEF CD_OHOS}
  {$DEFINE CD_OHOS}
{$ENDIF}
unit AllLCLIntfUnits;
{$HINTS OFF}
interface
uses
  interfaces,
  customdrawnwscontrols,
  customdrawnwsfactory,
  customdrawnint,
  customdrawnwsforms;
implementation
end.
