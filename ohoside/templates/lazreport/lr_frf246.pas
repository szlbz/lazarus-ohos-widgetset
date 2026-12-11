unit lr_frf246;

{******************************************************************
  lr_frf246 -- LazReport 内建的 FastReport 2.46 (fr246 定制分支) .FRF 读取支持

  为什么内建在 LazReport 里：
    QF 分支的 LazReport 已高度定制、行为接近 fr2.46，报表引擎/设计器/预览器
    都由它承担。把 frf 兼容放在引擎内部，业务代码无需额外 uses、无需外部包：
        frReport1.LoadFromFile('C:\111\report\外加剂检验2025.frf');
        frReport1.DesignReport;          // 设计器「打开 *.frf」同样可用
        frReport1.ShowPreparedReport;

  工作原理：
    lr_class.pas 留了两处钩子（fr246LoadHook / fr246SaveHook，nil 时行为不变），
    本单元在 initialization 时安装：
      * LoadHook：探测流头，识别定制格式（frVersion>=29 且第二字节=7，
        或版本号 > frCurrentVersion）→ fr246_frf 解析 → fr246_lrfbridge 生成
        LazReport XML → LoadFromXMLStream 装入。标准 LazReport 格式
        （23/24/25/26/31…）完全不受影响，仍走原生读取器。
      * SaveHook：从定制 FRF 载入的报表若被直接二进制保存，会用 LazReport
        不兼容格式覆盖原始 .frf（Delphi 端将打不开），此时给出明确异常，
        提示改用「另存为 .LRF」。调用 fr246AllowBinarySave 可解除。

  说明：
    * 原始 .FRF 始终是唯一权威源；转换是结构级的，交叉表/大写金额/插件等
      定制对象降级为 TfrMemoView，建议转换后在设计器里复核版面。
    * 报表实例销毁后登记表不会自动清理（无法挂钩析构），极小概率误拦
      同地址新实例，此时调用 fr246AllowBinarySave 即可。
 ******************************************************************}

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, LR_Class, fr246_frf, fr246_lrfbridge;

{ 解除「禁止二进制保存」标记（保存为 .frf/.lrf 前调用） }
procedure fr246AllowBinarySave(AReport: TfrReport);
{ 该报表是否由 fr246 定制 FRF 载入 }
function fr246IsCustomLoaded(AReport: TfrReport): Boolean;

implementation

type
  Tfr246Hooks = class
  private
    FCustom: TFPList;   // 已从定制 FRF 载入的 TfrReport 实例（弱引用）
  public
    constructor Create;
    destructor Destroy; override;
    function LoadHook(AReport: TObject; AStream: TStream): Boolean;
    function SaveHook(AReport: TObject; AStream: TStream): Boolean;
    procedure MarkCustom(AReport: TfrReport);
    procedure UnmarkCustom(AReport: TfrReport);
  end;

var
  Hooks: Tfr246Hooks = nil;

constructor Tfr246Hooks.Create;
begin
  inherited Create;
  FCustom := TFPList.Create;
end;

destructor Tfr246Hooks.Destroy;
begin
  FCustom.Free;
  inherited Destroy;
end;

procedure Tfr246Hooks.MarkCustom(AReport: TfrReport);
begin
  if (AReport <> nil) and (FCustom.IndexOf(AReport) < 0) then
    FCustom.Add(AReport);
end;

procedure Tfr246Hooks.UnmarkCustom(AReport: TfrReport);
begin
  if AReport <> nil then FCustom.Remove(AReport);
end;

function Tfr246Hooks.LoadHook(AReport: TObject; AStream: TStream): Boolean;
var
  Peek: array[0..1] of Byte;
  OldPos: Int64;
  Doc: Tfr246FRFDoc;
  MS: TMemoryStream;
  Log: string;
  Custom: Boolean;
begin
  Result := False;
  OldPos := AStream.Position;
  Peek[0] := 0;
  Peek[1] := 0;
  try
    if AStream.Read(Peek, 2) <> 2 then Exit;
  finally
    AStream.Position := OldPos;
  end;

  { 定制格式判定：
      - 版本 > frCurrentVersion(31)：LazReport 原生读取必然报「版本无效」；
      - 29..31 且第二字节=7：标准布局此处是 PrintToDefault 字(2字节)的低位，
        取值 0/1，不可能是 7；而定制格式此处恒为次版本号 7。 }
  Custom := (Peek[0] > frCurrentVersion) or
            ((Peek[0] >= 29) and (Peek[1] = 7));
  if not Custom then Exit;

  Doc := Tfr246FRFDoc.Create;
  try
    try
      Doc.LoadFromStream(AStream);
    except
      on E: Exception do
      begin
        if Peek[0] > frCurrentVersion then
          raise ELazReportException.Create('fr246: 定制 FRF 读取失败: ' + E.Message);
        AStream.Position := OldPos;   { 29..31 解析失败：交给原生再试 }
        Exit;
      end;
    end;
    if not Doc.ParsedOK then
    begin
      if Peek[0] > frCurrentVersion then
        raise ELazReportException.Create('fr246: 定制 FRF 解析失败: ' + Doc.LastError);
      AStream.Position := OldPos;
      Exit;
    end;

    MS := TMemoryStream.Create;
    try
      if not fr246DocToLRF(Doc, MS, Log) then
        raise ELazReportException.Create('fr246: FRF -> LazReport 转换失败: ' + Log);
      MS.Position := 0;
      TfrReport(AReport).LoadFromXMLStream(MS);
    finally
      MS.Free;
    end;
    MarkCustom(TfrReport(AReport));
    Result := True;
  finally
    Doc.Free;
  end;
end;

function Tfr246Hooks.SaveHook(AReport: TObject; AStream: TStream): Boolean;
begin
  Result := (FCustom.IndexOf(AReport) >= 0);
  if Result then
    raise ELazReportException.Create(
      '该报表由 fr246 定制版 .FRF 载入。' + LineEnding +
      'LazReport 的二进制保存格式与原文件不兼容，直接保存会导致 Delphi 端无法打开。' + LineEnding +
      '请用「另存为」保存为 .LRF 文件；如确需二进制保存，调用 fr246AllowBinarySave(报表) 后重试。');
end;

procedure fr246AllowBinarySave(AReport: TfrReport);
begin
  if Hooks <> nil then Hooks.UnmarkCustom(AReport);
end;

function fr246IsCustomLoaded(AReport: TfrReport): Boolean;
begin
  Result := (Hooks <> nil) and (Hooks.FCustom.IndexOf(AReport) >= 0);
end;

initialization
  Hooks := Tfr246Hooks.Create;
  fr246LoadHook := @Hooks.LoadHook;
  fr246SaveHook := @Hooks.SaveHook;

finalization
  fr246LoadHook := nil;
  fr246SaveHook := nil;
  FreeAndNil(Hooks);

end.
