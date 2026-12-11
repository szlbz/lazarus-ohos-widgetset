unit fr246_frf;

{******************************************************************
  fr246laz -- fr246 定制版 .FRF 二进制格式兼容层（移植核心）

  为什么需要这一层
  ----------------
  Lazarus 自带的 LazReport 虽与 FastReport 同源，实现的是 2.32/2.4 标准 frf；
  而 fr246 这份源码是深度定制分支，FR_Class.pas 中：

    frCurrentVersion = 33;  frMinorVersion = 7;  (标准版 23，且无次版本字节)
    ReadMemo(): >=33 -> frReadMemo33 (UTF-16LE)
                >=32 -> frReadMemo32 (UTF-16LE + 'UTF8' 前缀)
                >=23 -> frReadMemo   (单字节 ANSI)
                其余 -> frReadMemo22 (2.2 流式)
    frWriteString: UnicodeString -> AnsiString（中文 Windows 下为 GBK/CP936）
    frWriteMemo : 按 n * SizeOf(Char) 写，即 UTF-16LE

  实测 C:\111\report 的 110 个真实报表：
    92 个 frVersion=31/minor=7，18 个 33/minor=7；
    31/7 文件里 Memo 编码是混合的（UTF-16LE 与 ANSI 并存），
    页面脚本也普遍是 UTF-16LE，而 TfrPage.LoadFromStream 却按 ANSI 读 ——
    这正是"frf 和原版本已不太兼容"的根因，也说明不能按版本号硬分派编码。

  此外 TfrPages/TfrPage.SaveToStream 无条件写 ReportInfo 与背景图字段，
  LoadFromStream 却只在 (ver>28 and minor>0)、(ver>=29 and minor>=4) 时读回。
  故本层严格以「文件头版本号 + 实际字节布局」为准。

  设计要点
  --------
  1) 整数一律显式小端读写（frf 是 x86 格式），大端 Linux 上结果一致。
  2) Memo 编码 Auto 回溯探测：两种编码都试，取能自洽走完分隔符的那一套。
  3) 字节保真：ver>23 每个对象记录带 4 字节「下一对象绝对偏移」，
     据此把对象数据区原样切片。未改动时 SaveToFile 直接回放原始字节，
     100% 二进制无损，Delphi 端可原样打开。
  4) 修改文本时采用「定点区间替换」：只重写 Name/FormatStr/Memo/Script/Tag
     等变长字段，其余字节（含 FrameWidth 的位模式技巧、字体、图片等对象
     特有字段）原样保留；并按原 Memo 编码写回、保持原 frVersion/minor。
  5) 纯 FPC + LazUtils，不引用 VCL / LCL GUI 单元，Win/Linux/GTK/Qt 皆可用。

  参考：fr246\source\FR_Class.pas (TfrReport/TfrPages/TfrPage/TfrView 的
        LoadFromStream/SaveToStream)、fr_Utils.pas (frRead*/frWrite*)。
 ******************************************************************}

{$mode objfpc}{$H+}
{$I fr246_defines.inc}

interface

uses
  Classes, SysUtils, LConvEncoding;

const
  FR_VER_22         = 22;
  FR_VER_23         = 23;   { 标准 2.3/2.4 基线 }
  FR_VER_24         = 24;   { 增加 Restrictions/Tag/gap/BandAlign }
  FR_VER_27         = 27;   { 增加 Flags1、Taodas }
  FR_VER_29         = 29;   { 增加次版本、独立四边框、背景图 }
  FR_VER_31         = 31;
  FR_VER_32         = 32;
  FR_VER_33         = 33;   { 定制版：Memo 全面 UTF-16LE }
  FR246_CUR_VERSION = 33;
  FR246_CUR_MINOR   = 7;

  GT_MEMO      = 0;
  GT_PICTURE   = 1;
  GT_BAND      = 2;
  GT_SUBREPORT = 3;
  GT_LINE      = 4;
  GT_CROSS     = 5;
  GT_MONEYMEMO = 6;   { 定制：中文大写金额 Memo }
  GT_ADDIN     = 10;

  FR_MARK_PAGE = $FF;
  FR_MARK_DICT = $FE;
  FR_MARK_DATA = $FD;

