{ tVKey – tiện ích giao diện: màu thương hiệu, co giãn theo DPI, phông nhúng (Chakra Petch + Exo 2),
  biểu tượng Lucide (PNG nhúng), nút / thanh đầu / thanh dung lượng vẽ theo nhận diện tinsoftware. }
unit tvk_ui;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Controls, Graphics, ExtCtrls, ImgList, Forms, Menus, LCLType, LCLIntf, Types, LazUTF8;

type
  TBtnKind = (bkPrimary, bkLight, bkDark, bkGhost, bkWarn, bkOk, bkErr);

  { TTvkButton }

  TTvkButton = class(TCustomControl)
  private
    FKind: TBtnKind;
    FIcon: string;
    FHover, FDown: Boolean;
    FUpper: Boolean;
    FIconOnly: Boolean;
    procedure SetKind(AValue: TBtnKind);
    procedure SetIcon(const AValue: string);
  protected
    procedure Paint; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure TextChanged; override;
    procedure EnabledChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure FitWidth;
    property Kind: TBtnKind read FKind write SetKind;
    property Icon: string read FIcon write SetIcon;
    property Upper: Boolean read FUpper write FUpper;
    property IconOnly: Boolean read FIconOnly write FIconOnly;
    property Caption;
    property OnClick;
    property Hint;
    property ShowHint;
  end;

  { TTvkHeader – thanh đầu nền tối: logo + "tVKey" (t vàng, phần còn lại xanh) }

  TTvkHeader = class(TCustomControl)
  private
    FSub: string;
    FLogoW: Integer;           // bề rộng vùng logo + tên + câu giới thiệu (tính lúc vẽ)
    FOnLogoClick: TNotifyEvent;
  protected
    procedure Paint; override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    property SubTitle: string read FSub write FSub;
    { tGKIT mục 5 (Chuẩn tKit 12/2026): bấm logo / tên app (góc trái) = mở Giới thiệu }
    property OnLogoClick: TNotifyEvent read FOnLogoClick write FOnLogoClick;
    property LogoWidth: Integer read FLogoW;
    property Hint;
    property ShowHint;
  end;

function S(V: Integer): Integer;
function FS(Pt: Integer): Integer;
function HexToColor(const Hex: string): TColor;
function IconRes(const Name: string; C: Char; Px: Integer): string;
function LoadIcon(const Name: string; C: Char; Px: Integer): TPortableNetworkGraphic;
procedure DrawIcon(Cv: TCanvas; const Name: string; C: Char; X, Y, Px: Integer);
function AddIconToList(IL: TCustomImageList; const Name: string; C: Char): Integer;
function MakeImageList(AOwner: TComponent; Px: Integer): TImageList;
procedure RegisterBrandFonts;
{ nút / tiêu đề hộp thoại của LCL (Yes/No/OK, Information…) theo ngôn ngữ app – gọi sau I18nInit }
procedure TranslateLclStrings;
function BrandFontsOk: Boolean;
function UIFontBody: string;
function UIFontHead: string;
{ phông ký hiệu của hệ điều hành (✓ ● ⚠ mũi tên…) – Exo 2 / Chakra Petch không có, vẽ thành ô vuông (tGKIT mục 4) }
function SymFont: string;
{ chữ sắp vẽ bằng phông thương hiệu: đổi mũi tên → ← ↔ sang › ‹ – (phông có) để không thành ô vuông }
function SafeSym(const T: string): string;

const
  UI_ZOOMS: array[0..6] of Integer = (90, 100, 110, 120, 135, 150, 175);
  UI_ZOOM_DEFAULT = 110;

var
  UiZoom: Integer = UI_ZOOM_DEFAULT;   // cỡ chữ & giao diện (%) – đặt trước khi dựng cửa sổ
  ClrNavy, ClrNavy2, ClrInk, ClrText, ClrMuted, ClrLine, ClrSoft, ClrPrimary, ClrWarn, ClrDanger, ClrOk,
  ClrTDark, ClrBlue, ClrBg, ClrAccentFile, ClrMy: TColor;

implementation

uses
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  Math, StrUtils, tvk_brand, tvk_assets, tvk_i18n;

function LclStr(Name, Value: AnsiString; Hash: LongInt; Arg: Pointer): AnsiString;
var
  k: string;
