{ tVKey – cấu hình JSON. Portable: ghi được cạnh exe thì lưu ở đó, không thì %APPDATA%\tinsoftware\tVKey.
  Biến môi trường TVK_DATA tách dữ liệu thử. Không bao giờ lưu phím gõ. }
unit tvk_conf;

{$mode objfpc}{$H+}

interface

type
  TConf = record
    Enabled: Boolean;         // đang gõ tiếng Việt
    Method: Integer;          // 0 Telex · 1 Simple Telex · 2 VNI · 3 VIQR
    ModernTone, SpellCheck, Restore, FreeMarking: Boolean;
    MacroOn: Boolean;
    Macros: string;
    Suggest: Boolean;         // số tiền thành chữ, ngày âm lịch
    SheetTab: Boolean;        // trong Excel, Tab vẫn sang ô bên thay vì chèn gợi ý
    FixAuto: Boolean;         // trình duyệt, Excel tự điền chữ
    PerApp: Boolean;          // nhớ Việt / Anh theo ứng dụng (chỉ trong phiên chạy)
    Exclude: string;          // "game.exe, code.exe"
    HotToggle: Integer;       // 0 Ctrl+Shift · 1 Alt+Z · 2 tắt
    HotRescue: Integer;       // 0 Ctrl+Alt+Z · 1 Ctrl+Shift+Z · 2 tắt
    Lang: string;
    Zoom: Integer;
  end;

function DefaultConf: TConf;
function LoadConf: TConf;
function SaveConf(const C: TConf): Boolean;
function DataDir: string;
function ExePath: string;
{ khởi động cùng Windows (HKCU, không cần quyền quản trị) }
function AutoStart: Boolean;
procedure SetAutoStart(On_: Boolean);

implementation

uses
  Classes, SysUtils, fpjson, jsonparser {$IFDEF WINDOWS}, Windows, registry{$ENDIF};

var
  GDir: string = '';

function ExePath: string;
{$IFDEF WINDOWS}
var
  buf: array[0..1023] of WideChar;
begin
  buf[0] := #0;
  GetModuleFileNameW(0, buf, Length(buf));
  Result := UTF8Encode(UnicodeString(PWideChar(@buf)));
end;
{$ELSE}
begin
  Result := ParamStr(0);
end;
{$ENDIF}

function Env(const Name: string): string;
begin
  Result := UTF8Encode(SysUtils.GetEnvironmentVariable(UnicodeString(Name)));
end;

function CanWrite(const Dir: string): Boolean;
var
  h: THandle;
  f: string;
begin
  f := Dir + '.tvkey-thu';
  h := FileCreate(f);
  Result := h <> THandle(-1);
  if Result then
  begin
    FileClose(h);
    SysUtils.DeleteFile(f);
  end;
end;

function DataDir: string;
begin
  if GDir = '' then
  begin
    GDir := Env('TVK_DATA');
    if GDir <> '' then
      GDir := IncludeTrailingPathDelimiter(GDir)
    else
    begin
      GDir := ExtractFilePath(ExePath);
      if not CanWrite(GDir) then
        {$IFDEF WINDOWS}
        GDir := IncludeTrailingPathDelimiter(Env('APPDATA')) + 'tinsoftware\tVKey\';
        {$ELSE}
        GDir := IncludeTrailingPathDelimiter(Env('HOME')) + '.config/tinsoftware/tVKey/';
        {$ENDIF}
    end;
    ForceDirectories(GDir);
  end;
  Result := GDir;
end;

function DefaultConf: TConf;
begin
  Result := Default(TConf);
  Result.Enabled := True;
  Result.SpellCheck := True;
  Result.Restore := True;
  Result.FreeMarking := True;
  Result.MacroOn := True;
  Result.Macros := 'vn = Việt Nam' + LineEnding;  {noi18n}
  Result.Suggest := True;
  Result.SheetTab := True;
  Result.FixAuto := True;
  Result.Lang := 'auto';
  Result.Zoom := 110;
end;

function Clamp(V, Hi: Integer): Integer;
begin
  Result := V;
  if (V < 0) or (V > Hi) then
    Result := 0;
end;

function LoadConf: TConf;
var
  f: TStringStream;
  fs: TFileStream;
  d: TJSONData;
  o: TJSONObject;