type
  Tfr246CodePage = (fcpCP936, fcpCP950, fcpCP1252, fcpUTF8, fcpRaw);
  Tfr246MemoMode = (mmAuto, mmAnsi, mmUTF16LE, mmUTF8Tagged, mmV22);

  Tfr246ReportInfo = record
    Title, Author, Company, CopyRight, Comment: string;
    Lock: Boolean;
    Password: string;
    Present: Boolean;
  end;

  { frVersion>=29 且 Minor>=3 时，每条边框独立存一条记录 }
  Tfr246FrameLine = record
    Visible: Boolean;
    Style: Byte;      { 低 4 位 = TPenStyle(0..4)；$10 = frftDouble 双线 }
    Color: LongInt;
    Width: Single;    { 原始值 / 1000，实测 1000 -> 1.0 }
  end;

  Tfr246FRFObject = class
  public
    ObjType: Byte;
    ObjClassName: string;
    PageIndex: Integer;
    NextOffset: LongInt;
    HeaderStart, DataStart, DataEnd: Int64;
    RawData: TBytes;
    HasOffset: Boolean;

    { 可编辑字段，统一 UTF-8 }
    Name, FormatStr, Tag: string;
    { 字体名：对象特有字段，当前保留为空，由 LRF 桥接使用默认字体；
      如需精确映射可在设计器中调整，不影响 FRF 的字节保真回存。 }
    FontName: string;
    Memo: TStringList;
    Script: TStringList;
    MemoModeUsed: Tfr246MemoMode;

    { 几何与标志（fr 内部单位） }
    X, Y, DX, DY: LongInt;
    Flags, FrameTyp, FrameStyle, Visible, Restrictions: Word;
    FrameWidth: Single;
    FrameColor, FillColor, Format, Flags1: LongInt;
    HVersion, LVersion, BandAlign: Byte;

    { 四边独立边框：0=左 1=上 2=右 3=下（frVersion>=29 且 Minor>=3） }
    FrameLines: array[0..3] of Tfr246FrameLine;
    HasFrameLines: Boolean;

    { Memo 类对象尾部附加字段：字体与对齐 }
    FontSize: Integer;
    FontStyle: Word;      { $1 斜 $2 粗 $4 下划线 $8 删除线 }
    FontColor: LongInt;
    Alignment: LongInt;   { 低 3 位：0 左 1 右 2 居中 3 两端 }
    Charset: Word;
    HasFont: Boolean;

    { 变长字段在 RawData 中的区间，用于定点替换 }
    NameStart, NameEnd: Int64;
    FormatStrStart, FormatStrEnd: Int64;
    MemoStart, MemoEnd: Int64;
    ScriptStart, ScriptEnd: Int64;
    TagStart, TagEnd: Int64;

    FieldsParsed: Boolean;
    Modified: Boolean;
    constructor Create;
    destructor Destroy; override;
    function TypeName: string;
  end;

  Tfr246FRFPage = class
  public
    RawStart, RawEnd: Int64;
    RawData: TBytes;
    PgSize, PgWidth, PgHeight, PgBin: LongInt;
    Margins: array[0..3] of LongInt;
    Orientation, PageType, BorderStyle, Taoda, Position: Byte;
    PrintToPrevPage, UseMargins: Word;
    ColCount, ColGap, Color, Left, Top, Width, Height: LongInt;
    Name, Caption: string;
    Script: TStringList;
    ScriptModeUsed: Tfr246MemoMode;
    HasBackground: Boolean;
    BkPictureLeft, BkPictureTop, BkPictureWidth, BkPictureHeight: LongInt;
    Objects: TList;
    Parsed, Modified: Boolean;
    constructor Create;
    destructor Destroy; override;
  end;

  Tfr246FRFDoc = class
  private
    FStream: TMemoryStream;
    FRawBytes: TBytes;
    FPages, FObjects: TList;
    FCodePage: Tfr246CodePage;
    FMemoMode: Tfr246MemoMode;
    FLastError: string;
    FWarnings: TStringList;
    FModified: Boolean;
    FFirstRecordPos: Int64;
    FTermAnomalies: Integer;

    function RdByte(S: TStream): Byte;
    function RdWord(S: TStream): Word;
    function RdInt(S: TStream): LongInt;
    { 不抛异常的试探读取（读到流尾返回 False），用于可选尾部字段，
      避免以异常做控制流污染 IDE 调试器（首次机会异常） }
    function TryRdByte(S: TStream; out V: Byte): Boolean;
    function TryRdWord(S: TStream; out V: Word): Boolean;
    function TryRdInt(S: TStream; out V: LongInt): Boolean;
    function TryRdStr(S: TStream; out V: string): Boolean;
    function RdBytes(S: TStream; Count: Int64): TBytes;
    function Slice(S: TStream; AFrom, ATo: Int64): TBytes;
    procedure Sk(S: TStream; P: Int64);
    procedure Warn(const Msg: string);

    function DecodeAnsi(const B: TBytes): string;
    function EncodeAnsi(const V: string): TBytes;
    function RdStr(S: TStream): string;
    function RdStr22(S: TStream): string;
    function TryRdMemo(S: TStream; Mode: Tfr246MemoMode; OutLines: TStrings;
                       out Used: Tfr246MemoMode): Boolean;
    function RdMemo(S: TStream; Lines: TStrings; out Used: Tfr246MemoMode): Boolean;
    procedure WrStr(S: TStream; const V: string);
    procedure WrMemo(S: TStream; Lines: TStrings; Mode: Tfr246MemoMode);
    procedure AppendRange(S: TStream; const Raw: TBytes; AFrom, ATo: Int64);

    function IsPlausibleMarker(B: Byte): Boolean;
    function Resync(S: TStream): Boolean;
    function ParsePage(S: TStream): Boolean;
    function ParseObject(S: TStream; AMarker: Byte): Boolean;
    procedure ParseObjectFields(Obj: Tfr246FRFObject; R: TMemoryStream);
    function BuildModifiedObjectData(Obj: Tfr246FRFObject): TBytes;
    procedure ClearContent;
  public
    Version, MinorVersion: Byte;
    ReportInfo: Tfr246ReportInfo;
    PrintToDefault, DoublePass: Word;
    Taodas: Boolean;
    PrinterName: string;
    Trailer: TBytes;
    TrailerStart: Int64;
    ParsedOK: Boolean;

    constructor Create;
    destructor Destroy; override;

    procedure LoadFromFile(const AFileName: string);
    procedure LoadFromStream(AStream: TStream);
    procedure SaveToFile(const AFileName: string);
    procedure SaveToStream(AStream: TStream);

    function ObjectCount: Integer;
    function GetObject(Index: Integer): Tfr246FRFObject;
    function GetPage(Index: Integer): Tfr246FRFPage;
    function PageCount: Integer;
    function Diagnose: string;
    function VersionLabel: string;
    function CodePageName: string;
    function MemoModeName: string;

    property CodePage: Tfr246CodePage read FCodePage write FCodePage;
    property MemoMode: Tfr246MemoMode read FMemoMode write FMemoMode;
    property LastError: string read FLastError;
    property Warnings: TStringList read FWarnings;
    property Modified: Boolean read FModified write FModified;
    { Delphi 原版 frReadString 会读掉 1 个"终止符"字节但不校验其内容；
      fr246 定制版在 Tag 等字段上复用/覆写了该字节，故此处只统计不报错。 }
    property TermAnomalies: Integer read FTermAnomalies;
  end;

function fr246ProbeFRF(const AFileName: string; out AVersion, AMinor: Byte): Boolean;
function fr246UTF16LEToUTF8(const B: TBytes): string;
function fr246UTF8ToUTF16LE(const S: string): TBytes;
function fr246ObjectTypeName(AType: Byte): string;
function fr246MemoModeText(M: Tfr246MemoMode): string;
function fr246CodePageText(C: Tfr246CodePage): string;

implementation

{===============================================================================
 编码转换
 ===============================================================================}

function fr246MemoModeText(M: Tfr246MemoMode): string;
begin
  case M of
    mmAuto:       Result := 'Auto(回溯探测)';
    mmAnsi:       Result := 'ANSI';
    mmUTF16LE:    Result := 'UTF-16LE';
    mmUTF8Tagged: Result := 'UTF8 前缀';
    mmV22:        Result := '2.2 流式';
  end;
end;

function fr246CodePageText(C: Tfr246CodePage): string;
begin
  case C of
    fcpCP936:  Result := 'CP936 / GBK';
    fcpCP950:  Result := 'CP950 / Big5';
    fcpCP1252: Result := 'CP1252';
    fcpUTF8:   Result := 'UTF-8';
    fcpRaw:    Result := 'Raw(不转换)';
  end;
end;

function fr246UTF16LEToUTF8(const B: TBytes): string;
var
  I, N: SizeInt;
  WC, WC2, CP: Cardinal;

  procedure AppendUTF8(C: Cardinal);
  begin
    if C < $80 then
      Result := Result + Chr(C)
    else if C < $800 then
      Result := Result + Chr($C0 or (C shr 6)) + Chr($80 or (C and $3F))
    else if C < $10000 then
      Result := Result + Chr($E0 or (C shr 12)) +
                         Chr($80 or ((C shr 6) and $3F)) + Chr($80 or (C and $3F))
    else
      Result := Result + Chr($F0 or (C shr 18)) +
                         Chr($80 or ((C shr 12) and $3F)) +
                         Chr($80 or ((C shr 6) and $3F)) + Chr($80 or (C and $3F));
  end;

begin
  Result := '';
  N := Length(B) div 2;
  I := 0;
  while I < N do
  begin
    WC := B[I * 2] or (Cardinal(B[I * 2 + 1]) shl 8);
    Inc(I);
    if (WC >= $D800) and (WC <= $DBFF) and (I < N) then
    begin
      WC2 := B[I * 2] or (Cardinal(B[I * 2 + 1]) shl 8);
      if (WC2 >= $DC00) and (WC2 <= $DFFF) then
      begin
        CP := $10000 + ((WC - $D800) shl 10) + (WC2 - $DC00);
        Inc(I);
        AppendUTF8(CP);
        Continue;
      end;
    end;
    AppendUTF8(WC);
  end;
end;

function fr246UTF8ToUTF16LE(const S: string): TBytes;
var
  I, L, OutLen: SizeInt;
  C, W: Cardinal;
  Ch: Byte;

  procedure PushWord(AWord: Word);
  begin
    if OutLen + 2 > Length(Result) then SetLength(Result, OutLen + 256);
    Result[OutLen] := Byte(AWord and $FF);
    Result[OutLen + 1] := Byte((AWord shr 8) and $FF);
    Inc(OutLen, 2);
  end;