begin
  k := LowerCase(Name);
  if Pos('.', k) > 0 then
    k := Copy(k, Pos('.', k) + 1, MaxInt);
  case k of
    'rsmbyes': Result := _('&Có');
    'rsmbno': Result := _('&Không');
    'rsmbok': Result := _('&OK');
    'rsmbcancel': Result := _('Hủy');
    'rsmbabort': Result := _('Dừng');
    'rsmbretry': Result := _('Thử lại');
    'rsmbignore': Result := _('&Bỏ qua');
    'rsmball': Result := _('Tất cả');
    'rsmbnotoall': Result := _('Không với tất cả');
    'rsmbyestoall': Result := _('Có với tất cả');
    'rsmbhelp': Result := _('Trợ giúp');
    'rsmbclose': Result := _('Đóng');
    'rsmtwarning': Result := _('Cảnh báo');
    'rsmterror': Result := _('Lỗi');
    'rsmtinformation': Result := _('Thông tin');
    'rsmtconfirmation': Result := _('Xác nhận');
  else
    Result := Value;
  end;
end;

procedure TranslateLclStrings;
begin
  SetUnitResourceStrings('lclstrconsts', @LclStr, nil);
end;

var
  GFontsOk: Boolean = False;
  GIconCache: TStringList = nil;

function S(V: Integer): Integer;
begin
  Result := MulDiv(V, Screen.PixelsPerInch * UiZoom, 9600);
end;

function FS(Pt: Integer): Integer;
begin
  Result := Max(6, Round((Pt + 1) * UiZoom / 100));   // +1: chữ mặc định to hơn một cỡ
end;

function HexToColor(const Hex: string): TColor;
var
  h: string;
  v: LongInt;
begin
  h := Hex;
  if (h <> '') and (h[1] = '#') then
    Delete(h, 1, 1);
  v := StrToIntDef('$' + h, 0);
  Result := RGBToColor((v shr 16) and $FF, (v shr 8) and $FF, v and $FF);
end;

function BestSize(Px: Integer): Integer;
const
  Sizes: array[0..4] of Integer = (16, 20, 24, 32, 40);
var
  i: Integer;
begin
  for i := 0 to High(Sizes) do
    if Sizes[i] >= Px then
      Exit(Sizes[i]);
  Result := 40;
end;

function IconRes(const Name: string; C: Char; Px: Integer): string;
begin
  Result := 'I_' + UpperCase(StringReplace(Name, '-', '_', [rfReplaceAll])) + '_' + UpCase(C) + '_' +
    IntToStr(BestSize(Px));
end;

function LoadIcon(const Name: string; C: Char; Px: Integer): TPortableNetworkGraphic;
var
  key: string;
  i: Integer;
  rs: TStream;
begin
  Result := nil;
  key := IconRes(Name, C, Px);
  if GIconCache = nil then
  begin
    GIconCache := TStringList.Create;
    GIconCache.Sorted := True;
    GIconCache.OwnsObjects := True;
  end;
  i := GIconCache.IndexOf(key);
  if i >= 0 then
    Exit(TPortableNetworkGraphic(GIconCache.Objects[i]));
  rs := ResStream(key);
  if rs = nil then
    Exit;
  try
    Result := TPortableNetworkGraphic.Create;
    try
      Result.LoadFromStream(rs);
    except
      FreeAndNil(Result);
    end;
  finally
    rs.Free;
  end;
  if Result <> nil then
    GIconCache.AddObject(key, Result);
end;

procedure DrawIcon(Cv: TCanvas; const Name: string; C: Char; X, Y, Px: Integer);
var
  png: TPortableNetworkGraphic;
begin
  png := LoadIcon(Name, C, Px);
  if png = nil then
    Exit;
  if png.Width = Px then
    Cv.Draw(X, Y, png)
  else
    Cv.StretchDraw(Types.Rect(X, Y, X + Px, Y + Px), png);
end;

function AddIconToList(IL: TCustomImageList; const Name: string; C: Char): Integer;
var
  png: TPortableNetworkGraphic;
  bmp: Graphics.TBitmap;
begin
  Result := -1;
  png := LoadIcon(Name, C, IL.Width);
  if png = nil then
    Exit;
  if png.Width = IL.Width then
    Result := IL.Add(png, nil)
  else
  begin
    bmp := Graphics.TBitmap.Create;
    try
      bmp.PixelFormat := pf32bit;
      bmp.SetSize(IL.Width, IL.Height);
      bmp.Transparent := True;
      bmp.Canvas.Brush.Color := clFuchsia;
      bmp.Canvas.FillRect(0, 0, IL.Width, IL.Height);
      bmp.Canvas.StretchDraw(Types.Rect(0, 0, IL.Width, IL.Height), png);
      Result := IL.AddMasked(bmp, clFuchsia);
    finally
      bmp.Free;
    end;
  end;
