{
  LCL OHOS Widgetset
  Author: 秋风(QQ:315795176)
  HarmonyOS-only LCL widgetset derived from Lazarus CustomDrawn.
  Android / Cocoa / Win32 / X11 platform code has been removed.
}
{ 
 /*************************************************************************** 
                         Interfaces.pp  -  determines what interface to use
                             ------------------- 

                   Initial Revision  : Thu July 1st CST 1999 


 ******************** *******************************************************/

 *****************************************************************************
  This file is part of the Lazarus Component Library (LCL)

  See the file COPYING.modifiedLGPL.txt, included in this distribution,
  for details about the license.
 *****************************************************************************
}

unit Interfaces;

{$mode objfpc}{$H+}

interface 

uses
  InterfaceBase;

implementation

uses
  customdrawnint, Forms;

initialization
  { OHOS 的 C 运行库 locale 是 "C"，FPC 据此把 DefaultSystemCodePage 定成
    ANSI_X3.4-1968(ASCII)。任何 UnicodeString → AnsiString 的隐式转换都会把
    中文变成 '?'（VirtualTreeView 的表头标题就是这样坏的）。
    LCL 在其它平台都是 UTF-8，这里补上，保持行为一致。 }
  DefaultSystemCodePage := CP_UTF8;
  DefaultFileSystemCodePage := CP_UTF8;
  DefaultRTLFileSystemCodePage := CP_UTF8;
  CreateWidgetset(TCDWidgetSet);

finalization
  FreeWidgetSet;

end.