begin
  SetLength(Result, Length(S) * 2 + 256);
  OutLen := 0;
  L := Length(S);
  I := 1;
  while I <= L do
  begin
    Ch := Byte(S[I]);
    if Ch < $80 then begin C := Ch; Inc(I); end
    else if (Ch and $E0) = $C0 then
    begin
      if I + 1 > L then Break;
      C := (Cardinal(Ch and $1F) shl 6) or (Byte(S[I + 1]) and $3F);
      Inc(I, 2);
    end
    else if (Ch and $F0) = $E0 then
    begin
      if I + 2 > L then Break;
      C := (Cardinal(Ch and $0F) shl 12) or
           (Cardinal(Byte(S[I + 1]) and $3F) shl 6) or (Byte(S[I + 2]) and $3F);
      Inc(I, 3);
    end
    else if (Ch and $F8) = $F0 then
    begin
      if I + 3 > L then Break;
      C := (Cardinal(Ch and $07) shl 18) or
           (Cardinal(Byte(S[I + 1]) and $3F) shl 12) or
           (Cardinal(Byte(S[I + 2]) and $3F) shl 6) or (Byte(S[I + 3]) and $3F);
      Inc(I, 4);
    end
    else begin C := Ch; Inc(I); end;

    if C > $FFFF then
    begin
      W := C - $10000;
      PushWord(Word($D800 or (W shr 10)));
      PushWord(Word($DC00 or (W and $3FF)));
    end
    else PushWord(Word(C));
  end;
  SetLength(Result, OutLen);
end;

{ 文本合理性评分：统计解码结果中落在「正常文本区间」的码点比例。
  ANSI(GBK) 被误当 UTF-16LE 时会产生大量代理区/私用区字符，
  UTF-16LE 被误当 ANSI 时会产生大量 NUL/控制字符，二者得分都会显著偏低。
  用于在多种编码都能自洽通过分隔符校验时消除判别歧义。 }
function fr246TextPlausibility(Lines: TStrings): Double;
var
  I, J, L, Good, Total: Integer;
  S: string;
  C: Cardinal;
  Ch: Byte;
begin
  Good := 0; Total := 0;
  for I := 0 to Lines.Count - 1 do
  begin
    S := Lines[I];
    L := Length(S);
    J := 1;
    while J <= L do
    begin
      Ch := Byte(S[J]);
      if Ch < $80 then begin C := Ch; Inc(J); end
      else if (Ch and $E0) = $C0 then
      begin
        if J + 1 > L then Break;
        C := (Cardinal(Ch and $1F) shl 6) or (Byte(S[J + 1]) and $3F);
        Inc(J, 2);
      end
      else if (Ch and $F0) = $E0 then
      begin
        if J + 2 > L then Break;
        C := (Cardinal(Ch and $0F) shl 12) or
             (Cardinal(Byte(S[J + 1]) and $3F) shl 6) or (Byte(S[J + 2]) and $3F);
        Inc(J, 3);
      end
      else if (Ch and $F8) = $F0 then
      begin
        if J + 3 > L then Break;
        C := (Cardinal(Ch and $07) shl 18) or
             (Cardinal(Byte(S[J + 1]) and $3F) shl 12) or
             (Cardinal(Byte(S[J + 2]) and $3F) shl 6) or (Byte(S[J + 3]) and $3F);
        Inc(J, 4);
      end
      else begin C := Ch; Inc(J); end;

      Inc(Total);
      if ((C >= $20) and (C <= $7E)) or
         ((C >= $4E00) and (C <= $9FFF)) or
         ((C >= $3000) and (C <= $303F)) or
         ((C >= $FF00) and (C <= $FFEF)) or
         ((C >= $00A0) and (C <= $00FF)) or
         (C = 9) or (C = 10) or (C = 13) then
        Inc(Good);
    end;
  end;
  if Total = 0 then Exit(1.0);   { 空文本：中性，交由模式优先顺序决定 }
  Result := Good / Total;
end;

function fr246ObjectTypeName(AType: Byte): string;
begin
  case AType of
    GT_MEMO:      Result := 'Memo';
    GT_PICTURE:   Result := 'Picture';
    GT_BAND:      Result := 'Band';
    GT_SUBREPORT: Result := 'SubReport';
    GT_LINE:      Result := 'Line';
    GT_CROSS:     Result := 'Cross';
    GT_MONEYMEMO: Result := 'ChineseMoneyMemo (fr246 定制)';
    GT_ADDIN:     Result := 'AddIn';
  else Result := 'Unknown(' + IntToStr(AType) + ')';
  end;
end;

function fr246ProbeFRF(const AFileName: string; out AVersion, AMinor: Byte): Boolean;
var
  S: TFileStream;
  B: array[0..1] of Byte;
begin
  Result := False;
  AVersion := 0; AMinor := 0;
  S := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    if S.Size < 2 then Exit;
    S.ReadBuffer(B, 2);
    AVersion := B[0];
    if AVersion > 28 then AMinor := B[1];
    Result := (AVersion >= 21) and (AVersion <= 40);
  finally
    S.Free;
  end;
end;

{===============================================================================
 对象 / 页面
 ===============================================================================}

constructor Tfr246FRFObject.Create;
begin
  inherited Create;
  Memo := TStringList.Create;
  Script := TStringList.Create;
  MemoModeUsed := mmAnsi;
  NameStart := -1; NameEnd := -1;
  FormatStrStart := -1; FormatStrEnd := -1;
  MemoStart := -1; MemoEnd := -1;
  ScriptStart := -1; ScriptEnd := -1;
  TagStart := -1; TagEnd := -1;
end;

destructor Tfr246FRFObject.Destroy;
begin
  Memo.Free; Script.Free;
  inherited Destroy;
end;

function Tfr246FRFObject.TypeName: string;
begin
  if (ObjType = GT_ADDIN) and (ObjClassName <> '') then Result := ObjClassName
  else Result := fr246ObjectTypeName(ObjType);
end;

constructor Tfr246FRFPage.Create;
begin
  inherited Create;
  Script := TStringList.Create;
  Objects := TList.Create;
  ScriptModeUsed := mmAnsi;
end;

destructor Tfr246FRFPage.Destroy;
begin
  Script.Free; Objects.Free;
  inherited Destroy;
end;

{===============================================================================
 Tfr246FRFDoc -- 底层流原语（全部显式小端）
 ===============================================================================}

constructor Tfr246FRFDoc.Create;
begin
  inherited Create;
  FPages := TList.Create;
  FObjects := TList.Create;
  FWarnings := TStringList.Create;
  FStream := TMemoryStream.Create;
  FCodePage := fcpCP936;
  FMemoMode := mmAuto;
  FFirstRecordPos := -1;
end;

destructor Tfr246FRFDoc.Destroy;
begin
  ClearContent;
  FObjects.Free; FPages.Free; FWarnings.Free; FStream.Free;
  inherited Destroy;
end;

procedure Tfr246FRFDoc.ClearContent;
var I: Integer;
begin
  for I := 0 to FObjects.Count - 1 do TObject(FObjects[I]).Free;
  for I := 0 to FPages.Count - 1 do TObject(FPages[I]).Free;
  FObjects.Clear;
  FPages.Clear;
end;

procedure Tfr246FRFDoc.Warn(const Msg: string);
begin
  FWarnings.Add(Msg);
  if FLastError = '' then FLastError := Msg;
end;

