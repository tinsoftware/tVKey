{ tVKey – cửa sổ gợi ý nhỏ cạnh con trỏ. Không bao giờ nhận tiêu điểm: người dùng vẫn đang gõ ở ứng dụng khác. }
unit tvk_hint;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Types, LCLType, tvk_core;

type
  THintForm = class(TForm)
  private
    FHints: THints;
    FRects: array of TRect;
    FHover, FW, FH: Integer;
    FShown: Boolean;
    procedure Layout(out W, H: Integer);
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure ShowHints(const H: THints);
    procedure HideHints;
  end;

implementation

uses
  {$IFDEF WINDOWS}Windows, ActiveX,{$ENDIF} Math, tvk_ui, tvk_hook, tvk_i18n;

{$IFDEF WINDOWS}
type
  TGuiInfo = record
    cbSize, flags: DWORD;
    hwndActive, hwndFocus, hwndCapture, hwndMenuOwner, hwndMoveSize, hwndCaret: HWND;
    rcCaret: TRect;
  end;

  IAccessibleLite = interface(IDispatch)
    ['{618736E0-3C3D-11CF-810C-00AA00389B71}']
    function get_accParent(out d: IDispatch): HRESULT; stdcall;
    function get_accChildCount(out n: LongInt): HRESULT; stdcall;
    function get_accChild(v: OleVariant; out d: IDispatch): HRESULT; stdcall;
    function get_accName(v: OleVariant; out s: WideString): HRESULT; stdcall;
    function get_accValue(v: OleVariant; out s: WideString): HRESULT; stdcall;
    function get_accDescription(v: OleVariant; out s: WideString): HRESULT; stdcall;
    function get_accRole(v: OleVariant; out r: OleVariant): HRESULT; stdcall;
    function get_accState(v: OleVariant; out r: OleVariant): HRESULT; stdcall;
    function get_accHelp(v: OleVariant; out s: WideString): HRESULT; stdcall;
    function get_accHelpTopic(out s: WideString; v: OleVariant; out n: LongInt): HRESULT; stdcall;
    function get_accKeyboardShortcut(v: OleVariant; out s: WideString): HRESULT; stdcall;
    function get_accFocus(out r: OleVariant): HRESULT; stdcall;
    function get_accSelection(out r: OleVariant): HRESULT; stdcall;
    function get_accDefaultAction(v: OleVariant; out s: WideString): HRESULT; stdcall;
    function accSelect(f: LongInt; v: OleVariant): HRESULT; stdcall;
    function accLocation(out x, y, w, h: LongInt; v: OleVariant): HRESULT; stdcall;
  end;

function GetGuiInfo(tid: DWORD; var gi: TGuiInfo): BOOL; stdcall; external 'user32.dll' name 'GetGUIThreadInfo';
function AccFromWindow(h: HWND; id: DWORD; const iid: TGUID; out p): HRESULT; stdcall;
  external 'oleacc.dll' name 'AccessibleObjectFromWindow';

{ chỗ con trỏ trên màn hình; không biết thì mép dưới cửa sổ đang gõ }
function CaretRect: TRect;
var
  gi: TGuiInfo;
  fg: HWND;
  a: IAccessibleLite;
  x, y, w, h: LongInt;
  v: OleVariant;
  p: Windows.TPoint;
  r: Windows.TRect;
begin
  fg := GetForegroundWindow;
  gi := Default(TGuiInfo);
  gi.cbSize := SizeOf(gi);
  GetGuiInfo(GetWindowThreadProcessId(fg, nil), gi);
  if (gi.hwndCaret <> 0) and (gi.rcCaret.Bottom > gi.rcCaret.Top) then
  begin
    p.x := gi.rcCaret.Left;
    p.y := gi.rcCaret.Top;
    Windows.ClientToScreen(gi.hwndCaret, p);
    Exit(Types.Bounds(p.x, p.y, 1, gi.rcCaret.Bottom - gi.rcCaret.Top));
  end;
  if gi.hwndFocus = 0 then
    gi.hwndFocus := fg;
  a := nil;
  if (AccFromWindow(gi.hwndFocus, DWORD(-8) {OBJID_CARET}, IAccessibleLite, a) = S_OK) and (a <> nil) then
  begin
    v := 0;
    x := 0; y := 0; w := 0; h := 0;
    if (a.accLocation(x, y, w, h, v) = S_OK) and (h > 0) then
      Exit(Types.Bounds(x, y, Max(w, 1), h));
  end;
  GetWindowRect(fg, r);
  Result := Types.Bounds(r.Left + (r.Right - r.Left) div 3, r.Bottom - S(110), 1, 1);
end;
{$ELSE}
function CaretRect: TRect;
begin
  Result := Bounds(100, 100, 1, 16);
end;
{$ENDIF}

constructor THintForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  BorderStyle := bsNone;
  FormStyle := fsSystemStayOnTop;
  ShowInTaskBar := stNever;
  Color := clWhite;
  FHover := -1;
  Cursor := crHandPoint;
