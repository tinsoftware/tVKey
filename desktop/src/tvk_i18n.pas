{ tVKey – đa ngôn ngữ (i18n) theo kiểu gettext.
  - Ngôn ngữ nguồn: tiếng Việt. Mọi chuỗi giao diện / báo cáo viết 'chuỗi tiếng Việt'.
  - Bản dịch: lang/<mã>.po (định dạng PO chuẩn – sửa bằng Poedit, Weblate, Crowdin…). scripts/i18n.py trích chuỗi,
    cập nhật lang/tvkey.pot + lang/*.po và sinh src/tvk_lang_data.inc (nhúng bản dịch vào exe).
  - Thêm ngôn ngữ không cần build lại: đặt <mã>.po cạnh exe hoặc trong thư mục lang\ cạnh exe.
  - Chọn ngôn ngữ: tham số --lang, biến môi trường TVK_LANG, cài đặt (app/Lang) hoặc 'auto' = theo ngôn ngữ Windows;
    ngôn ngữ chưa có bản dịch → tiếng Anh. }
unit tvk_i18n;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

{ dịch một chuỗi nguồn (tiếng Việt); chưa có bản dịch → giữ nguyên }
function _(const S: string): string;
{ Pref: 'auto' | 'vi' | 'en' | mã ngôn ngữ có file .po }
procedure I18nInit(const Pref: string);
{ ngôn ngữ đang dùng, VD 'vi', 'en' }
function CurLang: string;
function IsVi: Boolean;
{ ngôn ngữ của hệ điều hành (mã ISO 639-1, VD 'vi', 'en', 'ja') }
function SystemLang: string;
{ các ngôn ngữ có sẵn: vi, các bản nhúng, các file .po cạnh exe }
function AvailableLangs: TStringArray;
function LangName(const Code: string): string;

implementation

uses
  contnrs
  {$IFDEF WINDOWS}, Windows{$ENDIF};

{$I tvk_lang_data.inc}

var
  GLang: string = 'vi';
  GTbl: TFPStringHashTable = nil;

function _(const S: string): string;
var
  p: Integer;
begin
  Result := '';
  if (GTbl <> nil) and (S <> '') then
    Result := GTbl.Items[S];
  if Result <> '' then
    Exit;
  Result := S;
  // ngữ cảnh kiểu pgettext: '@org|Đơn vị' – cùng chữ nguồn, dịch khác theo ngữ cảnh; chưa dịch thì bỏ tiền tố
  if (S <> '') and (S[1] = '@') then
  begin
    p := Pos('|', S);
    if p > 0 then
      Result := Copy(S, p + 1, MaxInt);
  end;
end;

function CurLang: string;
begin
  Result := GLang;
end;

function IsVi: Boolean;
begin
  Result := GLang = 'vi';
end;

{$IFDEF WINDOWS}
const
  LOCALE_SISO639LANGNAME = $59;

function GetUserDefaultUILanguage: Word; stdcall; external 'kernel32.dll';
{$ENDIF}

function SystemLang: string;
{$IFDEF WINDOWS}
var
  buf: array[0..15] of WideChar;
  id: Word;
{$ENDIF}
begin
  Result := '';
  {$IFDEF WINDOWS}
  id := GetUserDefaultUILanguage;
  if GetLocaleInfoW(id, LOCALE_SISO639LANGNAME, @buf[0], Length(buf)) > 0 then
    Result := LowerCase(UTF8Encode(WideString(PWideChar(@buf[0]))));
  if (Result = '') and ((id and $3FF) = $2A) then
    Result := 'vi';
  {$ELSE}
  Result := GetEnvironmentVariable('LC_ALL');
  if Result = '' then
    Result := GetEnvironmentVariable('LC_MESSAGES');
  if Result = '' then
    Result := GetEnvironmentVariable('LANG');
  Result := LowerCase(Copy(Result, 1, 2));
  if (Result = 'c') or (Result = 'po') then   // C / POSIX
    Result := 'en';
  {$ENDIF}
  if Result = '' then
    Result := 'en';
end;

function ExeDir: string;
begin
  Result := ExtractFilePath(ParamStr(0));
end;

function ExternalPo(const Code: string): string;
begin
  Result := ExeDir + 'lang' + PathDelim + Code + '.po';
  if FileExists(Result) then
    Exit;
  Result := ExeDir + Code + '.po';
  if not FileExists(Result) then
    Result := '';
end;

function HasEmbedded(const Code: string): Boolean;
begin
  Result := Pos(';' + Code + ';', ';' + EMB_LANGS + ';') > 0;
end;

{ giải mã chuỗi trong PO: "…" với \" \\ \n \t }
function PoUnquote(const L: string): string;
var
  i: Integer;
  s: string;
begin
  Result := '';
  s := Trim(L);
  if (Length(s) < 2) or (s[1] <> '"') then
    Exit;
  i := 2;
  while i < Length(s) do
  begin
    if (s[i] = '\') and (i + 1 < Length(s)) then
    begin
      Inc(i);
      case s[i] of
        'n': Result := Result + #10;
        't': Result := Result + #9;
        'r': Result := Result + #13;
      else
        Result := Result + s[i];
      end;
    end
    else
      Result := Result + s[i];
    Inc(i);
  end;
end;

{ đọc file .po vào bảng; trả về giá trị trường header (nếu cần) }
procedure LoadPo(const FileName: string; Tbl: TFPStringHashTable; Header: TStrings);
var
  L: TStringList;
  i: Integer;
  t, id, str, mode: string;
  fuzzy: Boolean;

  procedure Flush;
  begin
    if (mode <> '') and not fuzzy then
    begin
      if (id = '') and (Header <> nil) then
        Header.Text := str
      else if (id <> '') and (str <> '') then
        Tbl.Items[id] := str;
    end;
    id := '';
    str := '';
    mode := '';
    fuzzy := False;
  end;

begin
  L := TStringList.Create;
  try
    try
      L.LoadFromFile(FileName);
    except
      Exit;
    end;
    id := '';
    str := '';
    mode := '';
    fuzzy := False;
    for i := 0 to L.Count - 1 do
    begin
      t := Trim(L[i]);
      if i = 0 then
        t := StringReplace(t, #$EF#$BB#$BF, '', []);   // BOM
      if t = '' then
      begin
        Flush;
        Continue;
      end;
      if Copy(t, 1, 2) = '#,' then
      begin
        if mode = 'str' then
          Flush;
        fuzzy := Pos('fuzzy', t) > 0;
      end
      else if t[1] = '#' then
        Continue
      else if Copy(t, 1, 6) = 'msgid ' then
      begin
        if mode = 'str' then
        begin
          // giữ cờ fuzzy của mục mới nếu có
          Flush;
        end;
        mode := 'id';
        id := PoUnquote(Copy(t, 7, MaxInt));
      end
      else if Copy(t, 1, 7) = 'msgstr ' then
      begin
        mode := 'str';
        str := PoUnquote(Copy(t, 8, MaxInt));
      end
      else if t[1] = '"' then
      begin
        if mode = 'id' then
          id := id + PoUnquote(t)
        else if mode = 'str' then
          str := str + PoUnquote(t);
      end;
    end;
    Flush;
  finally
    L.Free;
  end;
end;

procedure I18nInit(const Pref: string);
var
  code, po: string;
begin
  code := LowerCase(Trim(Pref));
  if (code = '') or (code = 'auto') then
  begin
    code := LowerCase(Trim(SysUtils.GetEnvironmentVariable('TVK_LANG')));
    if (code = '') or (code = 'auto') then
      code := SystemLang;
  end;
  po := '';
  if code <> 'vi' then
  begin
    po := ExternalPo(code);
    if (po = '') and not HasEmbedded(code) then
      code := 'en';   // chưa có bản dịch → tiếng Anh
    if po = '' then
      po := ExternalPo(code);
  end;
  FreeAndNil(GTbl);
  GLang := code;
  if code = 'vi' then
    Exit;
  GTbl := TFPStringHashTable.Create;
  LoadEmbedded(code, GTbl);
  if po <> '' then
    LoadPo(po, GTbl, nil);   // file .po cạnh exe ghi đè / bổ sung bản nhúng
end;

function AvailableLangs: TStringArray;
var
  L: TStringList;
  sr: TSearchRec;
  a: TStringArray;
  s, d: string;
  i: Integer;
begin
  L := TStringList.Create;
  try
    L.Add('vi');
    for s in EMB_LANGS.Split([';']) do
      if (s <> '') and (L.IndexOf(s) < 0) then
        L.Add(s);
    for d in [ExeDir, ExeDir + 'lang' + PathDelim] do
      if FindFirst(d + '*.po', faAnyFile, sr) = 0 then
      try
        repeat
          s := LowerCase(ChangeFileExt(sr.Name, ''));
          if (Length(s) in [2, 3, 5]) and (L.IndexOf(s) < 0) then
            L.Add(s);
        until FindNext(sr) <> 0;
      finally
        SysUtils.FindClose(sr);
      end;
    SetLength(a, L.Count);
    for i := 0 to L.Count - 1 do
      a[i] := L[i];
    Result := a;
  finally
    L.Free;
  end;
end;

function LangName(const Code: string): string;
var
  h: TStringList;
  t: TFPStringHashTable;
  po: string;
begin
  case Code of
    'vi': Exit('Tiếng Việt');
    'en': Exit('English');
    'fr': Exit('Français');
    'ja': Exit('日本語');
    'ko': Exit('한국어');
    'zh': Exit('中文');
    'th': Exit('ไทย');
    'de': Exit('Deutsch');
    'es': Exit('Español');
  end;
  Result := UpperCase(Code);
  po := ExternalPo(Code);
  if po = '' then
    Exit;
  h := TStringList.Create;
  t := TFPStringHashTable.Create;
  try
    h.NameValueSeparator := ':';
    LoadPo(po, t, h);
    if Trim(h.Values['X-Language-Name']) <> '' then
      Result := Trim(h.Values['X-Language-Name']);
  finally
    h.Free;
    t.Free;
  end;
end;

finalization
  FreeAndNil(GTbl);
end.