procedure Tfr246FRFDoc.Sk(S: TStream; P: Int64);
begin
  if P < 0 then P := 0;
  if P > S.Size then P := S.Size;
  S.Position := P;
end;

function Tfr246FRFDoc.RdByte(S: TStream): Byte;
begin
  if S.Position >= S.Size then
    raise EReadError.Create('frf: byte 越界 @' + IntToStr(S.Position));
  S.ReadBuffer(Result, 1);
end;

function Tfr246FRFDoc.RdWord(S: TStream): Word;
var B0, B1: Byte;
begin
  if S.Position + 2 > S.Size then
    raise EReadError.Create('frf: word 越界 @' + IntToStr(S.Position));
  S.ReadBuffer(B0, 1); S.ReadBuffer(B1, 1);
  Result := Word(B0) or (Word(B1) shl 8);
end;

function Tfr246FRFDoc.RdInt(S: TStream): LongInt;
var B: array[0..3] of Byte;
begin
  if S.Position + 4 > S.Size then
    raise EReadError.Create('frf: int 越界 @' + IntToStr(S.Position));
  S.ReadBuffer(B, 4);
  Result := LongInt(Cardinal(B[0]) or (Cardinal(B[1]) shl 8) or
                    (Cardinal(B[2]) shl 16) or (Cardinal(B[3]) shl 24));
end;

function Tfr246FRFDoc.TryRdByte(S: TStream; out V: Byte): Boolean;
begin
  Result := S.Position < S.Size;
  if Result then S.ReadBuffer(V, 1);
end;

function Tfr246FRFDoc.TryRdWord(S: TStream; out V: Word): Boolean;
var B0, B1: Byte;
begin
  Result := S.Position + 2 <= S.Size;
  if Result then
  begin
    S.ReadBuffer(B0, 1); S.ReadBuffer(B1, 1);
    V := Word(B0) or (Word(B1) shl 8);
  end;
end;

function Tfr246FRFDoc.TryRdInt(S: TStream; out V: LongInt): Boolean;
var B: array[0..3] of Byte;
begin
  Result := S.Position + 4 <= S.Size;
  if Result then
  begin
    S.ReadBuffer(B, 4);
    V := LongInt(Cardinal(B[0]) or (Cardinal(B[1]) shl 8) or
                 (Cardinal(B[2]) shl 16) or (Cardinal(B[3]) shl 24));
  end;
end;

function Tfr246FRFDoc.TryRdStr(S: TStream; out V: string): Boolean;
var
  N: Word;
  Save: Int64;
begin
  Result := False;
  Save := S.Position;
  if S.Position + 2 > S.Size then Exit;
  S.ReadBuffer(N, 2);            { 窥视长度字 }
  S.Position := Save;            { 回退，交给 RdStr 正式读取 }
  if Save + 2 + N > S.Size then Exit;
  V := RdStr(S);
  Result := True;
end;

function Tfr246FRFDoc.RdBytes(S: TStream; Count: Int64): TBytes;
begin
  Result := nil;
  if Count < 0 then Count := 0;
  if S.Position + Count > S.Size then Count := S.Size - S.Position;
  SetLength(Result, SizeInt(Count));
  if Count > 0 then S.ReadBuffer(Result[0], SizeInt(Count));
end;

function Tfr246FRFDoc.Slice(S: TStream; AFrom, ATo: Int64): TBytes;
var Save: Int64;
begin
  if AFrom < 0 then AFrom := 0;
  if ATo > S.Size then ATo := S.Size;
  if ATo < AFrom then ATo := AFrom;
  Save := S.Position;
  try
    S.Position := AFrom;
    Result := RdBytes(S, ATo - AFrom);
  finally
    S.Position := Save;
  end;
end;

procedure Tfr246FRFDoc.AppendRange(S: TStream; const Raw: TBytes; AFrom, ATo: Int64);
begin
  if AFrom < 0 then AFrom := 0;
  if ATo > Length(Raw) then ATo := Length(Raw);
  if ATo <= AFrom then Exit;
  S.WriteBuffer(Raw[SizeInt(AFrom)], SizeInt(ATo - AFrom));
end;

function Tfr246FRFDoc.DecodeAnsi(const B: TBytes): string;
var
  Raw: RawByteString;
  I: Integer;
  AllASCII: Boolean;
begin
  AllASCII := True;
  for I := 0 to High(B) do
    if B[I] >= $80 then begin AllASCII := False; Break; end;
  SetLength(Raw, Length(B));
  if Length(B) > 0 then Move(B[0], Raw[1], Length(B));
  if AllASCII then Exit(string(Raw));
  case FCodePage of
    fcpCP936:  Result := CP936ToUTF8(Raw);
    fcpCP950:  Result := CP950ToUTF8(Raw);
    fcpCP1252: Result := CP1252ToUTF8(Raw);
    fcpUTF8:   Result := string(Raw);
  else Result := string(Raw);
  end;
end;

function Tfr246FRFDoc.EncodeAnsi(const V: string): TBytes;
var Raw: RawByteString;
begin
  Result := nil;
  case FCodePage of
    fcpCP936:  Raw := UTF8ToCP936(V);
    fcpCP950:  Raw := UTF8ToCP950(V);
    fcpCP1252: Raw := UTF8ToCP1252(V);
  else Raw := V;
  end;
  SetLength(Result, Length(Raw));
  if Length(Raw) > 0 then Move(Raw[1], Result[0], Length(Raw));
end;

{ frReadString: word 长度 + n 字节 ANSI + 1 字节 0 终止 }
function Tfr246FRFDoc.RdStr(S: TStream): string;
var
  N: Word;
  B: TBytes;
  Term: Byte;
begin
  N := RdWord(S);
  B := RdBytes(S, N);
  if S.Position < S.Size then
  begin
    Term := RdByte(S);
    { 原版只读掉、不校验；定制版该字节常被复用，仅统计不报警 }
    if Term <> 0 then Inc(FTermAnomalies);
  end;
  Result := DecodeAnsi(B);
end;

function Tfr246FRFDoc.RdStr22(S: TStream): string;
var
  B: Byte;
  Buf: TBytes;
  N: Integer;
begin
  N := 0; SetLength(Buf, 256);
  repeat
    B := RdByte(S);
    if B = 0 then Break;
    if N >= Length(Buf) then SetLength(Buf, Length(Buf) * 2);
    Buf[N] := B; Inc(N);
  until False;
  SetLength(Buf, N);
  Result := DecodeAnsi(Buf);
end;

{ 回溯式 Memo 解码：失败回滚位置返回 False。
  分隔符约束（非末行必须 13、末行必须 0）足以区分 ANSI 与 UTF-16LE。 }
function Tfr246FRFDoc.TryRdMemo(S: TStream; Mode: Tfr246MemoMode;
  OutLines: TStrings; out Used: Tfr246MemoMode): Boolean;
var
  SavePos: Int64;
  NLines, LineLen: Word;
  I, BytesPerChar: Integer;
  B, Sep: Byte;
  RawLine: TBytes;
  Line: string;