end;

function MakeImageList(AOwner: TComponent; Px: Integer): TImageList;
begin
  Result := TImageList.Create(AOwner);
  Result.Width := BestSize(Px);
  Result.Height := BestSize(Px);
end;

procedure RegisterBrandFonts;
{$IFDEF WINDOWS}
type
  TAddFontMemResourceEx = function(pbFont: Pointer; cbFont: DWORD; pdv: Pointer; pcFonts: PDWORD): THandle; stdcall;
const
  Names: array[0..3] of string = (ResFontBody, ResFontBodyBold, ResFontHead, ResFontHeadBold);
var
  i: Integer;
  hr: HRSRC;
  hg: HGLOBAL;
  p: Pointer;
  sz, cnt: DWORD;
  f: TAddFontMemResourceEx;
  ok: Integer;
begin
  Pointer(f) := GetProcAddress(GetModuleHandle('gdi32.dll'), 'AddFontMemResourceEx');
  if f = nil then
    Exit;
  ok := 0;
  for i := 0 to High(Names) do
  begin
    hr := FindResource(HInstance, PChar(Names[i]), PChar(10));
    if hr = 0 then
      Continue;
    hg := LoadResource(HInstance, hr);
    p := LockResource(hg);
    sz := SizeofResource(HInstance, hr);
    cnt := 0;
    if (p <> nil) and (f(p, sz, nil, @cnt) <> 0) and (cnt > 0) then
      Inc(ok);
  end;
  GFontsOk := ok = Length(Names);
end;
{$ELSE}
begin
  GFontsOk := (Screen.Fonts.IndexOf(FontBody) >= 0) and (Screen.Fonts.IndexOf(FontHead) >= 0);
end;
{$ENDIF}

function BrandFontsOk: Boolean;
begin
  Result := GFontsOk;
end;

function UIFontBody: string;
begin
  if GFontsOk then
    {$IFDEF LCLGTK2}
    Result := FontBody + ',' // Pango đọc "Exo 2" thành phông "Exo" cỡ 2 – thêm dấu phẩy để giữ nguyên tên
    {$ELSE}
    Result := FontBody
    {$ENDIF}
  else
    Result := 'default';
end;

function SafeSym(const T: string): string;
begin
  Result := T;
  if Pos(#$E2#$86, Result) = 0 then  {noi18n}
    Exit;
  Result := StringReplace(Result, '→', '›', [rfReplaceAll]);
  Result := StringReplace(Result, '←', '‹', [rfReplaceAll]);
  Result := StringReplace(Result, '↔', '–', [rfReplaceAll]);
end;

function SymFont: string;
begin
  {$IFDEF WINDOWS}
  Result := 'Segoe UI Symbol';
  {$ELSE}
  Result := 'DejaVu Sans';
  {$ENDIF}
end;

function UIFontHead: string;
begin
  if GFontsOk then
    Result := FontHead
  else
    Result := 'default';
end;

{ TTvkButton }

constructor TTvkButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csClickEvents, csCaptureMouse] - [csDoubleClicks];
  FKind := bkLight;
  Height := S(34);
  Width := S(100);
  TabStop := False;
  Cursor := crHandPoint;
  DoubleBuffered := True;
end;

procedure TTvkButton.SetKind(AValue: TBtnKind);
begin
  FKind := AValue;
  Invalidate;
end;

procedure TTvkButton.SetIcon(const AValue: string);
begin
  FIcon := AValue;
  Invalidate;
end;

procedure TTvkButton.TextChanged;
begin
  inherited TextChanged;
  Invalidate;
end;

procedure TTvkButton.EnabledChanged;
begin
  inherited EnabledChanged;
  Invalidate;
end;

procedure TTvkButton.MouseEnter;
begin
  inherited MouseEnter;
  FHover := True;
  Invalidate;
end;

procedure TTvkButton.MouseLeave;
begin
  inherited MouseLeave;
  FHover := False;
  FDown := False;
  Invalidate;
end;

procedure TTvkButton.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    FDown := True;
    Invalidate;
  end;
end;

