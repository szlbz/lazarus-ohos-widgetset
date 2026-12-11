{ sqlite3min.pas - 极简 SQLite3 绑定，供 OpenHarmony 演示程序使用。

  只声明 demo 需要的入口，避免引入 FPC 的 fcl-db / sqldb 包（这两个包在
  x86_64-ohos 上还没有编译产出）。

  运行时依赖随 HAP 一起打包的 libsqlite3.so（由 sqlite3 合源码用 OHOS NDK
  clang 编译，见 sqlite-build/build-sqlite.sh）。因此这里直接写
  external 'sqlite3'，链接期由 -Fl 指向的目录解析，运行期由应用的 libs
  目录解析。 }
unit sqlite3min;

{$mode objfpc}{$H+}

interface

type
  Psqlite3 = Pointer;
  Psqlite3_stmt = Pointer;

const
  SQLITE_OK = 0;
  SQLITE_ROW = 100;
  SQLITE_DONE = 101;

  { sqlite3_destructor_type: 传 Pointer(-1) 表示 SQLITE_TRANSIENT，
    让 SQLite 自己复制一份字符串。 }
  SQLITE_TRANSIENT = Pointer(-1);

function sqlite3_open(filename: PAnsiChar; out db: Psqlite3): LongInt; cdecl;
  external 'sqlite3' name 'sqlite3_open';
function sqlite3_close(db: Psqlite3): LongInt; cdecl;
  external 'sqlite3' name 'sqlite3_close';
function sqlite3_errmsg(db: Psqlite3): PAnsiChar; cdecl;
  external 'sqlite3' name 'sqlite3_errmsg';
function sqlite3_exec(db: Psqlite3; sql: PAnsiChar; callback: Pointer;
  arg: Pointer; errmsg: Pointer): LongInt; cdecl;
  external 'sqlite3' name 'sqlite3_exec';
function sqlite3_prepare_v2(db: Psqlite3; sql: PAnsiChar; nbyte: LongInt;
  out stmt: Psqlite3_stmt; tail: Pointer): LongInt; cdecl;
  external 'sqlite3' name 'sqlite3_prepare_v2';
function sqlite3_step(stmt: Psqlite3_stmt): LongInt; cdecl;
  external 'sqlite3' name 'sqlite3_step';
function sqlite3_finalize(stmt: Psqlite3_stmt): LongInt; cdecl;
  external 'sqlite3' name 'sqlite3_finalize';
function sqlite3_reset(stmt: Psqlite3_stmt): LongInt; cdecl;
  external 'sqlite3' name 'sqlite3_reset';
function sqlite3_bind_text(stmt: Psqlite3_stmt; index: LongInt;
  value: PAnsiChar; n: LongInt; destructor_: Pointer): LongInt; cdecl;
  external 'sqlite3' name 'sqlite3_bind_text';
function sqlite3_bind_int64(stmt: Psqlite3_stmt; index: LongInt;
  value: Int64): LongInt; cdecl;
  external 'sqlite3' name 'sqlite3_bind_int64';
function sqlite3_bind_null(stmt: Psqlite3_stmt; index: LongInt): LongInt; cdecl;
  external 'sqlite3' name 'sqlite3_bind_null';
function sqlite3_column_count(stmt: Psqlite3_stmt): LongInt; cdecl;
  external 'sqlite3' name 'sqlite3_column_count';
function sqlite3_column_type(stmt: Psqlite3_stmt; col: LongInt): LongInt; cdecl;
  external 'sqlite3' name 'sqlite3_column_type';
function sqlite3_column_int64(stmt: Psqlite3_stmt; col: LongInt): Int64; cdecl;
  external 'sqlite3' name 'sqlite3_column_int64';
function sqlite3_column_text(stmt: Psqlite3_stmt; col: LongInt): PAnsiChar; cdecl;
  external 'sqlite3' name 'sqlite3_column_text';
function sqlite3_last_insert_rowid(db: Psqlite3): Int64; cdecl;
  external 'sqlite3' name 'sqlite3_last_insert_rowid';