begin
  Result := False;
  Used := Mode;
  SavePos := S.Position;
  OutLines.Clear;
  try
    if Mode = mmV22 then
    begin
      SetLength(RawLine, 0);
      repeat
        B := RdByte(S);
        if (B = 13) or (B = 0) then
        begin
          if (Length(RawLine) > 0) or (B = 13) then OutLines.Add(DecodeAnsi(RawLine));
          SetLength(RawLine, 0);
        end
        else
        begin
          SetLength(RawLine, Length(RawLine) + 1);
          RawLine[High(RawLine)] := B;
        end;
        if S.Position >= S.Size then begin S.Position := SavePos; Exit; end;
      until B = 0;
      Result := True; Exit;
    end;

    BytesPerChar := 1;
    if (Mode = mmUTF16LE) or (Mode = mmUTF8Tagged) then BytesPerChar := 2;

    NLines := RdWord(S);
    if NLines = 0 then
    begin
      if S.Position < S.Size then B := RdByte(S);
      Result := True; Exit;
    end;
    if NLines > 4096 then begin S.Position := SavePos; Exit; end;

    for I := 1 to NLines do
    begin
      LineLen := RdWord(S);
      if LineLen > 32767 then begin S.Position := SavePos; Exit; end;
      RawLine := RdBytes(S, Int64(LineLen) * BytesPerChar);
      if Length(RawLine) <> Int64(LineLen) * BytesPerChar then
      begin S.Position := SavePos; Exit; end;
      if BytesPerChar = 2 then Line := fr246UTF16LEToUTF8(RawLine)
      else Line := DecodeAnsi(RawLine);
      if (Mode = mmUTF8Tagged) and (Copy(Line, 1, 4) = 'UTF8') then Delete(Line, 1, 4);
      OutLines.Add(Line);
      Sep := RdByte(S);
      if ((I < NLines) and (Sep <> 13)) or ((I = NLines) and (Sep <> 0)) then
      begin S.Position := SavePos; Exit; end;
    end;
    Result := True;
  except
    on E: Exception do
    begin
      S.Position := SavePos;
      Result := False;
    end;
  end;
end;

function Tfr246FRFDoc.RdMemo(S: TStream; Lines: TStrings;
  out Used: Tfr246MemoMode): Boolean;
var
  Modes: array[0..3] of Tfr246MemoMode;
  CandLines: array[0..3] of TStringList;
  CandEnd: array[0..3] of Int64;
  CandScore: array[0..3] of Double;
  CandValid: array[0..3] of Boolean;
  CandMode: array[0..3] of Tfr246MemoMode;
  I, J, Best: Integer;
  SavePos: Int64;
begin
  Used := mmAnsi;
  if FMemoMode <> mmAuto then
  begin
    Modes[0] := FMemoMode; J := 1;
  end
  else
  begin
    J := 4;
    if Version >= FR_VER_32 then
    begin
      { v32/v33：原版 frReadMemo32/33 用 SizeOf(Char)，定制版为 Unicode 编译，
        实际写的是 UTF-16LE（外加剂检验2025.frf 等） }
      Modes[0] := mmUTF16LE; Modes[1] := mmAnsi;
      Modes[2] := mmUTF8Tagged; Modes[3] := mmV22;
    end
    else if Version >= FR_VER_23 then
    begin
      { v23..v31：原版走 frReadMemo —— 纯 ANSI，长度即字节数，不可能是
        UTF-16LE。曾误判为"混用"而优先猜 UTF-16LE：纯 ASCII 单字符 Memo
        （"1" 的 31 00 既可当 ANSI+'\\0' 分隔，也可当 UTF-16 '1'）会被多
        吞 1 字节，令其后 Visible/Tag/尾部字段整体错位（表现为不居中、丢边框）。}
      Modes[0] := mmAnsi; Modes[1] := mmUTF16LE;
      Modes[2] := mmUTF8Tagged; Modes[3] := mmV22;
    end
    else
    begin
      Modes[0] := mmV22; Modes[1] := mmAnsi;
      Modes[2] := mmUTF16LE; Modes[3] := mmUTF8Tagged;
    end;
  end;

  for I := 0 to J - 1 do CandLines[I] := TStringList.Create;
  try
    SavePos := S.Position;
    for I := 0 to J - 1 do
    begin
      S.Position := SavePos;
      CandValid[I] := TryRdMemo(S, Modes[I], CandLines[I], CandMode[I]);
      CandEnd[I] := S.Position;
      if CandValid[I] then
        CandScore[I] := fr246TextPlausibility(CandLines[I])
      else
        CandScore[I] := -1;
    end;
    S.Position := SavePos;

    {$IFDEF FR246DBG}
    for I := 0 to J - 1 do
      writeln('    cand mode#', Ord(Modes[I]), ' valid=', CandValid[I],
              ' score=', CandScore[I]:0:3, ' end=', CandEnd[I]);
    {$ENDIF}

    { 取合理性得分最高者；同分时保留 Modes 中的优先顺序 }
    Best := -1;
    for I := 0 to J - 1 do
      if CandValid[I] and
         ((Best < 0) or (CandScore[I] > CandScore[Best] + 0.001)) then
        Best := I;

    if Best < 0 then
    begin
      Result := False;
      if S.Position < S.Size then Sk(S, S.Position + 1);
      Warn('frf: Memo 解码失败 @' + IntToStr(S.Position) +
           ' (ver ' + IntToStr(Version) + ')');
      Exit;
    end;

    S.Position := CandEnd[Best];
    Lines.Assign(CandLines[Best]);
    Used := CandMode[Best];
    Result := True;
  finally
    for I := 0 to J - 1 do CandLines[I].Free;
  end;
end;

procedure Tfr246FRFDoc.WrStr(S: TStream; const V: string);
var
  B: TBytes;
  N: Word;
  Z: Byte;
begin
  B := EncodeAnsi(V);
  N := Length(B);
  S.WriteBuffer(N, 2);
  if N > 0 then S.WriteBuffer(B[0], N);
  Z := 0; S.WriteBuffer(Z, 1);
end;

procedure Tfr246FRFDoc.WrMemo(S: TStream; Lines: TStrings; Mode: Tfr246MemoMode);
var
  I: Integer;
  N: Word;
  Sep, Z: Byte;
  B: TBytes;
  UTF16: Boolean;
begin
  UTF16 := (Mode = mmUTF16LE) or (Mode = mmUTF8Tagged);
  N := Lines.Count;
  S.WriteBuffer(N, 2);
  for I := 0 to Lines.Count - 1 do
  begin
    if UTF16 then
    begin
      B := fr246UTF8ToUTF16LE(Lines[I]);
      N := Length(B) div 2;
    end
    else
    begin
      B := EncodeAnsi(Lines[I]);
      N := Length(B);
    end;
    S.WriteBuffer(N, 2);
    if Length(B) > 0 then S.WriteBuffer(B[0], Length(B));
    if I <> Lines.Count - 1 then
    begin
      Sep := 13; S.WriteBuffer(Sep, 1);
    end;
  end;
  Z := 0; S.WriteBuffer(Z, 1);
end;

{===============================================================================
 顶层解析
 ===============================================================================}

function Tfr246FRFDoc.IsPlausibleMarker(B: Byte): Boolean;
begin
  Result := (B = FR_MARK_PAGE) or (B = FR_MARK_DICT) or
            (B = FR_MARK_DATA) or (B <= GT_ADDIN);
end;

function Tfr246FRFDoc.Resync(S: TStream): Boolean;
var P: Int64; B: Byte;
begin
  Result := False;
  P := S.Position;
  while P < S.Size do
  begin
    S.Position := P;
    B := RdByte(S);
    if IsPlausibleMarker(B) then
    begin
      S.Position := P;
      Exit(True);
    end;
    Inc(P);
  end;
end;