procedure TTvkButton.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FDown := False;
  Invalidate;
  inherited MouseUp(Button, Shift, X, Y);
end;

{ viết HOA có dấu tiếng Việt: UTF8UpperCase chưa đổi khối U+1EA0–U+1EF9 (ạ ả ấ … ỹ – chữ thường là mã lẻ) }
function VnUpper(const S: string): string;
var
  u: UnicodeString;
  i: Integer;
begin
  u := UTF8Decode(UTF8UpperCase(S));
  for i := 1 to Length(u) do
    if (Ord(u[i]) >= $1EA1) and (Ord(u[i]) <= $1EF9) and Odd(Ord(u[i])) then
      u[i] := WideChar(Ord(u[i]) - 1);
  Result := UTF8Encode(u);
end;

function BtnText(B: TTvkButton): string;
begin
  if B.Upper then
    Result := VnUpper(B.Caption)
  else
    Result := B.Caption;
end;

procedure SetBtnFont(B: TTvkButton; Cv: TCanvas);
begin
  if B.Kind = bkPrimary then
  begin
    Cv.Font.Name := UIFontHead;
    Cv.Font.Style := [fsBold];
  end
  else
  begin
    Cv.Font.Name := UIFontBody;
    Cv.Font.Style := [];
    if B.Kind in [bkWarn, bkOk, bkErr, bkGhost] then
      Cv.Font.Style := [fsBold];
  end;
  Cv.Font.Size := FS(9);
end;

procedure TTvkButton.FitWidth;
var
  w, ip: Integer;
begin
  Canvas.Font.Assign(Font);
  SetBtnFont(Self, Canvas);
  ip := S(18);
  if FIconOnly then
    Width := Height
  else
  begin
    w := Canvas.TextWidth(BtnText(Self)) + S(28);
    if FIcon <> '' then
      w := w + ip + S(8);
    Width := w;
  end;
end;

procedure TTvkButton.Paint;
var
  bg, fg, br: TColor;
  ic: Char;
  r: TRect;
  txt: string;
  ip, tw, x, y: Integer;
begin
  r := ClientRect;
  case FKind of
    bkPrimary: begin bg := ClrPrimary; fg := clWhite; br := bg; ic := 'W'; end;
    bkDark: begin bg := ClrNavy2; fg := clWhite; br := HexToColor('#334155'); ic := 'W'; end;
    bkGhost: begin bg := ClrNavy2; fg := HexToColor('#E2E8F0'); br := HexToColor('#475569'); ic := 'W'; end;
    bkWarn: begin bg := HexToColor('#B45309'); fg := clWhite; br := bg; ic := 'W'; end;
    bkOk: begin bg := HexToColor('#166534'); fg := clWhite; br := bg; ic := 'W'; end;
    bkErr: begin bg := HexToColor('#B91C1C'); fg := clWhite; br := bg; ic := 'W'; end;
  else
    begin bg := clWhite; fg := ClrText; br := HexToColor('#CBD5E1'); ic := 'D'; end;
  end;
  if not Enabled then
  begin
    if FKind = bkLight then
    begin
      bg := ClrSoft;
      fg := HexToColor('#94A3B8');
    end
    else
    begin
      bg := HexToColor('#94A3B8');
      br := bg;
    end;
  end
  else if FDown then
  begin
    if FKind = bkLight then bg := HexToColor('#E2E8F0')
    else bg := HexToColor('#1E3A8A');
  end
  else if FHover then
  begin
    case FKind of
      bkPrimary: bg := HexToColor('#1D4ED8');
      bkLight: begin bg := HexToColor('#F1F5F9'); br := HexToColor('#94A3B8'); end;
      bkDark, bkGhost: bg := HexToColor('#334155');
      bkWarn: bg := HexToColor('#92400E');
      bkOk: bg := HexToColor('#14532D');
      bkErr: bg := HexToColor('#991B1B');
    end;
  end;
  // nền cha (bo góc)
  Canvas.Brush.Color := Parent.Color;
  if Parent is TTvkHeader then
    Canvas.Brush.Color := ClrNavy;
  Canvas.FillRect(r);
  Canvas.Brush.Color := bg;
  Canvas.Pen.Color := br;
  Canvas.RoundRect(r.Left, r.Top, r.Right, r.Bottom, S(8), S(8));
  // chữ + biểu tượng
  Canvas.Font.Assign(Font);
  SetBtnFont(Self, Canvas);
  Canvas.Font.Color := fg;
  Canvas.Brush.Style := bsClear;
  ip := S(18);
  if FIconOnly then
  begin
    DrawIcon(Canvas, FIcon, ic, (Width - ip) div 2, (Height - ip) div 2, ip);
  end
  else
  begin
    txt := BtnText(Self);
    tw := Canvas.TextWidth(txt);
    if FIcon <> '' then
      x := (Width - (tw + ip + S(8))) div 2
    else
      x := (Width - tw) div 2;
    if FIcon <> '' then
    begin
      DrawIcon(Canvas, FIcon, ic, x, (Height - ip) div 2, ip);
      x := x + ip + S(8);
    end;
    y := (Height - Canvas.TextHeight('Ag')) div 2;
    Canvas.TextOut(x, y, txt);
  end;
  Canvas.Brush.Style := bsSolid;
  if Focused then
  begin
    Canvas.Pen.Color := HexToColor('#93C5FD');
    Canvas.Brush.Style := bsClear;
    Canvas.RoundRect(r.Left + 1, r.Top + 1, r.Right - 1, r.Bottom - 1, S(8), S(8));
    Canvas.Brush.Style := bsSolid;
  end;
