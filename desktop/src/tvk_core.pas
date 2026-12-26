{ tVKey – gọi lõi Rust (tvkey.dll) qua C ABI. Khai báo gốc: crates/tvkey-ffi/include/tvkey.h. }
unit tvk_core;

{$mode objfpc}{$H+}

interface

const
  ABI = 1;
  OPT_METHOD = 0; OPT_MODERN_TONE = 1; OPT_SPELL_CHECK = 2; OPT_RESTORE_INVALID = 3; OPT_FREE_MARKING = 4;
  OPT_MACROS = 7;
  CS_UNICODE = 0; CS_DECOMPOSED = 1; CS_TCVN3 = 2; CS_VNI = 3; CS_VIQR = 4; CS_MOJIBAKE = 5; CS_PLAIN = 6;

type
  { một lần sửa: xoá Del ký tự trước con trỏ, chèn Ins (UTF-8), rồi cho phím gốc đi tiếp nếu Pass }
  TEditCmd = record
    Del: Integer;
    Ins: string;
    Pass: Boolean;
  end;

  THint = record
    Del: Integer;
    Ins, Note: string;
  end;
  THints = array of THint;

  { TCore – một máy gõ. Không dùng chung giữa các luồng. }
  TCore = class
  private
    FE: Pointer;
    function Take(Pass: LongWord): TEditCmd;
    function ResultText: string;
  public
    constructor Create;
    destructor Destroy; override;
    procedure SetOpt(Opt, Value: LongWord);
    { mỗi dòng "vn = Việt Nam" }
    procedure SetMacros(const Lines: string);
    procedure Reset;
    function Key(C: WideChar): TEditCmd;
    function Backspace: TEditCmd;
    procedure LoadWord(const S: string);
    function Convert(const S: string; FromCs, ToCs: LongWord): string;
    function Rescue(const S: string): string;
    { mỗi dòng ra: trạng thái (0–4, xem tvkey.h), TAB, địa chỉ, TAB, ghi chú }
    function Address(const S: string): string;
    { cùng dạng, nhưng chữ có thể chứa TAB: ghi chú nằm sau TAB cuối cùng }
    function Clean(const S: string; Kind, Flags: LongWord): string;
    function Suggest(const Before: string; Y, M, D: Word): THints;
  end;

function DetectCharset(const S: string): Integer;
function CoreAbi: Integer;

implementation

uses
  Classes, SysUtils;

const
  LIB = {$IFDEF WINDOWS}'tvkey.dll'{$ELSE}'tvkey'{$ENDIF};

function tvk_abi_version: LongWord; cdecl; external LIB;
function tvk_new: Pointer; cdecl; external LIB;
procedure tvk_free(e: Pointer); cdecl; external LIB;
function tvk_set_option(e: Pointer; o, v: LongWord): LongWord; cdecl; external LIB;
procedure tvk_reset(e: Pointer); cdecl; external LIB;
function tvk_key(e: Pointer; cp: LongWord): LongWord; cdecl; external LIB;
function tvk_backspace(e: Pointer): LongWord; cdecl; external LIB;
function tvk_edit_delete(e: Pointer): LongWord; cdecl; external LIB;
function tvk_edit_insert(e: Pointer): PAnsiChar; cdecl; external LIB;
function tvk_edit_insert_len(e: Pointer): SizeUInt; cdecl; external LIB;
function tvk_load_word(e: Pointer; p: PAnsiChar; n: SizeUInt): LongWord; cdecl; external LIB;
function tvk_set_macro(e: Pointer; k: PAnsiChar; kn: SizeUInt; t: PAnsiChar; tn: SizeUInt): LongWord; cdecl; external LIB;
procedure tvk_clear_macros(e: Pointer); cdecl; external LIB;
function tvk_result(e: Pointer): PAnsiChar; cdecl; external LIB;
function tvk_result_len(e: Pointer): SizeUInt; cdecl; external LIB;
function tvk_detect_charset(p: PAnsiChar; n: SizeUInt): LongWord; cdecl; external LIB;
function tvk_convert(e: Pointer; p: PAnsiChar; n: SizeUInt; f, t: LongWord): LongWord; cdecl; external LIB;
function tvk_rescue(e: Pointer; p: PAnsiChar; n: SizeUInt): LongWord; cdecl; external LIB;
function tvk_address(e: Pointer; p: PAnsiChar; n: SizeUInt): LongWord; cdecl; external LIB;
function tvk_clean(e: Pointer; p: PAnsiChar; n: SizeUInt; k, f: LongWord): LongWord; cdecl; external LIB;
function tvk_suggest(e: Pointer; p: PAnsiChar; n: SizeUInt; today: LongWord): LongWord; cdecl; external LIB;