end;

procedure THintForm.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  {$IFDEF WINDOWS}
  Params.ExStyle := Params.ExStyle or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW or WS_EX_TOPMOST;
  {$ENDIF}
end;

procedure THintForm.Layout(out W, H: Integer);
var
  i, rh: Integer;
begin
  W := 0;
  H := S(4);
  SetLength(FRects, Length(FHints));
  for i := 0 to High(FHints) do
  begin
    rh := S(30);
    Canvas.Font.Name := UIFontBody;
    Canvas.Font.Style := [fsBold];
    Canvas.Font.Size := FS(9);
    W := Max(W, Canvas.TextWidth(FHints[i].Ins) + S(28));
    if i = 0 then
      W := Max(W, Canvas.TextWidth(FHints[i].Ins) + S(74));
    if FHints[i].Note <> '' then
    begin
      Canvas.Font.Style := [];
      Canvas.Font.Size := FS(8);
      W := Max(W, Canvas.TextWidth(FHints[i].Note) + S(28));
      Inc(rh, S(18));
    end;
    FRects[i] := Types.Rect(S(4), H, 0, H + rh);
    Inc(H, rh);
  end;
  Inc(H, S(4));
  for i := 0 to High(FRects) do
    FRects[i].Right := W - S(4);
end;

procedure THintForm.ShowHints(const H: THints);
var
  w, ht, x, y: Integer;
  c, wa: TRect;
begin
  FHints := H;
  if Length(H) = 0 then
  begin
    HideHints;
    Exit;
  end;
  HandleNeeded;
  Layout(w, ht);
  FW := w;                       // LCL chưa biết cỡ mới khi cửa sổ được đổi thẳng qua Windows
  FH := ht;
  c := CaretRect;
  wa := Screen.MonitorFromPoint(c.TopLeft).WorkareaRect;
  x := EnsureRange(c.Left, wa.Left, Max(wa.Left, wa.Right - w));
  y := c.Bottom + S(6);
  if y + ht > wa.Bottom then
    y := c.Top - ht - S(6);
  {$IFDEF WINDOWS}
  HookSetHintWindow(Handle);
  SetWindowPos(Handle, HWND_TOPMOST, x, y, w, ht, SWP_NOACTIVATE or SWP_SHOWWINDOW);
  InvalidateRect(Handle, nil, False);
  {$ELSE}
  SetBounds(x, y, w, ht);
  Visible := True;
  Invalidate;
  {$ENDIF}
  FShown := True;
end;

procedure THintForm.HideHints;
begin
  if not FShown then
    Exit;
  FShown := False;
  FHover := -1;
  {$IFDEF WINDOWS}
  ShowWindow(Handle, SW_HIDE);
  {$ELSE}
  Visible := False;
  {$ENDIF}
end;

procedure THintForm.Paint;
var
  i, y, w: Integer;
  r: TRect;
begin
  r := Types.Rect(0, 0, FW, FH);
  Canvas.Brush.Color := clWhite;
  Canvas.Pen.Color := HexToColor('#94A3B8');
  Canvas.Rectangle(r);
  for i := 0 to High(FRects) do
  begin
    r := FRects[i];
    if (i = FHover) or ((FHover < 0) and (i = 0)) then
    begin
      Canvas.Brush.Style := bsSolid;
      Canvas.Brush.Color := HexToColor('#DBEAFE');
      Canvas.FillRect(r);
    end;
    Canvas.Brush.Style := bsClear;
    Canvas.Font.Name := UIFontBody;
    Canvas.Font.Style := [fsBold];
    Canvas.Font.Size := FS(9);
    Canvas.Font.Color := ClrInk;
    y := r.Top + S(5);
    Canvas.TextOut(r.Left + S(8), y, FHints[i].Ins);
    if (i = 0) and HookTab then
    begin
      Canvas.Font.Style := [];
      Canvas.Font.Size := FS(8);
      Canvas.Font.Color := ClrPrimary;
      w := Canvas.TextWidth('Tab');
      Canvas.TextOut(r.Right - S(8) - w, y + S(1), 'Tab');
    end;
    if FHints[i].Note <> '' then
    begin
      Canvas.Font.Style := [];
      Canvas.Font.Size := FS(8);
      Canvas.Font.Color := ClrMuted;
      Canvas.TextOut(r.Left + S(8), y + S(20), FHints[i].Note);
    end;
  end;
  Canvas.Brush.Style := bsSolid;
end;

procedure THintForm.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  i, h: Integer;
begin
  h := -1;
  for i := 0 to High(FRects) do
    if PtInRect(FRects[i], Types.Point(X, Y)) then
      h := i;
  if h <> FHover then
  begin
    FHover := h;
    Invalidate;
  end;
end;

procedure THintForm.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
begin
  for i := 0 to High(FRects) do
    if (Button = mbLeft) and PtInRect(FRects[i], Types.Point(X, Y)) then
      HookAccept(i);
end;

end.
