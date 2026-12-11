{
  LazReport PDF export

 Copyright (C) 2016 alexs alexs75.at.yandex.ru

 The module is designed to create an image of the report with the exact
 positioning of objects and subsequent binding to the worksheet

 This library is free software; you can redistribute it and/or modify it
 under the terms of the GNU Library General Public License as published by
 the Free Software Foundation; either version 2 of the License, or (at your
 option) any later version with the following modification:

 As a special exception, the copyright holders of this library give you
 permission to link this library with independent modules to produce an
 executable, regardless of the license terms of these independent modules,and
 to copy and distribute the resulting executable under terms of your choice,
 provided that you also meet, for each linked independent module, the terms
 and conditions of the license of that module. An independent module is a
 module which is not derived from or based on this library. If you modify
 this library, you may extend this exception to your version of the library,
 but you are not obligated to do so. If you do not wish to do so, delete this
 exception statement from your version.

 This program is distributed in the hope that it will be useful, but WITHOUT
 ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
 FITNESS FOR A PARTICULAR PURPOSE. See the GNU Library General Public License
 for more details.

 You should have received a copy of the GNU Library General Public License
 along with this library; if not, write to the Free Software Foundation,
 Inc., 51 Franklin Street - Fifth Floor, Boston, MA 02110-1335, USA.
}


unit lr_e_fclpdf;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils,
  Graphics,
  LazStringUtils,
  LR_Class, LR_ChBox, LR_BarC, LR_Shape, LR_RRect, FPImage, fpPDF, fpTTF,fontutil;