end;

{ TTvkHeader }

constructor TTvkHeader.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls];
  Color := ClrNavy;
  Height := S(60);
  DoubleBuffered := True;
  FSub := _(AppTagline);
end;

procedure TTvkHeader.Paint;
var
  png: TPortableNetworkGraphic;
  rs: TStream;
  x, lg, ty: Integer;
begin
  Canvas.Brush.Color := ClrNavy;
  Canvas.FillRect(ClientRect);
  lg := S(40);
  x := S(14);
  rs := ResStream(ResLogo64);
  if rs <> nil then
  try
    png := TPortableNetworkGraphic.Create;
    try
      png.LoadFromStream(rs);
      Canvas.StretchDraw(Types.Rect(x, (Height - lg) div 2, x + lg, (Height - lg) div 2 + lg), png);
    finally
      png.Free;
    end;
  finally
    rs.Free;
  end;
  x := x + lg + S(12);
  Canvas.Brush.Style := bsClear;
  Canvas.Font.Name := UIFontHead;
  Canvas.Font.Style := [fsBold];
  Canvas.Font.Size := FS(15);
  ty := S(8);
  Canvas.Font.Color := ClrTDark;
  Canvas.TextOut(x, ty, 't');
  x := x + Canvas.TextWidth('t');
  Canvas.Font.Color := ClrBlue;
  Canvas.TextOut(x, ty, AppNameRest);
  FLogoW := x + Canvas.TextWidth(AppNameRest) + S(8);
  Canvas.Font.Name := UIFontBody;
  Canvas.Font.Style := [];
  Canvas.Font.Size := FS(8);
  Canvas.Font.Color := HexToColor('#94A3B8');
  Canvas.TextOut(S(66), ty + S(27), FSub);
  FLogoW := Max(FLogoW, S(66) + Canvas.TextWidth(FSub) + S(8));
  Canvas.Brush.Style := bsSolid;
end;

procedure TTvkHeader.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if Assigned(FOnLogoClick) and (X < FLogoW) then
    Cursor := crHandPoint
  else
    Cursor := crDefault;
end;

procedure TTvkHeader.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if (Button = mbLeft) and Assigned(FOnLogoClick) and (X < FLogoW) then
    FOnLogoClick(Self);
end;

initialization
  ClrNavy := HexToColor(HexNavy);
  ClrNavy2 := HexToColor(HexNavy2);
  ClrInk := HexToColor(HexInk);
  ClrText := HexToColor(HexText);
  ClrMuted := HexToColor(HexMuted);
  ClrLine := HexToColor(HexLine);
  ClrSoft := HexToColor(HexSoft);
  ClrPrimary := HexToColor(HexPrimary);
  ClrWarn := HexToColor(HexWarn);
  ClrDanger := HexToColor(HexDanger);
  ClrOk := HexToColor(HexOk);
  ClrTDark := HexToColor(HexTDark);
  ClrBlue := HexToColor(HexBlue);
  ClrBg := HexToColor('#F8FAFC');
  ClrAccentFile := HexToColor('#64748B');
  ClrMy := HexToColor(HexMy);   // dữ liệu cá nhân – xanh lá

finalization
  GIconCache.Free;
end.