function Tfr246FRFDoc.ParsePage(S: TStream): Boolean;
var
  P: Tfr246FRFPage;
  I, PicEnd: LongInt;
  J: Integer;
  B: Byte;
  Used: Tfr246MemoMode;
begin
  Result := False;
  P := Tfr246FRFPage.Create;
  P.RawStart := S.Position;
  FPages.Add(P);
  try
    I := RdInt(S);
    if I = -1 then P.PgSize := RdInt(S) else P.PgSize := I;
    P.PgWidth := RdInt(S);
    P.PgHeight := RdInt(S);
    for J := 0 to 3 do P.Margins[J] := RdInt(S);
    P.Orientation := RdByte(S);
    if Version < FR_VER_23 then Sk(S, S.Position + 6);
    P.PgBin := -1;
    if Version > FR_VER_23 then P.PgBin := RdInt(S);
    P.PrintToPrevPage := RdWord(S);
    P.UseMargins := RdWord(S);
    P.ColCount := RdInt(S);
    P.ColGap := RdInt(S);
    if Version > FR_VER_23 then
    begin
      P.PageType := RdByte(S);
      P.Name := RdStr(S);
      P.BorderStyle := RdByte(S);
      P.Caption := RdStr(S);
      P.Color := RdInt(S);
      P.Left := RdInt(S); P.Top := RdInt(S);
      P.Width := RdInt(S); P.Height := RdInt(S);
      P.Position := RdByte(S);
      if Version >= 25 then P.Taoda := RdByte(S);
      if I = -1 then
        if RdMemo(S, P.Script, Used) then P.ScriptModeUsed := Used;
    end;

    if (Version >= FR_VER_29) and (MinorVersion >= 4) then
    begin
      B := RdByte(S);                    { 图片类型 }
      PicEnd := RdInt(S);               { 绝对流位置 }
      if (PicEnd >= S.Position) and (PicEnd <= S.Size) then Sk(S, PicEnd)
      else Warn('frf: 页面背景图偏移非法 ' + IntToStr(PicEnd));
      P.HasBackground := True;
      P.BkPictureLeft := RdInt(S);
      P.BkPictureTop := RdInt(S);
      P.BkPictureWidth := RdInt(S);
      P.BkPictureHeight := RdInt(S);
    end;

    P.RawEnd := S.Position;
    P.RawData := Slice(S, P.RawStart, P.RawEnd);
    P.Parsed := True;
    Result := True;
  except
    on E: Exception do
    begin
      Warn('frf: 页面属性解析中断 @' + IntToStr(S.Position) + ' : ' + E.Message);
      P.RawEnd := S.Position;
      P.RawData := Slice(S, P.RawStart, P.RawEnd);
    end;
  end;
end;

procedure Tfr246FRFDoc.ParseObjectFields(Obj: Tfr246FRFObject; R: TMemoryStream);
var
  Used: Tfr246MemoMode;
  GStart: Int64;
  Raw: LongInt;
  I, NLines: Integer;
  B, B2: Byte;
  W: Word;
  N, N2: LongInt;
  S: string;
  TailOK, FontOK: Boolean;
begin
  try
    R.Position := 0;
    Obj.NameStart := R.Position;
    Obj.Name := RdStr(R);
    Obj.NameEnd := R.Position;

    if Version > FR_VER_23 then
    begin
      Obj.HVersion := RdByte(R);
      Obj.LVersion := RdByte(R);
    end;
    { 30 字节几何块。原实现整体跳过（只求字节保真），但上层导出器需要
      坐标才能排版，故这里按 fr246 的 TfrView.SaveToStream 布局显式读取
      前 20 字节；剩余 10 字节仍原样跳过，不做 record 映射以避免对齐问题。
      布局经 tools/probe_frf.py 在 110 个真实报表上核对：
        0..15 : x, y, dx, dy  (LongInt, 小端)
        16..17: Flags (Word)
        18..19: FrameTyp (Word) }
    GStart := R.Position;
    Obj.X := RdInt(R);
    Obj.Y := RdInt(R);
    Obj.DX := RdInt(R);
    Obj.DY := RdInt(R);
    Obj.Flags := RdWord(R);
    Obj.FrameTyp := RdWord(R);
    { 20..23 线宽：存储千分之一，读取时 <=10 视为整数倍（fr246 LoadFromStream） }
    Raw := RdInt(R);
    if Raw <= 10 then Raw := Raw * 1000;
    Obj.FrameWidth := Raw / 1000;
    Obj.FrameColor := RdInt(R);
    Obj.FrameStyle := RdWord(R);
    Sk(R, GStart + 30);
    Obj.FillColor := RdInt(R);
    Obj.Format := RdInt(R);

    Obj.FormatStrStart := R.Position;
    Obj.FormatStr := RdStr(R);
    Obj.FormatStrEnd := R.Position;

    Obj.MemoStart := R.Position;
    if RdMemo(R, Obj.Memo, Used) then Obj.MemoModeUsed := Used;
    Obj.MemoEnd := R.Position;

    if Version >= FR_VER_23 then
    begin
      Obj.ScriptStart := R.Position;
      RdMemo(R, Obj.Script, Used);
      Obj.ScriptEnd := R.Position;
      Obj.Visible := RdWord(R);
    end;
    if Version >= FR_VER_24 then
    begin
      Obj.Restrictions := RdWord(R);
      Obj.TagStart := R.Position;
      Obj.Tag := RdStr(R);
      Obj.TagEnd := R.Position;
      Sk(R, R.Position + 8);
    end;
    {$IFDEF FR246DBG}
    writeln('  DBG ', Obj.Name, ' fmtStr=', Obj.FormatStrStart, '-', Obj.FormatStrEnd,
            ' memo=', Obj.MemoStart, '-', Obj.MemoEnd,
            ' script=', Obj.ScriptStart, '-', Obj.ScriptEnd,
            ' tag=', Obj.TagStart, '-', Obj.TagEnd,
            ' tail@', R.Position, ' sublen=', R.Size);
    {$ENDIF}

    { 以下为 fr246 TfrView/TfrMemoView.SaveToStream 的尾部字段。
      部分对象的尾部较短：读到流尾即停止（Try* 不抛异常，避免以异常做
      控制流触发 IDE 调试器的首次机会异常中断），已读到的部分照常生效。 }
    TailOK := True;
    if TailOK and (Obj.HVersion > 1) then
      TailOK := TryRdByte(R, B);
    if TailOK and (Obj.HVersion > 1) then Obj.BandAlign := B;
    if TailOK and (Version >= FR_VER_27) then
      TailOK := TryRdInt(R, Obj.Flags1);
    if TailOK and (Version >= FR_VER_29) and (MinorVersion >= 3) then
    begin
      NLines := 0;
      for I := 0 to 3 do
      begin
        if not (TryRdByte(R, B) and TryRdByte(R, B2) and
                TryRdInt(R, N) and TryRdInt(R, N2)) then Break;
        Obj.FrameLines[I].Visible := B <> 0;
        Obj.FrameLines[I].Style := B2;
        Obj.FrameLines[I].Color := N;
        Obj.FrameLines[I].Width := N2 / 1000;
        Inc(NLines);
      end;
      Obj.HasFrameLines := (NLines = 4);
    end;
    if TailOK and (Obj.ObjType = GT_MEMO) then
    begin
      FontOK := TryRdStr(R, S);
      if FontOK then Obj.FontName := S;
      if FontOK then FontOK := TryRdInt(R, Obj.FontSize);
      if FontOK then FontOK := TryRdWord(R, Obj.FontStyle);
      if FontOK then FontOK := TryRdInt(R, Obj.FontColor);
      if FontOK then FontOK := TryRdInt(R, Obj.Alignment);
      if FontOK then FontOK := TryRdWord(R, Obj.Charset);
      Obj.HasFont := FontOK;
    end;
    Obj.FieldsParsed := True;
  except
    on E: Exception do Obj.FieldsParsed := False;
  end;
