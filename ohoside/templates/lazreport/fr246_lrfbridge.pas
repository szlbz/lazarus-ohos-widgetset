unit fr246_lrfbridge;

{******************************************************************
  frf -> lrf 桥接：把 fr246 定制版 .FRF 转成 LazReport 可用于设计器/预览的 .LRF(XML)

  为什么需要：
    LazReport 报表引擎与设计器是完整跨平台的（LCL 抽象层，GTK2/GTK3/Qt5/Qt6/
    win32 均可运行），但它读不懂 fr246 定制版的二进制 frf。本单元把 fr246_frf
    解析出的对象树导出为 LazReport 的 XML 报表格式，从而复用其设计器与预览器。

  单位：两者同源，坐标均为 0.1mm 的内部单位（实测 frf 横向 A4 = 2970x2100，
        margins=72），因此 x/y/dx/dy 直接映射，不做缩放。

  转换范围（结构级）：
    页面尺寸/方向/边距、对象名/类型/可见性/坐标、Memo 文本、Script、Tag、
    FormatStr、字体名。
    未映射：自定义四边框细节、图片二进制、交叉表/大写金额等定制对象语义、
    数据源连接与变量、脚本高亮。定制对象一律降级为 TfrMemoView 以保留文本。
    因此转换后建议在 LazReport 设计器中做一次版面复核。

  注意：这是「单向导出」。要保留 Delphi 端可打开的原始文件，请始终以 .FRF
        为源、以 fr246_frf 的字节保真 SaveToFile 回存，不要用本单元回写。
        平台限制、构建方式与 widgetset 矩阵见 tools\build-linux.sh 头部说明。
 ******************************************************************}

{$mode objfpc}{$H+}
{$I fr246_defines.inc}

interface

uses
  Classes, SysUtils, fr246_frf;

function fr246DocToLRF(ADoc: Tfr246FRFDoc; AStream: TStream;
                       out ALog: string): Boolean;
function fr246FRFToLRF(const AFrfFile, ALrfFile: string;
                       out ALog: string): Boolean;

implementation