function sqlite3_changes(db: Psqlite3): LongInt; cdecl;
  external 'sqlite3' name 'sqlite3_changes';

type
  { 一层很薄的封装：只管开/关和语句执行，查询仍用原生 stmt，
    这样 SQL 在 demo 里是直白可见的。 }
  TSQLiteDB = class
  private
    FHandle: Psqlite3;
    FFileName: string;
  public
    constructor Create(const AFileName: string);
    destructor Destroy; override;
    { 执行不返回结果集的语句；失败抛异常。 }
    procedure Exec(const ASQL: string);
    { 执行一条带参数的写语句。 }
    procedure ExecParams(const ASQL: string; const AParams: array of string);
    { 取单值查询结果（例如 SELECT COUNT(*)）；无行时返回 0。 }
    function ScalarInt(const ASQL: string): Int64;
    function LastInsertRowID: Int64;
    function Changes: LongInt;
    function ErrorMessage: string;
    property Handle: Psqlite3 read FHandle;
    property FileName: string read FFileName;
  end;

implementation

uses
  SysUtils;

constructor TSQLiteDB.Create(const AFileName: string);
var
  rc: LongInt;
begin
  inherited Create;
  FFileName := AFileName;
  FHandle := nil;
  rc := sqlite3_open(PAnsiChar(AnsiString(AFileName)), FHandle);
  if rc <> SQLITE_OK then
    raise Exception.CreateFmt('sqlite3_open(%s) failed: %s',
      [AFileName, ErrorMessage]);
end;

destructor TSQLiteDB.Destroy;
begin
  if FHandle <> nil then
    sqlite3_close(FHandle);
  inherited Destroy;
end;

function TSQLiteDB.ErrorMessage: string;
begin
  if FHandle = nil then
    Exit('no database handle');
  Result := string(AnsiString(sqlite3_errmsg(FHandle)));
end;

procedure TSQLiteDB.Exec(const ASQL: string);
var
  rc: LongInt;
begin
  rc := sqlite3_exec(FHandle, PAnsiChar(AnsiString(ASQL)), nil, nil, nil);
  if rc <> SQLITE_OK then
    raise Exception.CreateFmt('SQL failed (%d): %s'#10'%s',
      [rc, ASQL, ErrorMessage]);
end;

procedure TSQLiteDB.ExecParams(const ASQL: string; const AParams: array of string);
var
  stmt: Psqlite3_stmt;
  rc: LongInt;
  I: Integer;
begin
  stmt := nil;
  rc := sqlite3_prepare_v2(FHandle, PAnsiChar(AnsiString(ASQL)), -1, stmt, nil);
  if rc <> SQLITE_OK then
    raise Exception.CreateFmt('prepare failed (%d): %s'#10'%s',
      [rc, ASQL, ErrorMessage]);
  try
    for I := 0 to High(AParams) do
      sqlite3_bind_text(stmt, I + 1, PAnsiChar(AnsiString(AParams[I])), -1,
        SQLITE_TRANSIENT);
    rc := sqlite3_step(stmt);
    if (rc <> SQLITE_DONE) and (rc <> SQLITE_ROW) then
      raise Exception.CreateFmt('step failed (%d): %s'#10'%s',
        [rc, ASQL, ErrorMessage]);
  finally
    sqlite3_finalize(stmt);
  end;
end;

function TSQLiteDB.ScalarInt(const ASQL: string): Int64;
var
  stmt: Psqlite3_stmt;
  rc: LongInt;
begin
  Result := 0;
  stmt := nil;
  rc := sqlite3_prepare_v2(FHandle, PAnsiChar(AnsiString(ASQL)), -1, stmt, nil);
  if rc <> SQLITE_OK then Exit;
  try
    if sqlite3_step(stmt) = SQLITE_ROW then
      Result := sqlite3_column_int64(stmt, 0);
  finally
    sqlite3_finalize(stmt);
  end;
end;

function TSQLiteDB.LastInsertRowID: Int64;
begin
  Result := sqlite3_last_insert_rowid(FHandle);
end;

function TSQLiteDB.Changes: LongInt;
begin
  Result := sqlite3_changes(FHandle);
end;

end.