end;

function Tfr246FRFDoc.ParseObject(S: TStream; AMarker: Byte): Boolean;
var
  O: Tfr246FRFObject;
  DataLen: Int64;
  Sub: TMemoryStream;
begin
  Result := False;
  O := Tfr246FRFObject.Create;
  FObjects.Add(O);
  O.ObjType := AMarker;
  try
    O.HeaderStart := S.Position - 1;
    if AMarker = GT_ADDIN then O.ObjClassName := RdStr(S);
    O.PageIndex := RdByte(S);
    O.HasOffset := Version > FR_VER_23;
    if O.HasOffset then
    begin
      O.NextOffset := RdInt(S);
      O.DataStart := S.Position;
      if (O.NextOffset >= O.DataStart) and (O.NextOffset <= S.Size) then
        O.DataEnd := O.NextOffset
      else
      begin
        Warn('frf: 对象偏移非法 ' + IntToStr(O.NextOffset) + ' @' + IntToStr(S.Position));
        O.DataEnd := S.Size;
      end;
    end
    else
    begin
      O.DataStart := S.Position;
      O.DataEnd := S.Size;
    end;

    DataLen := O.DataEnd - O.DataStart;
    if (DataLen > 0) and (DataLen <= 16 * 1024 * 1024) then
    begin
      O.RawData := Slice(S, O.DataStart, O.DataEnd);
      Sub := TMemoryStream.Create;
      try
        Sub.WriteBuffer(O.RawData[0], Length(O.RawData));
        ParseObjectFields(O, Sub);
      finally
        Sub.Free;
      end;
    end;

    if O.HasOffset then
      Sk(S, O.NextOffset)
    else if not Resync(S) then
      Sk(S, S.Size);

    if (O.PageIndex >= 0) and (O.PageIndex < FPages.Count) then
      Tfr246FRFPage(FPages[O.PageIndex]).Objects.Add(O);
    Result := True;
  except
    on E: Exception do
    begin
      Warn('frf: 对象记录解析中断 @' + IntToStr(S.Position) + ' : ' + E.Message);
      if not Resync(S) then Sk(S, S.Size);
    end;
  end;
end;

procedure Tfr246FRFDoc.LoadFromStream(AStream: TStream);
var
  Marker: Byte;
  Guard: Integer;
begin
  ClearContent;
  FWarnings.Clear;
  FLastError := '';
  FModified := False;
  ParsedOK := False;
  FTermAnomalies := 0;
  TrailerStart := 0;
  SetLength(Trailer, 0);
  FFirstRecordPos := -1;
  FStream.Clear;
  if AStream.Size = 0 then Exit;
  AStream.Position := 0;
  FStream.CopyFrom(AStream, AStream.Size);
  SetLength(FRawBytes, SizeInt(FStream.Size));
  FStream.Position := 0;
  if FStream.Size > 0 then FStream.ReadBuffer(FRawBytes[0], SizeInt(FStream.Size));
  FStream.Position := 0;

  try
    Version := RdByte(FStream);
    if Version > 28 then MinorVersion := RdByte(FStream) else MinorVersion := 0;
    if Version < 21 then
    begin
      Version := 21; MinorVersion := 0;
      Sk(FStream, 0);
    end;

    ReportInfo.Title := ''; ReportInfo.Author := ''; ReportInfo.Company := '';
    ReportInfo.CopyRight := ''; ReportInfo.Comment := ''; ReportInfo.Password := '';
    ReportInfo.Lock := False;
    ReportInfo.Present := (Version > 28) and (MinorVersion > 0);
    if ReportInfo.Present then
    begin
      ReportInfo.Title := RdStr(FStream);
      ReportInfo.Author := RdStr(FStream);
      ReportInfo.Company := RdStr(FStream);
      ReportInfo.CopyRight := RdStr(FStream);
      ReportInfo.Comment := RdStr(FStream);
      if (Version > 28) and (MinorVersion > 1) then
      begin
        ReportInfo.Lock := RdByte(FStream) <> 0;
        ReportInfo.Password := RdStr(FStream);
      end;
    end;
    PrintToDefault := RdWord(FStream);
    DoublePass := RdWord(FStream);
    if Version > FR_VER_27 then Taodas := RdByte(FStream) <> 0 else Taodas := False;
    if Version >= FR_VER_23 then PrinterName := RdStr(FStream)
    else PrinterName := RdStr22(FStream);

    Guard := 0;
    while FStream.Position < FStream.Size do
    begin
      Inc(Guard);
      if Guard > 200000 then begin Warn('frf: 记录数超安全上限'); Break; end;
      if FFirstRecordPos < 0 then FFirstRecordPos := FStream.Position;
      Marker := RdByte(FStream);
      if Marker = FR_MARK_PAGE then
        ParsePage(FStream)
      else if (Marker = FR_MARK_DICT) or (Marker = FR_MARK_DATA) then
      begin
        TrailerStart := FStream.Position - 1;
        Trailer := Slice(FStream, TrailerStart, FStream.Size);
        Sk(FStream, FStream.Size);
        Break;
      end
      else if Marker > GT_ADDIN then
      begin
        Warn('frf: 非法记录标记 $' + IntToHex(Marker, 2) + ' @' +
             IntToStr(FStream.Position - 1));
        if not Resync(FStream) then Break;
      end
      else
        ParseObject(FStream, Marker);
    end;
    ParsedOK := True;
  except
    on E: Exception do Warn('frf: 顶层解析失败 : ' + E.Message);
  end;
end;

procedure Tfr246FRFDoc.LoadFromFile(const AFileName: string);
var S: TFileStream;
begin
  S := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try LoadFromStream(S); finally S.Free; end;
end;

{ 修改过的对象：只替换变长文本字段所在区间，其余字节原样保留 }
function Tfr246FRFDoc.BuildModifiedObjectData(Obj: Tfr246FRFObject): TBytes;
var
  M: TMemoryStream;
begin
  if (not Obj.FieldsParsed) or (Length(Obj.RawData) = 0) or
     (Obj.NameStart < 0) or (Obj.MemoStart < 0) then
    Exit(Obj.RawData);

  M := TMemoryStream.Create;
  try
    AppendRange(M, Obj.RawData, 0, Obj.NameStart);
    WrStr(M, Obj.Name);
    AppendRange(M, Obj.RawData, Obj.NameEnd, Obj.FormatStrStart);
    WrStr(M, Obj.FormatStr);
    AppendRange(M, Obj.RawData, Obj.FormatStrEnd, Obj.MemoStart);
    WrMemo(M, Obj.Memo, Obj.MemoModeUsed);
    if (Obj.ScriptStart >= 0) and (Obj.ScriptEnd >= Obj.ScriptStart) then
    begin
      AppendRange(M, Obj.RawData, Obj.MemoEnd, Obj.ScriptStart);
      WrMemo(M, Obj.Script, Obj.MemoModeUsed);
      if (Obj.TagStart >= 0) then
      begin
        AppendRange(M, Obj.RawData, Obj.ScriptEnd, Obj.TagStart);
        WrStr(M, Obj.Tag);
        AppendRange(M, Obj.RawData, Obj.TagEnd, Length(Obj.RawData));
      end
      else
        AppendRange(M, Obj.RawData, Obj.ScriptEnd, Length(Obj.RawData));
    end
    else
      AppendRange(M, Obj.RawData, Obj.MemoEnd, Length(Obj.RawData));

    SetLength(Result, SizeInt(M.Size));
    M.Position := 0;
    if M.Size > 0 then M.ReadBuffer(Result[0], SizeInt(M.Size));
  finally
    M.Free;
  end;