type
  TExportFonts = class;
  TlrPdfExportFilter = class;

  { 图像去重缓存条目：同一张图多次绘制只存一份 XObject }
  TExportImageCacheEntry = record
    Raw: TBytes;              { 原始编码字节（JPEG/PNG 直通来源），可空 }
    Img: TFPCustomImage;      { 解码像素（Raw 为空时作逐像素比对），缓存持有 }
    IDX: Integer;             { 对应 FPDFDocument.Images 的索引 }
  end;

  { TExportFontItem }

  TExportFontItem = class
  private
    FFontColor: TColor;
    FFontName: string;
    FFontSize: Integer;
    FFontStyle: TFontStyles;
    FOwner:TExportFonts;
    FDefaultFont: boolean;
    //
    FPdfFont:integer;
    FTTFFontInfo: TFPFontCacheItem;
    function GetBold: boolean;
    function GetItalic: boolean;
    procedure SetFontSize(AValue: Integer);
    //
    function TextWidth(const AText: utf8string) : single;
    function TextHeight(const AText: utf8string) : single;
    { 行槽高（mm）= 1em（字号）——**与引擎（屏幕预览）一致**，不是字体行高。
      引擎 lr_class 的绘制循环是 curyf += thf + LineSpc，thf = 字号px（= 1em）；
      模板里的竖向定位（尤其"若干空行当占位"的 memo）都是按 1em 的槽排的。
      用 hhea 行高（SimHei 1.14em、STSong 1.30em）会把居中/贴底的多行块撑大，
      把文字推向格的上下边缘（7 行 tlCenter 的块能直接撑满格子）。
      另：字体 TextHeight 是 CapHeight+Descender（STSong 的 CapHeight=0），
      比 CJK 字面还矮，当行距会两行压字（坑 144）。 }
    function LineHeight: single;
    { 字面高（mm）：CJK 字面从基线往上 ~Ascender，向下几乎不下伸 }
    function InkAscent: single;
    { 行槽内基线偏移（mm）：与引擎 TextRect(tlTop) 同语义 —— 基线落在
      槽顶 + tmAscent（tmAscent = WinAscent/(WinAscent+WinDescent)×1em，
      因为引擎把 Font.Height 设成 -1em 后 GDI 就按这个比例分 asc/desc）。
      SimHei: 0.859em；STSong: 0.768em。 }
    function BaselineOffset: single;
  public
    constructor Create(AOwner:TExportFonts; AFontName:string; AFontStyle: TFontStyles);
    destructor Destroy; override;
    procedure Activate;
    property FontStyle: TFontStyles read FFontStyle;
    property FontSize:Integer read FFontSize write SetFontSize;
    property FontColor:TColor read FFontColor write FFontColor;
    property Bold:boolean read GetBold;
    property Italic:boolean read GetItalic;
    property DefaultFont:boolean read FDefaultFont;
    property FontName:string read FFontName;
  end;

  { TExportFonts }

  TExportFonts = class
  private
    //FDefaultFontBold: TExportFontItem;
    FDefaultFontNormal: TExportFontItem;
    FOwner:TlrPdfExportFilter;
    FList:TFPList;
    function GetCount: integer;
    function GetItem(Index: integer): TExportFontItem;
  public
    constructor Create(AOwner:TlrPdfExportFilter);
    destructor Destroy; override;
    procedure Clear;
    function AddItem(AFontName: string; AFontStyle:TFontStyles = []): TExportFontItem;
    function FindItem(AFontName: string; AFontStyle:TFontStyles = []):TExportFontItem;
    property DefaultFontNormal:TExportFontItem read FDefaultFontNormal;
    //property DefaultFontBold:TExportFontItem read FDefaultFontBold;
    property Count:integer read GetCount;
    property Item[Index:integer]:TExportFontItem read GetItem;
  end;

  { TlrPdfExportFilter }

  TlrPdfExportFilter = class(TfrExportFilter)
  private
    FPDFDocument: TPDFDocument;
    FCurSection: TPDFSection;
    FCurPageNo : integer;
    FCurPage: TPDFPage;
    FFontItems:TExportFonts;
    FCurFont: TExportFontItem;
    FImageCache: array of TExportImageCacheEntry;
    procedure SetupFonts;
    procedure InitFonts;
    function FindCachedImage(AImg: TFPCustomImage; ARaw: TMemoryStream): Integer;
    procedure AddImageCache(AImg: TFPCustomImage; ARaw: TMemoryStream; AIDX: Integer);
    procedure ClearImageCache;
  private
    InternalGapX:integer;
    InternalGapY:integer;
    procedure WriteTextRectJustify(AExportFont: TExportFontItem; X, Y, W, H: TPDFFloat; const Text: string; Trimmed: boolean);
    procedure WriteTextRect(AExportFont:TExportFontItem; X, Y, W{, H}:TPDFFloat; AText:string; AHAlign:TAlignment; angle: TPDFFloat);
    { 带上下标（#02/#03/#04）的文本按段绘制：段内换字号 + 抬/降基线 }
    procedure WriteRichText(AExportFont: TExportFontItem; X1, Y1: TPDFFloat;
      const AText: string; angle: TPDFFloat);
    procedure DrawRect(X, Y, W, H: TPDFFloat; ABorderColor, AFillColor: TColor;
      AFrames: TfrFrameBorders; ABorderWidth: TPDFFloat; AFrameStyle: TfrFrameStyle);
    procedure DrawRectView(AView: TfrView);
    procedure WriteURL(X, Y, W, H: TPDFFloat; AUrlText:string);
    procedure DrawLine(X1, Y1, X2, Y2: TPDFFloat; ABorderColor: TColor; ABorderWidth: TPDFFloat; AFrameStyle: TfrFrameStyle);
    procedure DrawEllipse(X, Y, W, H: TPDFFloat; ABorderColor, AFillColor: TColor;
      AFrames: TfrFrameBorders; ABorderWidth: TPDFFloat; AFrameStyle: TfrFrameStyle);
    procedure DrawImage(X, Y, W, H: integer; ABmp:TLazreportBitmap);
    procedure DrawLRObjectInternal(View:TfrView);
    procedure SetFrameStyle(ABorderWidth: TPDFFloat; AFrameStyle: TfrFrameStyle);
  private
    procedure DoMemoView(View:TfrMemoView);
    procedure DoImageView(View:TfrPictureView);
    procedure DoLineView(View:TfrLineView);
    procedure DoCheckBoxView(View:TfrCheckBoxView);
    procedure DoShapeView(View:TfrShapeView);
    procedure DoBarCodeView(View:TfrCustomBarCodeView);
    procedure DoRoundRectView(View:TfrRoundRectView);
    procedure DoBarCodeExView(View: TfrView);
  public
    constructor Create(AStream: TStream); override;
    destructor Destroy; override;
    procedure OnBeginDoc; override;
    procedure OnEndDoc; override;
    procedure OnBeginPage; override;
    procedure OnEndPage; override;
    procedure OnData(x, y: Integer; View: TfrView); override;
    procedure OnText({%H-}x, {%H-}y: Integer; const {%H-}Text: String; {%H-}View: TfrView); override;
    procedure OnExported({%H-}x, {%H-}y: Integer; {%H-}View: TfrView); override;
  end;

implementation
uses LazFileUtils, Forms, LR_Utils, LazUTF8, Printers, FPReadBMP, FPReadPNG, FPReadJPEG, fpparsettf{$IFDEF LCLNOGUI}, lr_ngcanvas{$ENDIF};

const
  cInchToMM = 25.4;

function ConvetUnits(AUnits:TPDFFloat):TPDFFloat; inline;
begin
  Result := (AUnits * cInchToMM) / gTTFontCache.DPI;
end;

function ConvetUnits1(AUnits:TPDFFloat):TPDFFloat; inline;
begin
  Result:= AUnits * gTTFontCache.DPI / cInchToMM;
end;

{ 解析 JPEG SOF 段返回分量数（1=灰度 3=YCbCr 4=CMYK），失败返回 0。
  fcl-pdf 直通只按 DeviceRGB 写字典，非 3 分量必须回退像素路径 }
function JPEGComponentCount(AStream: TStream): Integer;
var
  m, b1, b2: Byte;
  Len: Integer;
  ok: Boolean;
begin
  Result := 0;
  if AStream = nil then Exit;
  AStream.Position := 0;
  ok := (AStream.ReadByte = $FF) and (AStream.ReadByte = $D8);
  while ok do
  begin
    { 跳过填充字节，读标记 }
    repeat
      if AStream.ReadByte <> $FF then begin ok := False; Break; end;
      m := AStream.ReadByte;
    until m <> $FF;
    if not ok then Break;
    if (m = $D9) or (m = $DA) then Break;  { EOI/SOS：SOF 必在 SOS 之前 }
    case m of
      $01, $D0..$D7: ;                     { 无长度段 }
    else
      begin
        b1 := AStream.ReadByte; b2 := AStream.ReadByte;
        Len := (b1 shl 8) or b2;
        if Len < 2 then Break;
        if (m >= $C0) and (m <= $CF) and (m <> $C4) and (m <> $C8) and (m <> $CC) then
        begin
          { SOF：[精度1][高2][宽2][分量数1] }
          if Len >= 8 then
          begin
            AStream.ReadByte;                              { 精度 }
            AStream.ReadByte; AStream.ReadByte;            { 高 }
            AStream.ReadByte; AStream.ReadByte;            { 宽 }
            Result := AStream.ReadByte;
          end;
          Break;
        end
        else
          AStream.Position := AStream.Position + Len - 2;
      end;
    end;
  end;
end;

{ 逐像素比较两张 FPImage 图（签名/logo 量级，可接受） }
function PixelsEqual(A, B: TFPCustomImage): Boolean;
var
  X, Y: Integer;
  c1, c2: TFPColor;
begin
  Result := (A <> nil) and (B <> nil) and (A.Width = B.Width) and (A.Height = B.Height);
  if not Result then Exit;
  for Y := 0 to A.Height - 1 do
    for X := 0 to A.Width - 1 do
    begin
      c1 := A.Colors[X, Y];
      c2 := B.Colors[X, Y];
      if (c1.red <> c2.red) or (c1.green <> c2.green) or
         (c1.blue <> c2.blue) or (c1.alpha <> c2.alpha) then
        Exit(False);
    end;
end;

{ 去掉 #02/#03/#04 标记，只留可见字符 }
function frPdfStripMarks(const S: string): string;
var
  i: Integer;
  c: string;
begin
  Result := '';
  for i := 1 to UTF8Length(S) do
  begin
    c := UTF8Copy(S, i, 1);
    if (c <> #02) and (c <> #03) and (c <> #04) then
      Result := Result + c;
  end;
end;

{ 按 <br>（大小写均可）把一行拆成多行 —— 与引擎 lr_class 的 outmemo1 同语义：
  <br> 是强制换行。原导出器把 <br> Replace 成 ''，两段文字会被拼进一行。 }
procedure frPdfSplitBr(const S: string; Dst: TStrings);
var
  rest, low: string;
  p: Integer;
begin
  rest := S;
  low := LowerCase(rest);
  p := Pos('<br>', low);
  while p > 0 do
  begin
    Dst.Add(Copy(rest, 1, p - 1));
    Delete(rest, 1, p + 3);
    Delete(low, 1, p + 3);
    p := Pos('<br>', low);
  end;
  Dst.Add(rest);
end;

function ColorToPdfColor(C:Graphics.TColor):TARGBColor;
var
  A:array [1..4] of byte absolute C;
begin
  if C = clWindow then
    Result:=clWhite
  else
    Result:={A[1] shl 24 +} A[1] shl 16 + A[2] shl 8 + A[3];
end;

type
  TfrHackView = class(TfrView);

{ TExportFonts }

function TExportFonts.GetCount: integer;
begin
  Result:=FList.Count;
end;

function TExportFonts.GetItem(Index: integer): TExportFontItem;
begin
  Result:=TExportFontItem(FList[Index]);
end;

constructor TExportFonts.Create(AOwner: TlrPdfExportFilter);
begin
  inherited Create;
  FOwner:=AOwner;
  FList:=TFPList.Create;
end;

destructor TExportFonts.Destroy;
begin
  Clear;
  FreeAndNil(FList);
  inherited Destroy;
end;

procedure TExportFonts.Clear;
var
  I: Integer;
begin
  for I:=0 to FList.Count-1 do
    TExportFontItem(FList[i]).Free;
  FList.Clear;
end;

function MakePSName(AFontName: string; AFontStyle: TFontStyles):string;
begin
  Result:=AFontName;

  if Graphics.fsBold in AFontStyle then
    Result:=Result + '-Bold';

  if Graphics.fsItalic in AFontStyle then
    Result:=Result + '-Oblique';

  if Graphics.fsUnderline in AFontStyle then
    Result:=Result + '-Underline';

  if Graphics.fsStrikeOut in AFontStyle then
    Result:=Result + '-StrikeOut';
end;

function TExportFonts.AddItem(AFontName: string; AFontStyle: TFontStyles
  ): TExportFontItem;
var
  S1, S2, S3, S: String;
  FontNameCN, FontNameEN, FontFileName: string;  //lbz+
 
begin
  if SearchFontName(AFontName, FontNameCN, FontNameEN, FontFileName) <>'' then //lbz+
     AFontName:=FontNameEN;
  
  Result:=FindItem(AFontName, AFontStyle);
  if Assigned(Result) then exit;

  if Assigned(gTTFontCache.Find(AFontName, Graphics.fsBold in AFontStyle, Graphics.fsItalic in AFontStyle)) then
  begin
    Result:=TExportFontItem.Create(Self, AFontName, AFontStyle);
    S1:=ExtractFileDir(Result.FTTFFontInfo.FileName);
    S2:=ExtractFileName(Result.FTTFFontInfo.FileName);
    S3:=AFontName;
    FOwner.FPDFDocument.FontDirectory:=S1;
    S:=MakePSName(AFontName, AFontStyle);
    Result.FPdfFont:=FOwner.FPDFDocument.AddFont(S2, S);
  end
  else
    Result:=FDefaultFontNormal;
end;

function TExportFonts.FindItem(AFontName: string; AFontStyle: TFontStyles
  ): TExportFontItem;
var
  K: TExportFontItem;
  i: Integer;
begin
  Result:=nil;

  if AFontName = 'default' then
  begin
{    if Graphics.fsBold in AFontStyle then
      Result:=FDefaultFontBold
    else}
      Result:=FDefaultFontNormal;
  end
  else
  begin
    for i:=0 to FList.Count-1 do
    begin
      K:=TExportFontItem(FList[i]);
      if (K.FontName = AFontName) and (K.FontStyle = AFontStyle) then
      begin
        Result:=K;
        exit;
      end
    end;
  end;
end;

{ TExportFontItem }

function TExportFontItem.GetBold: boolean;
begin
  Result:=Graphics.fsBold in FFontStyle;
end;

function TExportFontItem.GetItalic: boolean;
begin
  Result:=Graphics.fsItalic in FFontStyle;
end;

procedure TExportFontItem.SetFontSize(AValue: Integer);
begin
  if AValue = 0 then
    FFontSize:=10
  else
    FFontSize:=AValue;
end;

function TExportFontItem.TextWidth(const AText: utf8string): single;
begin
  { 上/下标的标记字符不占宽度，量宽度时先去掉，否则自动换行会提前折行 }
  Result:=ConvetUnits(FTTFFontInfo.TextWidth(frPdfStripMarks(AText), FFontSize));
end;

function TExportFontItem.TextHeight(const AText: utf8string): single;
var
  ADescender: single;
begin
  Result:=FTTFFontInfo.TextHeight(frPdfStripMarks(AText), FFontSize, ADescender);
  Result:=ConvetUnits(Result + ADescender);
{  FTH:=ConvetUnits(AExportFont.FTTFFontInfo.TextHeight(AText, AExportFont.FontSize, ADescender));
  FTH:=FTH + ConvetUnits(ADescender);}
end;

{ 行槽高 = 1em（字号），mm。与引擎 curyf += thf + LineSpc（thf = 字号px）
  完全一致——模板的竖向占位（空行）就是按 1em 槽设计的。详见声明处注释。 }
function TExportFontItem.LineHeight: single;
begin
  Result := ConvetUnits(FFontSize * gTTFontCache.DPI / 72);
  if Result <= 0 then
    Result := TextHeight('Wg');
  { 排障用：LW_PDF_DEBUG=1 时打印字体度量（出版面/行距问题先看这个） }
  if GetEnvironmentVariable('LW_PDF_DEBUG') <> '' then
    WriteLn(StdErr, 'LWPDF ', FFontName, ' size=', FFontSize,
      ' slot_em_mm=', FloatToStr(Result));
end;

function TExportFontItem.InkAscent: single;
var
  fi: TTFFileInfo;
  asc, em: single;
begin
  fi := FTTFFontInfo.FontData;
  asc := fi.HHead.Ascender;
  if asc <= 0 then
    asc := fi.OS2Data.sTypoAscender;
  em := asc / fi.Head.UnitsPerEm;
  if em <= 0 then
    em := 0.86;                       { 度量拿不到：按 CJK 字面经验值 0.86em }
  Result := ConvetUnits(em * FFontSize * gTTFontCache.DPI / 72);
end;

{ 行槽内基线偏移（mm）= (槽高 + 字面高) / 2 —— 字面在 1em 的槽里垂直居中。
  这与引擎 TextRect(tlTop) 的 tmAscent 落点相差 < 0.1em（SimHei 0.07em），
  但保证单行/多行居中的上下间隙严格对称（坑 145 的"偏顶"就是这么修的）。 }
function TExportFontItem.BaselineOffset: single;
var
  lh, ia: single;
begin
  lh := LineHeight;
  ia := InkAscent;
  Result := (lh + ia) / 2;
  if GetEnvironmentVariable('LW_PDF_DEBUG') <> '' then
    WriteLn(StdErr, 'LWPDFBASE ', FFontName, ' size=', FFontSize,
      ' inkAsc_mm=', FloatToStr(ia), ' slot_mm=', FloatToStr(lh),
      ' base_mm=', FloatToStr(Result));
end;

constructor TExportFontItem.Create(AOwner: TExportFonts; AFontName: string;
  AFontStyle: TFontStyles);
begin
  inherited Create;
  FOwner:=AOwner;
  FOwner.FList.Add(Self);
  FFontStyle:=AFontStyle;
  FFontName:=AFontName;
  FTTFFontInfo:=gTTFontCache.Find(AFontName, Graphics.fsBold in AFontStyle, Graphics.fsItalic in AFontStyle);
  if not Assigned(FTTFFontInfo) then
    raise Exception.CreateFmt('fpTTF:in gTTFontCache not found font "%s" info.', [AFontName]);
end;

destructor TExportFontItem.Destroy;
begin
  inherited Destroy;
end;

procedure TExportFontItem.Activate;
begin
  FOwner.FOwner.FCurPage.SetFont(FPdfFont, FontSize);
  FOwner.FOwner.FCurPage.SetColor(ColorToPdfColor(FontColor), false);
end;

{ TlrPdfExportFilter }

procedure TlrPdfExportFilter.SetupFonts;
//Find default font name
function DefFontName:string;
const
  DefFontNames : array [1..8] of string =
  // TODO: Check if Arial is better default choice in windows/linux/mac
  {$IFDEF MSWINDOWS}
     ('STSong','FangSong','KaiTi','SimHei','Arial', 'Liberation Sans', 'FreeSans', 'DejaVu Sans');
  {$ELSE}
     ('STSong','FangSong','KaiTi','SimHei','Liberation Sans', 'Arial', 'FreeSans', 'DejaVu Sans');
  {$ENDIF}
var
  i: Integer;
begin
  for i:=1 to 8 do
    if Assigned(gTTFontCache.Find(DefFontNames[i], false, false)) then
    begin
      Result:=DefFontNames[i];
      exit;
    end;
  raise Exception.Create('Not found Sans font');
end;

var
  i: Integer;
  sDefFontName:string;
begin
  sDefFontName:=DefFontName;
  FFontItems.FDefaultFontNormal:=FFontItems.AddItem(sDefFontName, []);
end;

procedure TlrPdfExportFilter.InitFonts;
procedure CreateFontDirList;
{$IFDEF WINDOWS}
var
  s: String;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  s := SHGetFolderPathUTF8(20); // CSIDL_FONTS = 20
  if s <> '' then
    gTTFontCache.SearchPath.Add(s);
  {$ENDIF}
  {$IFDEF linux}
  //tested on Fedora 24
  gTTFontCache.SearchPath.Add('/usr/share/cups/fonts/');
  gTTFontCache.SearchPath.Add('/usr/share/fonts/');
  gTTFontCache.SearchPath.Add('/usr/share/wine/fonts/');
  gTTFontCache.SearchPath.Add('/usr/share/wine/fonts/fonts-gb');
  gTTFontCache.SearchPath.Add('/usr/local/lib/X11/fonts/');
  gTTFontCache.SearchPath.Add(GetUserDir + '.fonts/');
  {$ENDIF}

end;
begin
  if gTTFontCache.Count = 0 then
  begin
    gTTFontCache.BuildFontCacheIgnoresErrors:=true;
    {$IFDEF WINDOWS}
    CreateFontDirList;
    {$ELSE}
    gTTFontCache.ReadStandardFonts;
    gTTFontCache.SearchPath.Add(GetUserDir+'.local/share/fonts');//linuxs要添加这行
    {$ENDIF}
    gTTFontCache.BuildFontCache;
  end;
end;

procedure TlrPdfExportFilter.DoMemoView(View: TfrMemoView);
var
  S, text: String;
  W: Double;
  x, y, hg: single;
  i, j, hs, pgap: Integer;
  ms, src: TStringList;
  fl: boolean;

  function GetTextWidth(str: string): integer;
  begin
    { 这里不能再重设 FontSize：缩字循环会把字号调小后重新量宽 }
    Result := ROUND(ConvetUnits1(FCurFont.TextWidth(str)));
  end;

  { 一行源文本 → 标签转换 + 自动换行，追加进 ms }
  procedure AddWrapped(const ALine: string);
  var
    ss, ss1: string;
    k: Integer;
    tw: single;
    first: boolean;
    pgap2: Integer;
  begin
    ss := ALine;
    //#02<sup></sup>  #03<sub></sub> #04取消上下标粗体斜体 #05粗体<b></b>  #06下划线<u></u>  #07斜体<i></i>
    ss := StringReplace(ss, '<sup>', #02, [rfReplaceAll]);
    ss := StringReplace(ss, '</sup>', #04, [rfReplaceAll]);
    ss := StringReplace(ss, '<sub>', #03, [rfReplaceAll]);
    ss := StringReplace(ss, '</sub>', #04, [rfReplaceAll]);
    ss := StringReplace(ss, '<b>', '', [rfReplaceAll]);
    ss := StringReplace(ss, '</b>', '', [rfReplaceAll]);
    ss := StringReplace(ss, '<u>', '', [rfReplaceAll]);
    ss := StringReplace(ss, '</u>', '', [rfReplaceAll]);
    ss := StringReplace(ss, '<i>', '', [rfReplaceAll]);
    ss := StringReplace(ss, '</i>', '', [rfReplaceAll]);
    k := 1;
    ss1 := '';
    tw := GetTextWidth(ss);
    first := true;
    if tw > View.Width then
    begin
      while k <= UTF8Length(ss) do
      begin
        if first then
          pgap2 := round(GetTextWidth('国') * TfrMemoView(View).ParagraphGap)
        else
          pgap2 := 0;
        { 原实现测的是下一字符 i+1 的宽度、追加的却是当前字符 i，差一错位；
          现在测谁追加谁 }
        if GetTextWidth(ss1 + Utf8Copy(ss, k, 1)) + pgap2
           < View.Width - View.GapX * 2 - View.FrameWidth then
          ss1 := ss1 + Utf8Copy(ss, k, 1)
        else
        begin
          ms.Add(ss1);
          ss1 := Utf8Copy(ss, k, 1);
        end;
        Inc(k);
      end;
      if ss1 <> '' then
        ms.Add(ss1);
    end
    else
      ms.Add(ss);
  end;

begin
  DrawRectView(View);

  S := TfrMemoView(View).URLInfo;
  if LazStartsText('HTTP://', S) or LazStartsText('HTTPS://', S) then
    WriteURL(View.Left, View.Top, View.Width, View.Height, TfrMemoView(View).URLInfo);

  //prepare font
  FCurFont := FFontItems.AddItem(View.Font.Name, View.Font.Style);
  if Assigned(FCurFont) then
  begin
    FCurFont.FontSize := View.Font.Size;
    FCurFont.FontColor := View.Font.Color;
    FCurFont.Activate;
  end;

  if (View is TfrMemoView) and Assigned(FCurFont) then
  begin
    x := View.Left;
    y := View.Top;

    ms := TStringList.Create;
    src := TStringList.Create;
    try
      { <br> 强制换行：先按 <br> 拆行（引擎 outmemo1 同语义）。
        原导出器把 <br> Replace 成 ''，两段文字被拼进一行 }
      for j := 0 to TfrMemoView(View).Memo.Count - 1 do
        frPdfSplitBr(TfrMemoView(View).Memo[j], src);

      if ((TfrMemoView(View).Flags and 2) <> 0) and (src.Count <> 0) then //flWordWrap=2 自动换行
        for j := 0 to src.Count - 1 do
          AddWrapped(src[j])
      else
        ms.Assign(src);

      { fr246 缩字：文字超高自动缩小字号并重新换行（引擎 Draw 同语义，
        fr246 ScaleFontSize / Flags1 bit2 → frflShrinkFont）。
        原导出器没有这个能力，超高时直接溢出格子 }
      if ((TfrMemoView(View).Flags and frflShrinkFont) <> 0) and (View.dy > 0) then
        while (FCurFont.FontSize > 5) and (ms.Count > 0) and
              (ConvetUnits1(FCurFont.LineHeight) * ms.Count +
               TfrMemoView(View).LineSpacing * (ms.Count - 1) > View.dy) do
        begin
          FCurFont.FontSize := FCurFont.FontSize - 1;
          FCurFont.Activate;
          ms.Clear;
          for j := 0 to src.Count - 1 do
            AddWrapped(src[j]);
        end;

      if ms.Count = 0 then
        ms.Add(' ');   { 防 ms[0] 越界（空 memo 的老崩溃点） }

      hs := ms.Count; //行数
      hg := ConvetUnits1(FCurFont.LineHeight);

      if View.Layout = tlTop then  //文字垂直对齐--顶
        y := y + View.gapy;
      if View.Layout = tlCenter then //文字垂直对齐--中
        y := y + (View.dy - (hg * hs + TfrMemoView(View).LineSpacing * (hs - 1))) / 2;
      if View.Layout = tlBottom then //文字垂直对齐--底
        y := y + View.dy - View.gapy - 5 - (hg * hs + TfrMemoView(View).LineSpacing * (hs - 1));
      if GetEnvironmentVariable('LW_PDF_DEBUG') <> '' then
        WriteLn(StdErr, 'LWPDFMEMO layout=', Ord(View.Layout), ' top=', FloatToStr(View.Top),
          ' dy=', FloatToStr(View.dy), ' font=', FCurFont.FontName, '/', FCurFont.FontSize,
          ' lh_mm=', FloatToStr(FCurFont.LineHeight), ' base_mm=', FloatToStr(FCurFont.BaselineOffset),
          ' hg_px=', FloatToStr(hg), ' hs=', hs, ' y0=', FloatToStr(y));

      fl := true;
      for i := 0 to ms.Count - 1 do
      begin
        if fl then
          pgap := round(GetTextWidth('国') * TfrMemoView(View).ParagraphGap)
        else
          pgap := 0;
        text := ms[i];
        if TfrMemoView(View).FirstLine then
          W := TfrMemoView(View).Width - TfrMemoView(View).ParagraphGap - InternalGapX * 2
        else
          W := TfrMemoView(View).Width - InternalGapX * 2;
        if TfrMemoView(View).Justify and not TfrMemoView(View).LastLine then
          WriteTextRectJustify(FCurFont, X + pgap + InternalGapX, Y, W, View.dy, text, true)
        else
          WriteTextRect(FCurFont, X + pgap + InternalGapX, Y, W, text, TfrMemoView(View).Alignment, TfrMemoView(View).Angle);
        y := y + ConvetUnits1(FCurFont.LineHeight) + TfrMemoView(View).LineSpacing;
        fl := false;
      end;
    finally
      { 原实现从未释放 ms：每个 memo 泄漏一个 TStringList，顺手修掉 }
      src.Free;
      ms.Free;
    end;
  end;
end;

procedure TlrPdfExportFilter.ClearImageCache;
var
  i: Integer;
begin
  for i := 0 to High(FImageCache) do
    FreeAndNil(FImageCache[i].Img);
  SetLength(FImageCache, 0);
end;

function TlrPdfExportFilter.FindCachedImage(AImg: TFPCustomImage;
  ARaw: TMemoryStream): Integer;
var
  i: Integer;
  rb: TBytes;
begin
  Result := -1;
  if ARaw <> nil then
  begin
    SetLength(rb, ARaw.Size);
    if ARaw.Size > 0 then
    begin
      ARaw.Position := 0;
      ARaw.ReadBuffer(rb[0], ARaw.Size);
    end;
  end;
  for i := 0 to High(FImageCache) do
  begin
    { 先比原始字节（O(n) 且最可靠） }
    if (ARaw <> nil) and (Length(FImageCache[i].Raw) = Length(rb)) and
       ((Length(rb) = 0) or CompareMem(@FImageCache[i].Raw[0], @rb[0], Length(rb))) then
      Exit(i);
    { 无原始字节（或编码不同但图同）→ 逐像素比对 }
    if PixelsEqual(FImageCache[i].Img, AImg) then
      Exit(i);
  end;
end;

procedure TlrPdfExportFilter.AddImageCache(AImg: TFPCustomImage;
  ARaw: TMemoryStream; AIDX: Integer);
var
  n: Integer;
  E: TExportImageCacheEntry;
begin
  if AImg = nil then Exit;
  n := Length(FImageCache);
  SetLength(FImageCache, n + 1);
  E.Raw := nil;
  if ARaw <> nil then
  begin
    SetLength(E.Raw, ARaw.Size);
    if ARaw.Size > 0 then
    begin
      ARaw.Position := 0;
      ARaw.ReadBuffer(E.Raw[0], ARaw.Size);
    end;
  end;
  E.Img := nil;
  if ARaw = nil then
  begin
    { 无原始字节的图拷贝一份像素：TVirtualGraphic 随视图释放 }
    E.Img := TFPMemoryImage.Create(AImg.Width, AImg.Height);
    E.Img.Assign(AImg);
  end;
  E.IDX := AIDX;
  FImageCache[n] := E;
end;

procedure TlrPdfExportFilter.DoImageView(View: TfrPictureView);
var
  IDX: Integer;
  {$IFDEF LCLNOGUI}
  IP: TPDFImageItem;
  {$ENDIF}

function LoadImage:boolean;
var
  S: TMemoryStream;
  {$IFDEF LCLNOGUI}
  g: TVirtualGraphic;
  nf: Integer;
  {$ENDIF}
begin
  Result:=false;
  {$IFDEF LCLNOGUI}
  if View.Picture.Graphic is TVirtualGraphic then
  begin
    g := TVirtualGraphic(View.Picture.Graphic);
    { 1) 去重：命中缓存的图直接复用已登记的 XObject，不再重复存像素 }
    IDX := FindCachedImage(g.Image, g.RawStream);
    if IDX >= 0 then
    begin
      Result := True;
      Exit;
    end;
    { 2) JPEG 原始流直通（DCTDecode）：免 解码→逐像素→重压缩，
        质量/速度无损。灰度(1)/CMYK(4) 分量 JPEG，fcl-pdf 只按 DeviceRGB
        写字典，必须回退像素路径 }
    nf := 0;
    if g.RawIsJPEG and (poUseRawJPEG in FPDFDocument.Options) then
      nf := JPEGComponentCount(g.RawStream);
    if nf = 3 then
    begin
      g.RawStream.Position := 0;
      IDX := FPDFDocument.Images.AddJPEGStream(g.RawStream, g.Width, g.Height);
    end
    else
    begin
      IP := FPDFDocument.Images.AddImageItem;
      IP.Image := TVirtualGraphic(View.Picture.Graphic).Image;
      { 立即固化像素并断开引用：TfrPictureView 在 ExportData 返回后即被释放，
        若只留引用，写 PDF 时 FImage 已悬空（AddFromStream 同款处理）。
        ImageStreamOptions 带 isoTransparent → alpha 写入 SMask }
      IP.CreateStreamedData(FPDFDocument.ImageStreamOptions);
      IP.DetachImage;
      IDX := IP.Index;
    end;
    AddImageCache(g.Image, g.RawStream, IDX);
    Result := True;
    Exit;
  end;
  {$ENDIF}
  S:=TMemoryStream.Create;
  try
    View.Picture.SaveToStream(S);
    S.Position:=0;
    if View.Picture.Graphic is TJPegImage then
      IDX := FPDFDocument.Images.AddFromStream(S, TFPReaderJPEG, False)
    else
    if View.Picture.Graphic is TPortableNetworkGraphic then
      IDX := FPDFDocument.Images.AddFromStream(S, TFPReaderPNG, False)
    else
      IDX := FPDFDocument.Images.AddFromStream(S, TFPReaderBMP, False);
    Result:=true;
  finally
    S.Free;
  end;
end;

var
  fX, fY, fW, fH: TPDFFloat;
  X, Y, W, H, L: Double;
  R: Extended;
begin
  DrawRectView(View);

  if not ((View.Picture.Graphic = nil) or View.Picture.Graphic.Empty) then
  begin
    if not LoadImage then exit;

    if View.Stretched then
    begin
      X:=View.Left;
      Y:=View.Top;
      W:=View.Width;
      H:=View.Height;

      if View.KeepAspect then
      begin
        R:=FPDFDocument.Images[IDX].Width / FPDFDocument.Images[IDX].Height;
        if (W / H) < R then
        begin
          L := H;
          H := W/R;
          if View.Centered then
            Y := Y + (L - H) / 2;
        end
        else
        begin
          L := W;
          W := H * R;
          if View.Centered then
            X := X + (L - W) / 2;
        end;
      end;
    end
    else
    if View.Centered then
    begin
      if FPDFDocument.Images[IDX].Width < View.dx then
      begin
        X:=View.X + (View.dx - FPDFDocument.Images[IDX].Width) div 2;
        W:=FPDFDocument.Images[IDX].Width;
      end
      else
      begin
        X:=View.x;
        W:=View.dx;
      end;

        if FPDFDocument.Images[IDX].Height < View.dy then
        begin
          Y:=View.y + (View.dy - FPDFDocument.Images[IDX].Height) div 2;
          H:=FPDFDocument.Images[IDX].Height;
        end
        else
        begin
          Y:=View.y;
          H:=View.dy;
        end;
    end
    else
    begin
      X:=View.X;
      Y:=View.Y;
      W:=FPDFDocument.Images[IDX].Width;
      H:=FPDFDocument.Images[IDX].Height;
    end;

    fX:=ConvetUnits(X);
    fY:=ConvetUnits(Y);
    fW:=ConvetUnits(W);
    fH:=ConvetUnits(H);

    FCurPage.DrawImage(fX, fY + fH, fW, fH, IDX);  // left-bottom coordinate of image
  end;
end;

procedure TlrPdfExportFilter.DoLineView(View: TfrLineView);
begin
  DrawRect(View.Left, View.Top, View.Width, View.Height, View.FrameColor, clNone, View.Frames, View.FrameWidth, View.FrameStyle);
end;

procedure TlrPdfExportFilter.DoCheckBoxView(View: TfrCheckBoxView);
var
  C: Boolean;
  GX, GY: Integer;
begin
  DrawRectView(View);
  C:=View.Checked;
  if View.Memo.Count > 0 then
    C:=View.Memo[0] = '1';

  View.CalcGaps;
  GX:= TfrHackView(View).InternalGapX * 2; //View.GapX + View.FrameWidth + 2;
  GY:= TfrHackView(View).InternalGapY * 2; //View.GapY + View.FrameWidth + 2;

  if C then
  begin
    DrawLine(
      View.X + GX,
      View.Y + GY,
      View.X + View.DX - GX * 2,
      View.Y + View.DY - GY * 2,
      View.FrameColor,
      ConvetUnits1(3),
      View.FrameStyle
    );

    DrawLine(
      View.X + View.DX - GX * 2,
      View.Y + GY,
      View.X + GX * 2,
      View.Y + View.DY - GY * 2,
      View.FrameColor,
      ConvetUnits1(3),
      View.FrameStyle
    );
  end;
end;

procedure TlrPdfExportFilter.DoShapeView(View: TfrShapeView);
begin
 case View.ShapeType of
    frstRectangle:
      DrawRect(View.X, View.Y, View.DX, View.DY, View.FrameColor, View.FillColor, [frbLeft, frbTop, frbRight, frbBottom], View.FrameWidth, View.FrameStyle);
    frstRoundRect:
      DrawLRObjectInternal(View);
    frstEllipse:
      DrawEllipse(View.X, View.Y, View.DX, View.DY, View.FrameColor, View.FillColor, View.Frames, View.FrameWidth, View.FrameStyle);
    frstTriangle:
      DrawLRObjectInternal(View);
    frstDiagonal1:
      DrawLine( View.X, View.Y, View.X + View.DX, View.Y + View.DY, View.FrameColor,View.FrameWidth, View.FrameStyle);
    frstDiagonal2:
      DrawLine( View.X + View.DX, View.Y, View.X, View.Y + View.DY, View.FrameColor,View.FrameWidth, View.FrameStyle);
 end;
end;

procedure TlrPdfExportFilter.DoBarCodeView(View: TfrCustomBarCodeView);
var
  FBmp: TLazreportBitmap;
  X, Y: Integer;
begin
  DrawRectView(View);
  FBmp:=View.GenerateBitmap;
  try
    DrawImage(View.X, View.Y, FBmp.Width, FBmp.Height, FBmp);
  finally
    FBmp.Free;
  end;
end;

procedure TlrPdfExportFilter.DoRoundRectView(View: TfrRoundRectView);
begin
//  DrawRectView(View);
  DrawLRObjectInternal(View);
end;

procedure TlrPdfExportFilter.WriteTextRectJustify(AExportFont: TExportFontItem;
  X, Y, W, H: TPDFFloat; const Text: string; Trimmed: boolean);
var
  S: String;
  Arr: TArrUTF8Item;
  AvailWidth, PxSpc, RxSpc, Extra: TPDFFloat;
  WordCount, SpcCount, SpcSize, Cini, CEnd, i: Integer;
  SpaceWidth, FTH: Single;
begin
  //基线相对行顶的偏移（行槽内垂直居中，与 WriteTextRect 同一算法）
  FTH:=AExportFont.BaselineOffset;

  X:=ConvetUnits(X);
  Y:=ConvetUnits(Y);
  W:=ConvetUnits(W);
  H:=ConvetUnits(H);

  AvailWidth:=W;
  // count words
  Arr := UTF8CountWords(Text, WordCount, SpcCount, SpcSize);
  // handle trimmed text
  S := Text;
  if (SpcCount>0) then
  begin
    Cini := 0;
    CEnd := Length(Arr)-1;
    if Trimmed then
    begin
      s := UTF8Trim(Text, [u8tKeepStart]);
      if Arr[CEnd].Space then
      begin
        Dec(CEnd);
        Dec(SpcCount);
      end;
    end;
    AvailWidth := AvailWidth - AExportFont.TextWidth(S);
  end;

  // check if long way is needed
  if (SpcCount>0) and (AvailWidth>0) then
  begin

    SpaceWidth := AExportFont.TextWidth(' ');
    PxSpc := AvailWidth / SpcCount;
    RxSpc := AvailWidth - PxSpc * SpcCount;
    if PxSPC=0 then
    begin
      PxSPC := 1;
      RxSpc := 0;
    end;

    for i:=CIni to CEnd do
      if Arr[i].Space then
      begin
        X := X + Arr[i].Count * SpaceWidth;
        if AvailWidth>0 then
        begin
          Extra := PxSpc;
          if RxSpc>0 then
          begin
            Extra:=Extra + ConvetUnits1(1);
            RxSpc:=RxSpc - ConvetUnits1(1);
          end;
          X := X + Extra;
          AvailWidth:=AvailWidth - Extra;
        end;
      end
      else
      begin
        s := Copy(Text, Arr[i].Index, Arr[i].Count);
        FCurPage.WriteText(X, Y + FTH, S);
        X := X + AExportFont.TextWidth(S)
      end;

  end
  else
    FCurPage.WriteText(X, Y + FTH, S);

  SetLength(Arr, 0);
end;

procedure TlrPdfExportFilter.WriteTextRect(AExportFont: TExportFontItem; X, Y,
  W: TPDFFloat; AText: string; AHAlign: TAlignment; angle: TPDFFloat);
var
  FTW, FTH: Single;
  X1: TPDFFloat;
  Y1, fX, fY, fW: TPDFFloat;
begin
  fX := ConvetUnits(X);
  fY := ConvetUnits(Y);
  fW := ConvetUnits(W);

  //Calc text width（按去掉标记后的纯文本算，标记不占宽度）
  FTW:=AExportFont.TextWidth(AText);
  //基线相对行顶的偏移：行槽内垂直居中（见 BaselineOffset 注释）
  FTH:=AExportFont.BaselineOffset;
  if GetEnvironmentVariable('LW_PDF_DEBUG') <> '' then
    WriteLn(StdErr, 'LWPDFTXT y_px=', FloatToStr(Y), ' fY_mm=', FloatToStr(fY),
      ' base_mm=', FloatToStr(FTH), ' base_px=', FloatToStr(ConvetUnits1(FTH)));

   case AHAlign of
    taLeftJustify:
      begin
        Y1:=fY + FTH;
        X1:=fX;
      end;
    taRightJustify:
      begin
        Y1:=fY + FTH;
        X1:=fX + fW - FTW;
        if X1 < fX then
          X1:=fX;
      end;
    taCenter:
      begin
        Y1:=fY + FTH;
        X1:=fX + fW / 2 - FTW / 2;
        if X1 < fX then
          X1:=fX;
      end;
  end;
  WriteRichText(AExportFont, X1, Y1, AText, angle);
end;

{ 上标/下标绘制。
  标记约定与 lr_class 里 TfrMemoView.Draw 一致：
    #02 此后为上标  #03 此后为下标  #04 取消（回到基线、恢复原字号）
  原来这里是把 <sup>/<sub> 直接删掉，于是 kg/m<sup>3</sup> 印成 kg/m3 ——
  数字掉回基线，看着像「m3」。现在改成逐段绘制：上/下标段用一半字号
  （最小 6pt），并整体上移/下移，效果与屏幕预览一致。 }
procedure TlrPdfExportFilter.WriteRichText(AExportFont: TExportFontItem;
  X1, Y1: TPDFFloat; const AText: string; angle: TPDFFloat);
var
  s, cur, ch: string;
  i, baseSize, smallSize, kind: Integer;
  texts, kinds: TStringList;
  x, lineH: TPDFFloat;

  procedure FlushRun;
  begin
    if cur <> '' then
    begin
      texts.Add(cur);
      kinds.Add(IntToStr(kind));
      cur := '';
    end;
  end;

begin
  s := AText;
  { 标签形态也接住：memo 未经 DoMemoView 处理时仍可能是 <sup>3</sup> }
  s := StringReplace(s, '<sup>', #02, [rfReplaceAll, rfIgnoreCase]);
  s := StringReplace(s, '</sup>', #04, [rfReplaceAll, rfIgnoreCase]);
  s := StringReplace(s, '<sub>', #03, [rfReplaceAll, rfIgnoreCase]);
  s := StringReplace(s, '</sub>', #04, [rfReplaceAll, rfIgnoreCase]);

  if (Pos(#02, s) = 0) and (Pos(#03, s) = 0) then
  begin
    FCurPage.WriteText(X1, Y1, s, angle);
    Exit;
  end;

  texts := TStringList.Create;
  kinds := TStringList.Create;
  try
    kind := 0;
    cur := '';
    for i := 1 to UTF8Length(s) do
    begin
      ch := UTF8Copy(s, i, 1);
      if (ch = #02) or (ch = #03) then
      begin
        FlushRun;
        if ch = #02 then
          kind := 1
        else
          kind := 2;
      end
      else if ch = #04 then
      begin
        FlushRun;
        kind := 0;
      end
      else
        cur := cur + ch;
    end;
    FlushRun;

    baseSize := AExportFont.FontSize;
    smallSize := baseSize div 2;
    if smallSize < 6 then
      smallSize := 6;
    lineH := AExportFont.TextHeight('Wg');

    x := X1;
    for i := 0 to texts.Count - 1 do
    begin
      kind := StrToIntDef(kinds[i], 0);
      if kind = 0 then
        AExportFont.FontSize := baseSize
      else
        AExportFont.FontSize := smallSize;
      AExportFont.Activate;

      if kind = 1 then
        FCurPage.WriteText(x, Y1 - lineH * 0.30, texts[i], angle)
      else if kind = 2 then
        FCurPage.WriteText(x, Y1 + lineH * 0.15, texts[i], angle)
      else
        FCurPage.WriteText(x, Y1, texts[i], angle);

      x := x + AExportFont.TextWidth(texts[i]);
    end;

    { 还原，后面的对象还要用这个字体项 }
    AExportFont.FontSize := baseSize;
    AExportFont.Activate;
  finally
    texts.Free;
    kinds.Free;
  end;
end;

procedure TlrPdfExportFilter.DrawRect(X, Y, W, H: TPDFFloat; ABorderColor,
  AFillColor: TColor; AFrames: TfrFrameBorders; ABorderWidth: TPDFFloat; AFrameStyle: TfrFrameStyle);
var
  fX, fY, fW, fH: Extended;
begin
  if AFrames = [] then
    ABorderColor := clNone;

  if (AFillColor = clNone) and (ABorderColor = clNone) then exit;

  if ABorderColor <> clNone then
    FCurPage.SetColor(ColorToPdfColor(ABorderColor), true);

  if (AFillColor <> clNone) then
    FCurPage.SetColor(ColorToPdfColor(AFillColor), false);

  fW:= ConvetUnits(W);
  fH:= ConvetUnits(H);
  fX:= ConvetUnits(X);
  fY:= ConvetUnits(Y);
  ABorderWidth:=ConvetUnits(ABorderWidth);

  if AFrames <> [] then
    SetFrameStyle(ABorderWidth, AFrameStyle);

  if (AFrames = [frbLeft, frbTop, frbRight, frbBottom]) or (AFillColor <> clNone) then
    FCurPage.DrawRect(fX, fY + fH, fW, fH, ABorderWidth, (AFillColor <> clNone), ((ABorderColor <> clNone) and (AFrames = [frbLeft, frbTop, frbRight, frbBottom])));

  if not (AFrames = [frbLeft, frbTop, frbRight, frbBottom]) then
  begin
    if frbLeft in AFrames then
      FCurPage.DrawLine(fX, fY, fX, fY + fH, ABorderWidth);

    if frbTop in AFrames then
      FCurPage.DrawLine(fX, fY, fX + fW, fY, ABorderWidth);

    if frbRight in AFrames then
      FCurPage.DrawLine(fX + fW, fY, fX + fW, fY + fH, ABorderWidth);

    if frbBottom in AFrames then
      FCurPage.DrawLine(fX, fY + fH, fX + fW, fY + fH, ABorderWidth);
  end;
end;

procedure TlrPdfExportFilter.DrawRectView(AView: TfrView);
begin
  DrawRect(AView.Left, AView.Top, AView.Width, AView.Height, AView.FrameColor, AView.FillColor, AView.Frames, AView.FrameWidth, AView.FrameStyle);
end;

procedure TlrPdfExportFilter.WriteURL(X, Y, W, H: TPDFFloat; AUrlText: string);
begin
  X := ConvetUnits(X);
  Y := ConvetUnits(Y);
  W := ConvetUnits(W);
  H := ConvetUnits(H);
  FCurPage.AddExternalLink(X, Y + H, W, H, AUrlText, false);
end;

procedure TlrPdfExportFilter.DrawLine(X1, Y1, X2, Y2: TPDFFloat;
  ABorderColor: TColor; ABorderWidth: TPDFFloat; AFrameStyle: TfrFrameStyle);
begin
  if (ABorderColor = clNone) then exit;

  if ABorderColor <> clNone then
    FCurPage.SetColor(ColorToPdfColor(ABorderColor), true);

  ABorderWidth := ConvetUnits(ABorderWidth);

  SetFrameStyle(ABorderWidth, AFrameStyle);

  FCurPage.DrawLine(
    ConvetUnits(X1),
    ConvetUnits(Y1),
    ConvetUnits(X2),
    ConvetUnits(Y2),
    ABorderWidth);
end;

procedure TlrPdfExportFilter.DrawEllipse(X, Y, W, H: TPDFFloat; ABorderColor,
  AFillColor: TColor; AFrames: TfrFrameBorders; ABorderWidth: TPDFFloat; AFrameStyle: TfrFrameStyle);
var
  fX, fY, fW, fH: Extended;
begin
  if (AFillColor = clNone) and (ABorderColor = clNone) then exit;

  if ABorderColor <> clNone then
    FCurPage.SetColor(ColorToPdfColor(ABorderColor), true);

  if (AFillColor <> clNone) then
    FCurPage.SetColor(ColorToPdfColor(AFillColor), false);

  fW:= ConvetUnits(W);
  fH:= ConvetUnits(H);
  fX:= ConvetUnits(X);
  fY:= ConvetUnits(Y);
  ABorderWidth:=ConvetUnits(ABorderWidth);

  SetFrameStyle(ABorderWidth, AFrameStyle);

  FCurPage.DrawEllipse(fX, fY + fH, fW, fH, ABorderWidth, (AFillColor <> clNone), (ABorderColor <> clNone))
end;

procedure TlrPdfExportFilter.DrawImage(X, Y, W, H: integer; ABmp: TLazreportBitmap);
var
  X1, Y1, W1, H1: TPDFFloat;
  S: TMemoryStream;
  IDX: Integer;
begin
  begin
    S:=TMemoryStream.Create;
    try
      ABmp.SaveToStream(S);
      S.Position:=0;
      IDX := FPDFDocument.Images.AddFromStream(S, TFPReaderBMP, False);
      X1:=ConvetUnits(X);
      Y1:=ConvetUnits(Y);
      W1 := ConvetUnits(W); // FPDFDocument.Images[IDX].Width);
      H1 := ConvetUnits(H); // FPDFDocument.Images[IDX].Height);
      FCurPage.DrawImage(X1, Y1 + H1, W1, H1, IDX);  // left-bottom coordinate of image
    finally
      S.Free;
    end;
  end;
end;

procedure TlrPdfExportFilter.DoBarCodeExView(View: TfrView);
begin
   //TfrBarCodeExView;
end;

procedure TlrPdfExportFilter.DrawLRObjectInternal(View: TfrView);
var
  FBmp: TLazReportBitmap;
  X, Y: Integer;
begin
  X:=View.X;
  Y:=View.Y;
  FBmp:=TLazReportBitmap.Create;
  try
    FBmp.Width:=View.DX + 1;
    FBmp.Height:=View.DY + 1;
    FBmp.Canvas.Brush.Color := clWhite;
    FBmp.Canvas.Brush.style := bsSolid;
    FBmp.Canvas.FillRect(0, 0, FBmp.Width, FBmp.Height);
    View.X:=0;
    View.Y:=0;
    View.Draw(FBmp.Canvas);
    DrawImage(X, Y, FBmp.Width, FBmp.Height, FBmp);
  finally
    FBmp.Free;
  end;
end;

procedure TlrPdfExportFilter.SetFrameStyle(ABorderWidth: TPDFFloat; AFrameStyle: TfrFrameStyle);
begin
  case AFrameStyle of
    frsDash: FCurPage.SetPenStyle(ppsDash, ABorderWidth);
    frsDot: FCurPage.SetPenStyle(ppsDot, ABorderWidth);
    frsDashDot: FCurPage.SetPenStyle(ppsDashDot, ABorderWidth);
    frsDashDotDot: FCurPage.SetPenStyle(ppsDashDotDot, ABorderWidth);
    else
      FCurPage.SetPenStyle(ppsSolid, ABorderWidth)
  end;
end;

constructor TlrPdfExportFilter.Create(AStream: TStream);
begin
  inherited Create(AStream);
  FPDFDocument:=TPDFDocument.Create(nil);
  FFontItems:=TExportFonts.Create(Self);
  InitFonts;
end;

destructor TlrPdfExportFilter.Destroy;
begin
  ClearImageCache;
  FreeAndNil(FFontItems);
  FreeAndNil(FPDFDocument);
  inherited Destroy;
end;

procedure TlrPdfExportFilter.OnBeginDoc;
begin
  inherited OnBeginDoc;
  FCurPageNo:=-1;
  FPDFDocument.Infos.Title := CurReport.Title;
  FPDFDocument.Infos.Author := CurReport.ReportAutor;
  FPDFDocument.Infos.Producer := Application.Title;
  FPDFDocument.Infos.Keywords := CurReport.KeyWords;
  FPDFDocument.Infos.ApplicationName := ApplicationName;
  FPDFDocument.Infos.CreationDate := Now;

  { poCompressImages：图像像素流 FlateDecode 压缩（fcl-pdf 默认已含，
    显式写出防止调用方清掉 Options 后裸像素入库） }
  FPDFDocument.Options:=FPDFDocument.Options + [poPageOriginAtTop, poUseRawJPEG, poSubsetFont, poUseImageTransparency, poCompressImages];
  FPDFDocument.DefaultOrientation := ppoPortrait;

  FPDFDocument.StartDocument;
  FCurSection := FPDFDocument.Sections.AddSection;

  SetupFonts;
end;

procedure TlrPdfExportFilter.OnEndDoc;
begin
  inherited OnEndDoc;
  FPDFDocument.SaveToStream(Stream);
end;

procedure TlrPdfExportFilter.OnBeginPage;
var
  lrPg: PfrPageInfo;
begin
  inherited OnBeginPage;
  Inc(FCurPageNo);
  FCurPage := FPDFDocument.Pages.AddPage;
  FCurPage.UnitOfMeasure := uomMillimeters; //normal work only whis mm ??
  FCurSection.AddPage(FCurPage);

  //setup page size
  lrPg:=CurReport.EMFPages[FCurPageNo];
  case lrPg^.pgSize of
    9:FCurPage.PaperType := ptA4;
    11:FCurPage.PaperType := ptA5;
    1,2:FCurPage.PaperType := ptLetter;
    5:FCurPage.PaperType := ptLegal;
    7:FCurPage.PaperType := ptExecutive;
    //:FCurPage.PaperType := ptComm10;
    37:FCurPage.PaperType := ptMonarch;
    27:FCurPage.PaperType := ptDL;
    28:FCurPage.PaperType := ptC5;
    34:FCurPage.PaperType := ptB5;
  else
    FCurPage.PaperType := ptA4;
  end;

  if lrPg^.pgOr in [poPortrait, poReversePortrait] then
    FCurPage.Orientation:=ppoPortrait
  else //poReverseLandscape, poLandscape,
    FCurPage.Orientation:=ppoLandscape;
end;

procedure TlrPdfExportFilter.OnEndPage;
begin
  inherited OnEndPage;
end;

procedure TlrPdfExportFilter.OnData(x, y: Integer; View: TfrView);
begin
  InternalGapX:=2 + View.GapX;
  InternalGapY:=2 + View.GapY;

  if (View is TfrRoundRectView) then
    DoRoundRectView(TfrRoundRectView(View))
  else
  if (View is TfrMemoView) then
    DoMemoView(TfrMemoView(View))
  else
  if (View is TfrPictureView) then
    DoImageView(TfrPictureView(View))
  else
  if (View is TfrLineView) then
    DoLineView(TfrLineView(View))
  else
  if (View is TfrCheckBoxView) then
    DoCheckBoxView(TfrCheckBoxView(View))
  else
  if (View is TfrShapeView) then
    DoShapeView(TfrShapeView(View))
  else
  if (View is TfrCustomBarCodeView) then
    DoBarCodeView(TfrCustomBarCodeView(View))

    ;
end;

procedure TlrPdfExportFilter.OnText(x, y: Integer; const Text: String;
  View: TfrView);
var
  W: Double;
begin
  if (View is TfrMemoView) and Assigned(FCurFont) then
  begin
    case TfrMemoView(View).Angle of
      90, 180:
        if TfrMemoView(View).FirstLine then
          W:=FCurFont.TextHeight(Text)
        else
          W:=FCurFont.TextHeight(Text);
      else
        if TfrMemoView(View).FirstLine then
          W:=TfrMemoView(View).Width - TfrMemoView(View).ParagraphGap - InternalGapX * 2
        else
          W:=TfrMemoView(View).Width - InternalGapX * 2
    end;

    case TfrMemoView(View).Angle of
      90, 180:
        if TfrMemoView(View).Justify and not TfrMemoView(View).LastLine then
          WriteTextRectJustify(FCurFont, X + InternalGapX + FCurFont.FontSize, Y - FCurFont.FontSize, W, View.dy, Text, true)
        else
          WriteTextRect(FCurFont, X + InternalGapX + FCurFont.FontSize, Y - FCurFont.FontSize, W, Text, TfrMemoView(View).Alignment, TfrMemoView(View).Angle);
      else
        if TfrMemoView(View).Justify and not TfrMemoView(View).LastLine then
          WriteTextRectJustify(FCurFont, X + InternalGapX, Y, W, View.dy, Text, true)
        else
          WriteTextRect(FCurFont, X + InternalGapX, Y, W, Text, TfrMemoView(View).Alignment, TfrMemoView(View).Angle);
    end;
  end;
end;

procedure TlrPdfExportFilter.OnExported(x, y: Integer; View: TfrView);
begin
end;

initialization
  frRegisterExportFilter(TlrPdfExportFilter, 'PDF file (*.pdf)', '*.pdf');
end.

