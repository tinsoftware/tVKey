{ tVKey – tài nguyên nhúng trong exe (phông, logo, biểu tượng Lucide) – không phụ thuộc LCL.
  Sinh file tài nguyên: scripts/build-assets.sh → assets/tvk_assets.res }
unit tvk_assets;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

const
  ResFontBody     = 'FONT_EXO2_R';
  ResFontBodyBold = 'FONT_EXO2_B';
  ResFontHead     = 'FONT_CHAKRA_SB';
  ResFontHeadBold = 'FONT_CHAKRA_B';
  ResLogo64       = 'TVK_LOGO_64';   // chưa có trong .res tạm (chép từ tVideoAuto) → thanh đầu chỉ hiện tên app
  ResLogo256      = 'TVK_LOGO_256';

function ResExists(const Name: string): Boolean;
function ResStream(const Name: string): TStream;
{ Giải nén tài nguyên ra thư mục tạm (dùng cho PDF); trả về đường dẫn file, '' nếu không có }
function AssetFile(const Name, FileName: string): string;
function AssetDir: string;

implementation

uses
  StrUtils, tvk_brand;

function ResExists(const Name: string): Boolean;
begin
  Result := FindResource(HInstance, PChar(Name), PChar(10 {RT_RCDATA})) <> 0;
end;

function ResStream(const Name: string): TStream;
begin
  if ResExists(Name) then
    Result := TResourceStream.Create(HInstance, Name, PChar(10))
  else
    Result := nil;
end;

function AssetDir: string;
begin
  Result := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'tVKey-' + AppVersion + PathDelim;
  ForceDirectories(Result);
end;

function AssetFile(const Name, FileName: string): string;
var
  rs: TStream;
  fs: TFileStream;
  sr: TSearchRec;
begin
  Result := AssetDir + FileName;
  rs := ResStream(Name);
  if rs = nil then
    Exit(IfThen(FileExists(Result), Result, ''));
  try
    // đã giải nén đủ từ lần trước → dùng lại
    if FindFirst(Result, faAnyFile, sr) = 0 then
    begin
      FindClose(sr);
      if sr.Size = rs.Size then
        Exit;
    end;
    fs := TFileStream.Create(Result, fmCreate);
    try
      fs.CopyFrom(rs, 0);
    finally
      fs.Free;
    end;
  finally
    rs.Free;
  end;
end;

end.