end;

procedure Tfr246FRFDoc.SaveToStream(AStream: TStream);
var
  I, J: Integer;
  O: Tfr246FRFObject;
  B: Byte;
  N: LongInt;
  OutStream: TMemoryStream;
  PosPlaceholder, EndPos, HeaderLen: Int64;
  AnyModified: Boolean;
  NewData: TBytes;
begin
  AnyModified := FModified;
  if not AnyModified then
    for I := 0 to FObjects.Count - 1 do
      if GetObject(I).Modified then begin AnyModified := True; Break; end;

  { 未改动 -> 字节保真回放 }
  if (not AnyModified) and (Length(FRawBytes) > 0) then
  begin
    AStream.WriteBuffer(FRawBytes[0], Length(FRawBytes));
    Exit;
  end;

  OutStream := TMemoryStream.Create;
  try
    { 头部（版本号 + ReportInfo + 打印设置）原样复制 }
    HeaderLen := FFirstRecordPos;
    if (HeaderLen <= 0) or (HeaderLen > Length(FRawBytes)) then
      HeaderLen := Length(FRawBytes);
    if HeaderLen > 0 then
      OutStream.WriteBuffer(FRawBytes[0], SizeInt(HeaderLen));

    { TfrPages.SaveToStream 的顺序：全部页面 -> 全部对象 -> $FE/$FD 尾部 }
    for I := 0 to FPages.Count - 1 do
      with GetPage(I) do
      begin
        if Length(RawData) = 0 then Continue;
        B := FR_MARK_PAGE;
        OutStream.WriteBuffer(B, 1);
        OutStream.WriteBuffer(RawData[0], Length(RawData));
      end;

    for I := 0 to FObjects.Count - 1 do
    begin
      O := GetObject(I);
      B := O.ObjType;
      OutStream.WriteBuffer(B, 1);
      if B = GT_ADDIN then WrStr(OutStream, O.ObjClassName);
      B := Byte(O.PageIndex);
      OutStream.WriteBuffer(B, 1);
      if O.HasOffset then
      begin
        PosPlaceholder := OutStream.Position;
        N := 0;
        OutStream.WriteBuffer(N, 4);
      end;

      if O.Modified and O.FieldsParsed then
        NewData := BuildModifiedObjectData(O)
      else
        NewData := O.RawData;
      if Length(NewData) > 0 then
        OutStream.WriteBuffer(NewData[0], Length(NewData));

      if O.HasOffset then
      begin
        EndPos := OutStream.Position;
        OutStream.Position := PosPlaceholder;
        N := LongInt(EndPos);
        OutStream.WriteBuffer(N, 4);
        OutStream.Position := EndPos;
      end;
    end;

    if Length(Trailer) > 0 then
      OutStream.WriteBuffer(Trailer[0], Length(Trailer));

    OutStream.Position := 0;
    AStream.CopyFrom(OutStream, OutStream.Size);
    SetLength(FRawBytes, SizeInt(OutStream.Size));
    OutStream.Position := 0;
    if OutStream.Size > 0 then OutStream.ReadBuffer(FRawBytes[0], SizeInt(OutStream.Size));
  finally
    OutStream.Free;
  end;
end;

procedure Tfr246FRFDoc.SaveToFile(const AFileName: string);
var S: TFileStream;
begin
  S := TFileStream.Create(AFileName, fmCreate);
  try SaveToStream(S); finally S.Free; end;
end;

function Tfr246FRFDoc.ObjectCount: Integer;
begin Result := FObjects.Count; end;

function Tfr246FRFDoc.GetObject(Index: Integer): Tfr246FRFObject;
begin
  if (Index < 0) or (Index >= FObjects.Count) then Exit(nil);
  Result := Tfr246FRFObject(FObjects[Index]);
end;

function Tfr246FRFDoc.GetPage(Index: Integer): Tfr246FRFPage;
begin
  if (Index < 0) or (Index >= FPages.Count) then Exit(nil);
  Result := Tfr246FRFPage(FPages[Index]);
end;

function Tfr246FRFDoc.PageCount: Integer;
begin Result := FPages.Count; end;

function Tfr246FRFDoc.CodePageName: string;
begin Result := fr246CodePageText(FCodePage); end;

function Tfr246FRFDoc.MemoModeName: string;
begin Result := fr246MemoModeText(FMemoMode); end;

function Tfr246FRFDoc.VersionLabel: string;
begin
  Result := IntToStr(Version);
  if Version > 28 then Result := Result + '.' + IntToStr(MinorVersion);
  if Version >= FR_VER_33 then
    Result := Result + ' (fr246 定制版 / UTF-16LE Memo)'
  else if Version >= FR_VER_29 then
    Result := Result + ' (fr246 过渡版 / 混合编码)'
  else
    Result := Result + ' (FastReport 标准格式)';
end;

function Tfr246FRFDoc.Diagnose: string;
var
  I, ParsedCnt: Integer;
  Modes: array[Tfr246MemoMode] of Integer;
  M: Tfr246MemoMode;
begin
  ParsedCnt := 0;
  for M := Low(Tfr246MemoMode) to High(Tfr246MemoMode) do Modes[M] := 0;
  for I := 0 to FObjects.Count - 1 do
  begin
    if GetObject(I).FieldsParsed then Inc(ParsedCnt);
    Inc(Modes[GetObject(I).MemoModeUsed]);
  end;
  Result := '文件版本      : ' + VersionLabel + LineEnding +
            'Memo 编码策略 : ' + MemoModeName + LineEnding +
            '短字符串代码页: ' + CodePageName + LineEnding +
            '页面数        : ' + IntToStr(PageCount) + LineEnding +
            '对象数        : ' + IntToStr(ObjectCount) +
              ' (公共字段已解析 ' + IntToStr(ParsedCnt) + ')' + LineEnding +
            '实际 Memo 编码: UTF-16LE ' + IntToStr(Modes[mmUTF16LE]) +
              ' / ANSI ' + IntToStr(Modes[mmAnsi]) +
              ' / 其他 ' + IntToStr(Modes[mmUTF8Tagged] + Modes[mmV22]) + LineEnding +
            '报表摘要      : ' + BoolToStr(ReportInfo.Present, True) + LineEnding +
            '打印机        : ' + PrinterName + LineEnding +
            '尾部数据      : ' + IntToStr(Length(Trailer)) + ' 字节' + LineEnding +
            '终止符复用计数: ' + IntToStr(FTermAnomalies) +
              ' (定制版特性，非错误)' + LineEnding +
            '解析状态      : ' + BoolToStr(ParsedOK, True) + LineEnding;
  if FWarnings.Count > 0 then
    Result := Result + '警告 (' + IntToStr(FWarnings.Count) + '):' + LineEnding + FWarnings.Text
  else
    Result := Result + '警告          : 无' + LineEnding;
end;

end.