begin
  Result := DefaultConf;
  if not FileExists(DataDir + 'tvkey.json') then
    Exit;
  d := nil;
  try
    f := TStringStream.Create('');
    try
      fs := TFileStream.Create(DataDir + 'tvkey.json', fmOpenRead or fmShareDenyNone);
      try
        f.CopyFrom(fs, 0);
      finally
        fs.Free;
      end;
      d := GetJSON(f.DataString, True);
    finally
      f.Free;
    end;
    if not (d is TJSONObject) then
      Exit;
    o := TJSONObject(d);
    with Result do
    begin
      Enabled := o.Get('enabled', Enabled);
      Method := Clamp(o.Get('method', Method), 3);
      ModernTone := o.Get('modernTone', ModernTone);
      SpellCheck := o.Get('spellCheck', SpellCheck);
      Restore := o.Get('restoreInvalid', Restore);
      FreeMarking := o.Get('freeMarking', FreeMarking);
      MacroOn := o.Get('macrosOn', MacroOn);
      Macros := o.Get('macros', Macros);
      Suggest := o.Get('suggest', Suggest);
      SheetTab := o.Get('sheetTab', SheetTab);
      FixAuto := o.Get('fixAutocomplete', FixAuto);
      PerApp := o.Get('perApp', PerApp);
      Exclude := o.Get('exclude', Exclude);
      HotToggle := Clamp(o.Get('hotToggle', HotToggle), 2);
      HotRescue := Clamp(o.Get('hotRescue', HotRescue), 2);
      Lang := o.Get('lang', Lang);
      Zoom := o.Get('zoom', Zoom);
    end;
  except
    // tệp hỏng: dùng mặc định, giữ tệp cũ để còn cứu gõ tắt
    RenameFile(DataDir + 'tvkey.json', DataDir + 'tvkey.hong-' + FormatDateTime('yyyymmdd-hhnnss', Now) + '.json');
    Result := DefaultConf;
  end;
  d.Free;
  if (Result.Zoom < 90) or (Result.Zoom > 175) then
    Result.Zoom := 110;
end;

function SaveConf(const C: TConf): Boolean;
var
  o: TJSONObject;
  s: string;
  f: TFileStream;
  tmp, dst: string;
begin
  Result := False;
  o := TJSONObject.Create;
  try
    o.Add('enabled', C.Enabled);
    o.Add('method', C.Method);
    o.Add('modernTone', C.ModernTone);
    o.Add('spellCheck', C.SpellCheck);
    o.Add('restoreInvalid', C.Restore);
    o.Add('freeMarking', C.FreeMarking);
    o.Add('macrosOn', C.MacroOn);
    o.Add('macros', C.Macros);
    o.Add('suggest', C.Suggest);
    o.Add('sheetTab', C.SheetTab);
    o.Add('fixAutocomplete', C.FixAuto);
    o.Add('perApp', C.PerApp);
    o.Add('exclude', C.Exclude);
    o.Add('hotToggle', C.HotToggle);
    o.Add('hotRescue', C.HotRescue);
    o.Add('lang', C.Lang);
    o.Add('zoom', C.Zoom);
    s := o.FormatJSON;
  finally
    o.Free;
  end;
  dst := DataDir + 'tvkey.json';
  tmp := dst + '.tmp';
  try
    f := TFileStream.Create(tmp, fmCreate);
    try
      f.WriteBuffer(s[1], Length(s));
    finally
      f.Free;
    end;
    {$IFDEF WINDOWS}
    Result := MoveFileExW(PWideChar(UTF8Decode(tmp)), PWideChar(UTF8Decode(dst)), MOVEFILE_REPLACE_EXISTING);
    {$ELSE}
    Result := RenameFile(tmp, dst);
    {$ENDIF}
  except
    Result := False;
  end;
end;

{$IFDEF WINDOWS}
const
  RUN_KEY = 'Software\Microsoft\Windows\CurrentVersion\Run';

function AutoStart: Boolean;
var
  r: TRegistry;
begin
  r := TRegistry.Create(KEY_READ);
  try
    Result := r.OpenKeyReadOnly(RUN_KEY) and r.ValueExists('tVKey');
  finally
    r.Free;
  end;
end;

procedure SetAutoStart(On_: Boolean);
var
  r: TRegistry;
begin
  r := TRegistry.Create;
  try
    if r.OpenKey(RUN_KEY, True) then
      if On_ then
        r.WriteString('tVKey', '"' + ExePath + '" --tray')
      else if r.ValueExists('tVKey') then
        r.DeleteValue('tVKey');
  finally
    r.Free;
  end;
end;
{$ELSE}
function AutoStart: Boolean;
begin
  Result := False;
end;

procedure SetAutoStart(On_: Boolean);
begin
end;
{$ENDIF}

end.