function Str(P: PAnsiChar; N: SizeUInt): string;
begin
  Result := '';
  if N > 0 then
    SetString(Result, P, N);
end;

function CoreAbi: Integer;
begin
  Result := tvk_abi_version;
end;

function DetectCharset(const S: string): Integer;
begin
  Result := tvk_detect_charset(PAnsiChar(S), Length(S));
end;

constructor TCore.Create;
begin
  inherited Create;
  FE := tvk_new;
end;

destructor TCore.Destroy;
begin
  tvk_free(FE);
  inherited Destroy;
end;

procedure TCore.SetOpt(Opt, Value: LongWord);
begin
  tvk_set_option(FE, Opt, Value);
end;

procedure TCore.SetMacros(const Lines: string);
var
  L: TStringList;
  i, p: Integer;
  k, v: string;
begin
  tvk_clear_macros(FE);
  L := TStringList.Create;
  try
    L.Text := Lines;
    for i := 0 to L.Count - 1 do
    begin
      p := Pos('=', L[i]);
      if p = 0 then
        Continue;
      k := Trim(Copy(L[i], 1, p - 1));
      v := StringReplace(Trim(Copy(L[i], p + 1, MaxInt)), '\n', #10, [rfReplaceAll]);
      if (k <> '') and (v <> '') then
        tvk_set_macro(FE, PAnsiChar(k), Length(k), PAnsiChar(v), Length(v));
    end;
  finally
    L.Free;
  end;
end;

procedure TCore.Reset;
begin
  tvk_reset(FE);
end;

function TCore.Take(Pass: LongWord): TEditCmd;
begin
  Result.Pass := Pass <> 0;
  Result.Del := tvk_edit_delete(FE);
  Result.Ins := Str(tvk_edit_insert(FE), tvk_edit_insert_len(FE));
end;

function TCore.Key(C: WideChar): TEditCmd;
begin
  Result := Take(tvk_key(FE, Ord(C)));
end;

function TCore.Backspace: TEditCmd;
begin
  Result := Take(tvk_backspace(FE));
end;

procedure TCore.LoadWord(const S: string);
begin
  tvk_load_word(FE, PAnsiChar(S), Length(S));
end;

function TCore.ResultText: string;
begin
  Result := Str(tvk_result(FE), tvk_result_len(FE));
end;

function TCore.Convert(const S: string; FromCs, ToCs: LongWord): string;
begin
  Result := S;
  if (S <> '') and (tvk_convert(FE, PAnsiChar(S), Length(S), FromCs, ToCs) <> 0) then
    Result := ResultText;
end;

function TCore.Rescue(const S: string): string;
begin
  Result := S;
  if (S <> '') and (tvk_rescue(FE, PAnsiChar(S), Length(S)) <> 0) then
    Result := ResultText;
end;

function TCore.Address(const S: string): string;
begin
  Result := '';
  if (S <> '') and (tvk_address(FE, PAnsiChar(S), Length(S)) <> 0) then
    Result := ResultText;
end;

function TCore.Clean(const S: string; Kind, Flags: LongWord): string;
begin
  Result := '';
  if (S <> '') and (tvk_clean(FE, PAnsiChar(S), Length(S), Kind, Flags) <> 0) then
    Result := ResultText;
end;

function TCore.Suggest(const Before: string; Y, M, D: Word): THints;
var
  n, i: Integer;
  L: TStringList;
  p: TStringArray;
begin
  Result := nil;
  if Before = '' then
    Exit;
  n := tvk_suggest(FE, PAnsiChar(Before), Length(Before), LongWord(Y) * 10000 + M * 100 + D);
  if n = 0 then
    Exit;
  L := TStringList.Create;
  try
    L.Text := ResultText;
    SetLength(Result, L.Count);
    for i := 0 to L.Count - 1 do
    begin
      p := L[i].Split([#9]);
      Result[i].Del := StrToIntDef(p[0], 0);
      Result[i].Ins := p[1];
      if Length(p) > 2 then
        Result[i].Note := p[2];
    end;
  finally
    L.Free;
  end;
end;

end.