function XmlEsc(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    case S[I] of
      '&':  Result := Result + '&amp;';
      '<':  Result := Result + '&lt;';
      '>':  Result := Result + '&gt;';
      '"':  Result := Result + '&quot;';
      '''': Result := Result + '&apos;';
      #13:  Result := Result + '&#xD;';
      #10:  Result := Result + '&#xA;';
      #9:   Result := Result + '&#x9;';
    else
      if S[I] < #32 then Result := Result + ''
      else Result := Result + S[I];
    end;
end;

function JoinMemo(Lines: TStrings): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Lines.Count - 1 do
  begin
    if I > 0 then Result := Result + #13#10;
    Result := Result + Lines[I];
  end;
end;

{ fr246 专用文字标记转 QF 标记（QF OutLine 绘制前替换为控制符，showchar 执行）：
    '~' 上标   '_' 下标   '|' 取消上下标   —— 见 fr246 FR_Class.pas showchar
  转为 <sup>..</sup> / <sub>..</sub>。注意 XML 属性值不允许裸 '<'，
  故标签以 &lt;..&gt; 实体形式写入，TXMLConfig 读回后还原为真实标记。 }
function ConvertMarkers(const S: string): string;
var
  I: Integer;
  Seg, OpenTag: string;

  procedure FlushSeg;
  begin
    if Seg <> '' then
    begin
      Result := Result + XmlEsc(Seg);
      Seg := '';
    end;
  end;

begin
  Result := '';
  Seg := '';
  OpenTag := '';
  for I := 1 to Length(S) do
  begin
    case S[I] of
      '~', '_':
        begin
          FlushSeg;
          if OpenTag <> '' then
            Result := Result + '&lt;/' + OpenTag + '&gt;';
          if S[I] = '~' then OpenTag := 'sup' else OpenTag := 'sub';
          Result := Result + '&lt;' + OpenTag + '&gt;';
        end;
      '|':
        begin
          FlushSeg;
          if OpenTag <> '' then
          begin
            Result := Result + '&lt;/' + OpenTag + '&gt;';
            OpenTag := '';
          end;
        end;
    else
      Seg := Seg + S[I];
    end;
  end;
  FlushSeg;
  if OpenTag <> '' then
    Result := Result + '&lt;/' + OpenTag + '&gt;';
end;

{ fr246 的 TColor 直接按 Delphi 的 '$00BBGGRR' 文本写出，
  LazReport 的 StringToColor 能原样解析，避免颜色名映射不全 }
function ColorStr(C: LongInt): string;
begin
  Result := '$' + IntToHex(Cardinal(C), 8);
end;

{ 浮点必须用 '.' 作小数点（XML 里不能出现本地化逗号） }
function FloatStr(const V: Single): string;
begin
  Result := FloatToStrF(V, ffFixed, 12, 3);
  Result := StringReplace(Result, ',', '.', [rfReplaceAll]);
end;

{ fr246 FrameLine.Style: 低 4 位 = TPenStyle(0..4)，$10 = frftDouble 双线 }
function FrameStyleName(Style: Byte): string;
begin
  if (Style and $10) <> 0 then Exit('frsDouble');
  case Style and $0F of
    1: Result := 'frsDash';
    2: Result := 'frsDot';
    3: Result := 'frsDashDot';
    4: Result := 'frsDashDotDot';
  else
    Result := 'frsSolid';
  end;
end;

{ 计算一条视图的边框集合，并给出 LazReport 需要的样式/线宽/颜色。
  fr246 有两条路径：
    * ver>=29 且 Minor>=3：四边各自 Visible/Style/Color/Width；
    * 更早：FrameTyp 位集（$4 左、$8 上、$1 右、$2 下）+ 统一样式。
  LazReport 只能一套样式，取第一条可见边的属性（真实报表里四边一致）。 }
function FrameBorders(O: Tfr246FRFObject; out Style: string; out Width: Single;
  out Color: LongInt): string;
const
  NAMES: array[0..3] of string = ('frbLeft', 'frbTop', 'frbRight', 'frbBottom');
var
  I: Integer;
  Vis: array[0..3] of Boolean;
begin
  if O.HasFrameLines then
  begin
    for I := 0 to 3 do Vis[I] := O.FrameLines[I].Visible;
    Style := 'frsSolid';
    Width := 0;
    Color := 0;
    for I := 0 to 3 do
      if Vis[I] then
      begin
        Style := FrameStyleName(O.FrameLines[I].Style);
        Width := O.FrameLines[I].Width;
        Color := O.FrameLines[I].Color;
        Break;
      end;
  end
  else
  begin
    Vis[0] := (O.FrameTyp and $4) <> 0;
    Vis[1] := (O.FrameTyp and $8) <> 0;
    Vis[2] := (O.FrameTyp and $1) <> 0;
    Vis[3] := (O.FrameTyp and $2) <> 0;
    Style := FrameStyleName(O.FrameStyle);
    Width := O.FrameWidth;
    Color := O.FrameColor;
  end;
  Result := '';
  for I := 0 to 3 do
    if Vis[I] then
    begin
      if Result <> '' then Result := Result + ',';
      Result := Result + NAMES[I];
    end;
end;

{ fr246 的 Band 类型就存在 FrameTyp 里（TfrBandType(FrameTyp)），
  两边枚举顺序一致，按序号映射为名字 }
function BandTypeName(ATyp: Integer): string;
const
  NAMES: array[0..22] of string = (
    'btReportTitle', 'btReportSummary', 'btPageHeader', 'btPageFooter',
    'btMasterHeader', 'btMasterData', 'btMasterFooter',
    'btDetailHeader', 'btDetailData', 'btDetailFooter',
    'btSubDetailHeader', 'btSubDetailData', 'btSubDetailFooter',
    'btOverlay', 'btColumnHeader', 'btColumnFooter',
    'btGroupHeader', 'btGroupFooter',
    'btCrossHeader', 'btCrossData', 'btCrossFooter', 'btChild', 'btNone');
begin
  if (ATyp >= 0) and (ATyp <= High(NAMES)) then Result := NAMES[ATyp]
  else Result := 'btMasterData';
end;

{ fr246 与 LazReport 的对齐字布局相同（xxxLLRAA）：
  低 2 位 AA = 水平对齐（0 左 1 右 2 中 3 两端）；
  bit2 ($4)  = R  竖排文字（LazReport Angle=90）；
  bit3/4 ($8/$10) = LL 垂直布局（$8=tlCenter，$10=tlBottom，0=tlTop） }
function AlignName(A: LongInt): string;
begin
  case A and 3 of
    1: Result := 'taRightJustify';
    2: Result := 'taCenter';
  else
    Result := 'taLeftJustify';
  end;
end;

function LayoutName(A: LongInt): string;
begin
  case (A shr 3) and 3 of
    1: Result := 'tlCenter';
    2: Result := 'tlBottom';
  else
    Result := 'tlTop';
  end;
end;

function AngleValue(A: LongInt): Integer;
begin
  if (A and 4) <> 0 then Result := 90 else Result := 0;
end;

function IsJustify(A: LongInt): Boolean;
begin
  Result := (A and 3) = 3;
end;

{ fr246 对象 Flags -> LazReport 对象 Flags 位映射。
  两边仅低 4 位同义：$1 Stretched $2 WordWrap $4 WordBreak $8 AutoSize。
  fr246：$10 TextOnly $20 SuppressRepeated $40 HideZeros $80 Underlines
         $100 RTLReading $400 PrintFrame $800 PrintVisible $1000 MergeRepeated
  LazReport：$10 HideDuplicates $80 HideZeros（其余为运行时/无对应）。
  frflShrinkFont=$2000：fr246 ScaleFontSize（Flags1 bit2）→ 自动缩小字号 }
const
  frflShrinkFont = $2000;

function MapFlags(AFrfFlags, AFrfFlags1: LongInt): Integer;
begin
  Result := AFrfFlags and ($01 or $02 or $04 or $08);
  if (AFrfFlags and $20) <> 0 then Result := Result or $10; // SuppressRepeated -> HideDuplicates
  if (AFrfFlags and $40) <> 0 then Result := Result or $80; // HideZeros
  if (AFrfFlags1 and $4) <> 0 then Result := Result or frflShrinkFont;
end;

{ fr246 字体样式位：$1 斜 $2 粗 $4 下划线 $8 删除线 }
function FontStyleSet(S: Word): string;
  procedure Add(const N: string);
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + N;
  end;
begin
  Result := '';
  if (S and $2) <> 0 then Add('fsBold');
  if (S and $1) <> 0 then Add('fsItalic');
  if (S and $4) <> 0 then Add('fsUnderline');
  if (S and $8) <> 0 then Add('fsStrikeOut');
end;

function LRClassName(AType: Byte): string;
begin
  case AType of
    GT_MEMO, GT_CROSS, GT_MONEYMEMO, GT_ADDIN: Result := 'TfrMemoView';
    GT_PICTURE:   Result := 'TfrPictureView';
    GT_BAND:      Result := 'TfrBandView';
    GT_SUBREPORT: Result := 'TfrSubReportView';
    GT_LINE:      Result := 'TfrLineView';
  else Result := 'TfrMemoView';
  end;
end;

function LRTyp(AType: Byte): string;
begin
  case AType of
    GT_MEMO, GT_CROSS, GT_MONEYMEMO, GT_ADDIN: Result := 'gtMemo';
    GT_PICTURE:   Result := 'gtPicture';
    GT_BAND:      Result := 'gtBand';
    GT_SUBREPORT: Result := 'gtSubReport';
    GT_LINE:      Result := 'gtLine';
  else Result := 'gtMemo';
  end;
end;

procedure W(S: TStream; const L: string);
begin
  if L <> '' then S.WriteBuffer(L[1], Length(L));
end;

procedure WL(S: TStream; const L: string);
begin
  W(S, L + LineEnding);
end;

function fr246DocToLRF(ADoc: Tfr246FRFDoc; AStream: TStream;
  out ALog: string): Boolean;
var
  P, I, ObjCount: Integer;
  Pg: Tfr246FRFPage;
  O: Tfr246FRFObject;
  Ori: string;
  Degraded: Integer;
  Borders, FStyleName: string;
  FWidth: Single;
  FColor: LongInt;
begin
  Result := False;
  ALog := '';
  Degraded := 0;
  try
    WL(AStream, '<?xml version="1.0" encoding="utf-8"?>');
    WL(AStream, '<CONFIG>');
    WL(AStream, '  <LazReport>');
    WL(AStream, '    <Version Value="25"/>');
    WL(AStream, '    <Title Value="' + XmlEsc(ADoc.ReportInfo.Title) + '"/>');
    WL(AStream, '    <Subject Value=""/>');
    WL(AStream, '    <KeyWords Value=""/>');
    WL(AStream, '    <Comments Value="' + XmlEsc(ADoc.ReportInfo.Comment) +
                ' [由 fr246laz 从定制版 FRF 转换]"/>');
    WL(AStream, '    <ReportAutor Value="' + XmlEsc(ADoc.ReportInfo.Author) + '"/>');
    WL(AStream, '    <Pages>');
    WL(AStream, '      <PrintToDefault Value="' +
                BoolToStr(ADoc.PrintToDefault <> 0, True) + '"/>');
    WL(AStream, '      <DoublePass Value="' +
                BoolToStr(ADoc.DoublePass <> 0, True) + '"/>');
    WL(AStream, '      <SelectedPrinter Value="' + XmlEsc(ADoc.PrinterName) + '"/>');
    WL(AStream, '      <PageCount Value="' + IntToStr(ADoc.PageCount) + '"/>');

    for P := 0 to ADoc.PageCount - 1 do
    begin
      Pg := ADoc.GetPage(P);
      if Pg = nil then Continue;
      if Pg.Orientation = 1 then Ori := 'poLandscape' else Ori := 'poPortrait';
      WL(AStream, '      <Page' + IntToStr(P + 1) + '>');
      WL(AStream, '        <Name Value="' + XmlEsc(Pg.Name) + '"/>');
      WL(AStream, '        <ClassName Value="TfrPageReport"/>');
      WL(AStream, '        <Visible Value="1"/>');
      { 页面尺寸透传（0.1mm）：写死 1 会让 QF 依赖 PgSize 查虚拟打印机纸张表，
        自定义纸张(pgSize=256)时尺寸全丢；此处值与 fr2.46 的 ChangePaper 一致 }
      WL(AStream, '        <Width Value="' + IntToStr(Pg.PgWidth) + '"/>');
      WL(AStream, '        <Height Value="' + IntToStr(Pg.PgHeight) + '" PageType="0"/>');
      WL(AStream, '        <PgSize Value="' + IntToStr(Pg.PgSize) + '"/>');
      WL(AStream, '        <Margins>');
      WL(AStream, '          <left Value="' + IntToStr(Pg.Margins[0]) + '"/>');
      WL(AStream, '          <Top Value="' + IntToStr(Pg.Margins[1]) + '"/>');
      WL(AStream, '          <Right Value="' + IntToStr(Pg.Margins[2]) + '"/>');
      WL(AStream, '          <Bottom Value="' + IntToStr(Pg.Margins[3]) + '"/>');
      WL(AStream, '        </Margins>');
      WL(AStream, '        <Orientation Value="' + Ori + '"/>');
      WL(AStream, '        <UseMargins Value="' +
                  BoolToStr(Pg.UseMargins <> 0, True) + '"/>');
      WL(AStream, '        <PrintToPrevPage Value="' +
                  BoolToStr(Pg.PrintToPrevPage <> 0, True) + '"/>');
      WL(AStream, '        <ColCount Value="' + IntToStr(Pg.ColCount) + '"/>');
      WL(AStream, '        <ColGap Value="' + IntToStr(Pg.ColGap) + '"/>');
      WL(AStream, '        <LayoutOrder Value="loColumns"/>');

      ObjCount := 0;
      if Pg.Objects <> nil then ObjCount := Pg.Objects.Count;
      WL(AStream, '        <ObjectCount Value="' + IntToStr(ObjCount) + '"/>');

      for I := 0 to ObjCount - 1 do
      begin
        O := Tfr246FRFObject(Pg.Objects[I]);
        if (O.ObjType = GT_CROSS) or (O.ObjType = GT_MONEYMEMO) or
           (O.ObjType = GT_ADDIN) then Inc(Degraded);

        { 边框：fr246 的表格线在四边 FrameLine 里，必须逐边映射，
          否则 LazReport 里所有单元格都会变成无框文本（版面塌掉） }
        Borders := FrameBorders(O, FStyleName, FWidth, FColor);
        if FWidth <= 0 then FWidth := 1;

        WL(AStream, '        <Object' + IntToStr(I + 1) + '>');
        WL(AStream, '          <Name Value="' + XmlEsc(O.Name) + '"/>');
        WL(AStream, '          <ClassName Value="' + LRClassName(O.ObjType) + '"/>');
        WL(AStream, '          <Visible Value="' + BoolToStr(O.Visible <> 0, True) + '"/>');
        WL(AStream, '          <Typ Value="' + LRTyp(O.ObjType) + '"/>');
        WL(AStream, '          <StreamMode Value="0"/>');
        WL(AStream, '          <Size>');
        WL(AStream, '            <Left Value="' + IntToStr(O.X) + '"/>');
        WL(AStream, '            <Top Value="' + IntToStr(O.Y) + '"/>');
        WL(AStream, '            <Width Value="' + IntToStr(O.DX) + '"/>');
        WL(AStream, '            <Height Value="' + IntToStr(O.DY) + '"/>');
        WL(AStream, '          </Size>');
        WL(AStream, '          <Flags Value="' + IntToStr(MapFlags(O.Flags, O.Flags1)) + '"/>');
        WL(AStream, '          <FillColor Value="' + ColorStr(O.FillColor) + '"/>');
        WL(AStream, '          <Frames>');
        WL(AStream, '            <FrameColor Value="' + ColorStr(FColor) + '"/>');
        WL(AStream, '            <FrameStyle Value="' + FStyleName + '"/>');
        WL(AStream, '            <FrameWidth Value="' + FloatStr(FWidth) + '"/>');
        WL(AStream, '            <FrameBorders Value="' + Borders + '"/>');
        WL(AStream, '            <Restrictions Value="[]"/>');
        WL(AStream, '          </Frames>');
        WL(AStream, '          <Data>');
        WL(AStream, '            <Format Value="' + IntToStr(O.Format) + '"/>');
        WL(AStream, '            <FormatStr Value="' + XmlEsc(O.FormatStr) + '"/>');
        WL(AStream, '            <Memo Value="' + ConvertMarkers(JoinMemo(O.Memo)) + '"/>');
        WL(AStream, '            <Script Value="' + XmlEsc(JoinMemo(O.Script)) + '"/>');
        WL(AStream, '          </Data>');
        WL(AStream, '          <Tag Value="' + XmlEsc(O.Tag) + '"/>');
        WL(AStream, '          <FURLInfo Value=""/>');
        WL(AStream, '          <Font>');
        if (O.HasFont) and (O.FontName <> '') then
          WL(AStream, '            <Name Value="' + XmlEsc(O.FontName) + '"/>')
        else
          WL(AStream, '            <Name Value="Arial"/>');
        if (O.HasFont) and (O.FontSize > 0) then
          WL(AStream, '            <Size Value="' + IntToStr(O.FontSize) + '"/>')
        else
          WL(AStream, '            <Size Value="10"/>');
        if O.HasFont then
        begin
          WL(AStream, '            <Color Value="' + ColorStr(O.FontColor) + '"/>');
          if O.Charset > 0 then
            WL(AStream, '            <Charset Value="' + IntToStr(O.Charset) + '"/>')
          else
            WL(AStream, '            <Charset Value="1"/>');
          WL(AStream, '            <Style Value="' + FontStyleSet(O.FontStyle) + '"/>');
        end
        else
        begin
          WL(AStream, '            <Color Value="clBlack"/>');
          WL(AStream, '            <Charset Value="1"/>');
          WL(AStream, '            <Style Value=""/>');
        end;
        WL(AStream, '          </Font>');
        if O.HasFont then
          WL(AStream, '          <Alignment Value="' + AlignName(O.Alignment) + '"/>')
        else
          WL(AStream, '          <Alignment Value="taLeftJustify"/>');
        WL(AStream, '          <Layout Value="' + LayoutName(O.Alignment) + '"/>');
        WL(AStream, '          <Angle Value="' + IntToStr(AngleValue(O.Alignment)) + '"/>');
        WL(AStream, '          <Justify Value="' + BoolToStr(IsJustify(O.Alignment), True) + '"/>');
        if O.ObjType = GT_BAND then
        begin
          WL(AStream, '          <BandType Value="' + BandTypeName(O.FrameTyp) + '"/>');
          WL(AStream, '          <Condition Value=""/>');
          WL(AStream, '          <DatasetStr Value=""/>');
        end;
        WL(AStream, '        </Object' + IntToStr(I + 1) + '>');
      end;
      WL(AStream, '      </Page' + IntToStr(P + 1) + '>');
    end;

    WL(AStream, '    </Pages>');
    WL(AStream, '  </LazReport>');
    WL(AStream, '</CONFIG>');

    ALog := '转换完成: ' + IntToStr(ADoc.PageCount) + ' 页 / ' +
            IntToStr(ADoc.ObjectCount) + ' 对象';
    if Degraded > 0 then
      ALog := ALog + '; 有 ' + IntToStr(Degraded) +
              ' 个定制对象降级为 TfrMemoView（交叉表/大写金额/插件），需在设计器中复核';
    Result := True;
  except
    on E: Exception do ALog := '转换失败: ' + E.Message;
  end;
end;

function fr246FRFToLRF(const AFrfFile, ALrfFile: string;
  out ALog: string): Boolean;
var
  Doc: Tfr246FRFDoc;
  S: TFileStream;
begin
  Result := False;
  Doc := Tfr246FRFDoc.Create;
  try
    try
      Doc.LoadFromFile(AFrfFile);
    except
      on E: Exception do
      begin
        ALog := 'FRF 读取失败: ' + E.Message;
        Exit;
      end;
    end;
    if not Doc.ParsedOK then
    begin
      ALog := 'FRF 解析失败: ' + Doc.LastError;
      Exit;
    end;
    S := TFileStream.Create(ALrfFile, fmCreate);
    try
      Result := fr246DocToLRF(Doc, S, ALog);
    finally
      S.Free;
    end;
    if Result then
      ALog := ALog + '; 源版本 ' + Doc.VersionLabel;
  finally
    Doc.Free;
  end;
end;

end.
