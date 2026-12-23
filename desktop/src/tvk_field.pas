{ tVKey – ô nhập đồng bộ với ô chọn tự vẽ (tvk_combo):
  - TEdit / TMemo "lớp chèn" (interposer): unit nào dùng tvk_field SAU StdCtrls thì TEdit / TMemo tự có khung bo tròn
    (TFieldFrame – control anh em nằm dưới ô), ô thật không viền, thụt vào trong khung. Left/Top/Width/Height của ô
    là phần chữ bên trong – cần tọa độ khung thì dùng OuterRect.
  - TTvkSpin: ô số – [giá trị | − | +], phím ↑↓, cuộn chuột khi đang chọn, giữ nút để tăng / giảm liên tục.
  - TTabBar: hàng thẻ trang tự vẽ (gạch chân xanh, số đếm "(n)" thành nhãn tròn) – đặt trên TPageControl ShowTabs = False. }
unit tvk_field;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Forms, LCLType, LCLIntf, Types;

type
  { khung bo tròn vẽ dưới ô nhập }
  TFieldFrame = class(TCustomControl)
  private
    FField: TWinControl;
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  end;

  { TEdit }

  TEdit = class(StdCtrls.TEdit)
  private
    FFrame: TFieldFrame;
    FOuter: TRect;
    FHasOuter, FInSet: Boolean;
    procedure Reapply;
  protected
    procedure SetParent(NewParent: TWinControl); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure VisibleChanged; override;
    procedure EnabledChanged; override;
    procedure FontChanged(Sender: TObject); override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
    function OuterRect: TRect;
  end;

  { TMemo }

  TMemo = class(StdCtrls.TMemo)
  private
    FFrame: TFieldFrame;
    FOuter: TRect;
    FHasOuter, FInSet: Boolean;
  protected
    procedure SetParent(NewParent: TWinControl); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure VisibleChanged; override;
    procedure EnabledChanged; override;
  public
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
    function OuterRect: TRect;
  end;

  { TTvkSpin }

  TTvkSpin = class(TCustomControl)
  private
    FEdit: StdCtrls.TEdit;
    FValue, FMin, FMax, FInc: Integer;
    FLock: Boolean;
    FPress: Integer;              // -1 nút −, 1 nút +, 0 không
    FHover: Integer;
    FRepeat: TTimer;
    FOnChange: TNotifyEvent;
    function GetValue: Integer;
    procedure SetValue(V: Integer);
    procedure SetMin(V: Integer);
    procedure SetMax(V: Integer);
    procedure ShowValue;
    procedure EditChange(Sender: TObject);
    procedure EditKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EditExit(Sender: TObject);
    procedure EditFocus(Sender: TObject);
    procedure RepeatTick(Sender: TObject);
    function BtnAt(X: Integer): Integer;
    function BtnW: Integer;
    procedure Bump(D: Integer);
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure EnabledChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    property Value: Integer read GetValue write SetValue;
    property MinValue: Integer read FMin write SetMin;
    property MaxValue: Integer read FMax write SetMax;
    property Increment: Integer read FInc write FInc;
    property Edit: StdCtrls.TEdit read FEdit;
  published
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  { TTabBar }

  TTabBar = class(TCustomControl)
  private
    FPages: TPageControl;
    FHover, FLastIdx: Integer;
    FLastCaps: string;
    FRects: array of TRect;
    function Caps: string;
    procedure SplitCap(const C: string; out T, N: string);
    procedure Measure;
    function TabAt(X, Y: Integer): Integer;
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
  public
    { biểu tượng Lucide theo vị trí trang (cần màu M + B trong gen_assets.py) }
    Icons: array of string;
    constructor Create(AOwner: TComponent; APages: TPageControl); reintroduce;
    { gọi định kỳ: vẽ lại khi trang / tiêu đề đổi bằng code }
    procedure Sync;
  end;

  { TCheckBox – ô tích tự vẽ (lớp chèn, thay hẳn StdCtrls.TCheckBox): ô vuông bo góc, nền xanh + dấu ✓ khi chọn }

  TCheckBox = class(TCustomControl)
  private
    FChecked, FHot: Boolean;
    FOnChange: TNotifyEvent;
    procedure SetChecked(V: Boolean);
  protected
    procedure Paint; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure TextChanged; override;
    procedure EnabledChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Toggle;
    property Checked: Boolean read FChecked write SetChecked;
  published
    property Caption;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnClick;
  end;

  { TFieldBox – khung bo tròn bọc một danh sách (TListView / TListBox / TCheckListBox) }

  TFieldBox = class(TCustomControl)
  protected
    procedure Paint; override;
  end;

  { TTableHead – tiêu đề cột tự vẽ cho TListView (ShowColumnHeaders = False): kéo mép cột để đổi độ rộng,
    theo cuộn ngang của bảng }

  TTableHead = class(TCustomControl)
  private
    FLv: TListView;
    FSig: string;
    FTimer: TTimer;
    FDrag, FStartX, FStartW, FHoverEdge: Integer;
    function Sig: string;
    function EdgeAt(X: Integer): Integer;
    procedure Tick(Sender: TObject);
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent; ALv: TListView); reintroduce;
  end;

{ bọc C (đã đặt Parent + Align / tọa độ) trong khung bo tròn; TListView thì thêm tiêu đề cột tự vẽ. Trả về khung. }
function WrapBox(C: TWinControl): TFieldBox;

implementation

uses
  tvk_ui;

function LineH(F: TFont): Integer;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.Canvas.Font := F;
    Result := bmp.Canvas.TextHeight('Ây');  {noi18n}
  finally
    bmp.Free;
  end;
end;

function FieldBg(C: TWinControl): TColor;
begin
  if C.Enabled then
    Result := clWhite
  else
    Result := ClrSoft;
end;

{ ===== TFieldFrame ===== }

procedure TFieldFrame.Paint;
var
  r: TRect;
  act: Boolean;
begin
  r := ClientRect;
  Canvas.Brush.Color := GetColorResolvingParent;
  Canvas.FillRect(r);
  act := (FField <> nil) and FField.Focused;
  if FField <> nil then
    Canvas.Brush.Color := FieldBg(FField)
  else
    Canvas.Brush.Color := clWhite;
  if act then
    Canvas.Pen.Color := ClrPrimary
  else
    Canvas.Pen.Color := ClrLine;
  Canvas.RoundRect(r.Left, r.Top, r.Right, r.Bottom, S(8), S(8));
  if act then
  begin
    Canvas.Brush.Style := bsClear;
    Canvas.RoundRect(r.Left + 1, r.Top + 1, r.Right - 1, r.Bottom - 1, S(7), S(7));
    Canvas.Brush.Style := bsSolid;
  end;
end;

procedure TFieldFrame.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (FField <> nil) and FField.CanFocus then
    FField.SetFocus;
end;

function NewFrame(AField: TWinControl; AParent: TWinControl): TFieldFrame;
begin
  Result := TFieldFrame.Create(AField);
  Result.FField := AField;
  Result.ControlStyle := Result.ControlStyle + [csOpaque];
  Result.Visible := AField.Visible;
  Result.Parent := AParent;
  Result.SendToBack;
end;

{ ===== TEdit ===== }

constructor TEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  AutoSize := False;
  BorderStyle := bsNone;
end;

procedure TEdit.Reapply;
var
  h, ih: Integer;
begin
  if not FHasOuter then
    Exit;
  h := FOuter.Bottom - FOuter.Top;
  ih := Min(h - S(4), LineH(Font) + S(4));
  FInSet := True;
  try
    inherited SetBounds(FOuter.Left + S(9), FOuter.Top + (h - ih) div 2, Max(S(8), FOuter.Right - FOuter.Left - S(18)), ih);
  finally
    FInSet := False;
  end;
  if FFrame <> nil then
    FFrame.BoundsRect := FOuter;
end;

procedure TEdit.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  if FInSet or (FHasOuter and (ALeft = Left) and (ATop = Top) and (AWidth = Width) and (AHeight = Height)) then
  begin
    inherited SetBounds(ALeft, ATop, AWidth, AHeight);   // LCL tự gọi lại với chính tọa độ trong – giữ nguyên
    Exit;
  end;
  FOuter := Bounds(ALeft, ATop, AWidth, AHeight);
  FHasOuter := True;
  Reapply;
end;

function TEdit.OuterRect: TRect;
begin
  if FHasOuter then
    Result := FOuter
  else
    Result := BoundsRect;
end;

procedure TEdit.SetParent(NewParent: TWinControl);
begin
  inherited SetParent(NewParent);
  if NewParent = nil then
  begin
    if FFrame <> nil then
      FFrame.Parent := nil;
    Exit;
  end;
  if FFrame = nil then
    FFrame := NewFrame(Self, NewParent)
  else
  begin
    FFrame.Parent := NewParent;
    FFrame.SendToBack;
  end;
  if FHasOuter then
    FFrame.BoundsRect := FOuter;
end;

procedure TEdit.DoEnter;
begin
  inherited DoEnter;
  if FFrame <> nil then
    FFrame.Invalidate;
end;

procedure TEdit.DoExit;
begin
  inherited DoExit;
  if FFrame <> nil then
    FFrame.Invalidate;
end;

procedure TEdit.VisibleChanged;
begin
  inherited VisibleChanged;
  if FFrame <> nil then
    FFrame.Visible := Visible;
end;

procedure TEdit.EnabledChanged;
begin
  inherited EnabledChanged;
  Color := FieldBg(Self);
  if FFrame <> nil then
    FFrame.Invalidate;
end;

procedure TEdit.FontChanged(Sender: TObject);
begin
  inherited FontChanged(Sender);
  Reapply;
end;

{ ===== TMemo ===== }

procedure TMemo.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  if FInSet or (FHasOuter and (ALeft = Left) and (ATop = Top) and (AWidth = Width) and (AHeight = Height)) then
  begin
    inherited SetBounds(ALeft, ATop, AWidth, AHeight);
    Exit;
  end;
  if BorderStyle <> bsNone then
    BorderStyle := bsNone;
  FOuter := Bounds(ALeft, ATop, AWidth, AHeight);
  FHasOuter := True;
  FInSet := True;
  try
    inherited SetBounds(ALeft + S(8), ATop + S(5), Max(S(8), AWidth - S(12)), Max(S(8), AHeight - S(10)));
  finally
    FInSet := False;
  end;
  if FFrame <> nil then
    FFrame.BoundsRect := FOuter;
end;

function TMemo.OuterRect: TRect;
begin
  if FHasOuter then
    Result := FOuter
  else
    Result := BoundsRect;
end;

procedure TMemo.SetParent(NewParent: TWinControl);
begin
  inherited SetParent(NewParent);
  if NewParent = nil then
  begin
    if FFrame <> nil then
      FFrame.Parent := nil;
    Exit;
  end;
  if FFrame = nil then
    FFrame := NewFrame(Self, NewParent)
  else
  begin
    FFrame.Parent := NewParent;
    FFrame.SendToBack;
  end;
  if FHasOuter then
    FFrame.BoundsRect := FOuter;
end;

procedure TMemo.DoEnter;
begin
  inherited DoEnter;
  if FFrame <> nil then
    FFrame.Invalidate;
end;

procedure TMemo.DoExit;
begin
  inherited DoExit;
  if FFrame <> nil then
    FFrame.Invalidate;
end;

procedure TMemo.VisibleChanged;
begin
  inherited VisibleChanged;
  if FFrame <> nil then
    FFrame.Visible := Visible;
end;

procedure TMemo.EnabledChanged;
begin
  inherited EnabledChanged;
  Color := FieldBg(Self);
  if FFrame <> nil then
    FFrame.Invalidate;
end;

{ ===== TTvkSpin ===== }

constructor TTvkSpin.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  FMin := 0;
  FMax := 100;
  FInc := 1;
  FHover := 0;
  Color := clWhite;
  SetInitialBounds(0, 0, S(110), S(28));
  FEdit := StdCtrls.TEdit.Create(Self);
  FEdit.AutoSize := False;
  FEdit.BorderStyle := bsNone;
  FEdit.ParentFont := True;
  FEdit.Alignment := taLeftJustify;
  FEdit.OnChange := @EditChange;
  FEdit.OnKeyDown := @EditKey;
  FEdit.OnExit := @EditExit;
  FEdit.OnEnter := @EditFocus;
  FEdit.Parent := Self;
  FRepeat := TTimer.Create(Self);
  FRepeat.Enabled := False;
  FRepeat.OnTimer := @RepeatTick;
  ShowValue;
end;

function TTvkSpin.BtnW: Integer;
begin
  Result := S(26);
end;

procedure TTvkSpin.Resize;
var
  ih: Integer;
begin
  inherited Resize;
  if FEdit = nil then
    Exit;
  ih := Min(ClientHeight - S(4), LineH(Font) + S(4));
  FEdit.SetBounds(S(9), (ClientHeight - ih) div 2, Max(S(8), ClientWidth - 2 * BtnW - S(12)), ih);
end;

function TTvkSpin.GetValue: Integer;
begin
  Result := EnsureRange(StrToIntDef(Trim(FEdit.Text), FValue), FMin, FMax);
end;

procedure TTvkSpin.ShowValue;
begin
  FLock := True;
  try
    FEdit.Text := IntToStr(FValue);
  finally
    FLock := False;
  end;
end;

procedure TTvkSpin.SetValue(V: Integer);
begin
  FValue := EnsureRange(V, FMin, Max(FMin, FMax));
  ShowValue;
  Invalidate;
end;

procedure TTvkSpin.SetMin(V: Integer);
begin
  FMin := V;
  if FValue < V then
    SetValue(V);
end;

procedure TTvkSpin.SetMax(V: Integer);
begin
  FMax := V;
  if FValue > V then
    SetValue(V);
end;

procedure TTvkSpin.Bump(D: Integer);
var
  v: Integer;
begin
  v := EnsureRange(GetValue + D * Max(1, FInc), FMin, FMax);
  if (v = FValue) and (FEdit.Text = IntToStr(v)) then
    Exit;
  FValue := v;
  ShowValue;
  Invalidate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTvkSpin.EditChange(Sender: TObject);
var
  v: Integer;
begin
  if FLock then
    Exit;
  if TryStrToInt(Trim(FEdit.Text), v) then
  begin
    FValue := EnsureRange(v, FMin, FMax);
    if Assigned(FOnChange) then
      FOnChange(Self);
  end;
end;

procedure TTvkSpin.EditKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_UP: Bump(1);
    VK_DOWN: Bump(-1);
    VK_PRIOR: Bump(10);
    VK_NEXT: Bump(-10);
  else
    Exit;
  end;
  Key := 0;
end;

procedure TTvkSpin.EditExit(Sender: TObject);
begin
  FValue := GetValue;
  ShowValue;
  Invalidate;
end;

procedure TTvkSpin.EditFocus(Sender: TObject);
begin
  Invalidate;
end;

procedure TTvkSpin.RepeatTick(Sender: TObject);
begin
  FRepeat.Interval := 60;
  if FPress <> 0 then
    Bump(FPress)
  else
    FRepeat.Enabled := False;
end;

function TTvkSpin.BtnAt(X: Integer): Integer;
begin
  if X >= ClientWidth - BtnW then
    Result := 1
  else if X >= ClientWidth - 2 * BtnW then
    Result := -1
  else
    Result := 0;
end;

procedure TTvkSpin.Paint;
var
  cv: TCanvas;
  r: TRect;
  act: Boolean;
  bg: TColor;
  x, k: Integer;
begin
  cv := Canvas;
  cv.Brush.Color := GetColorResolvingParent;
  cv.FillRect(ClientRect);
  act := FEdit.Focused;
  bg := FieldBg(Self);
  FEdit.Color := bg;
  cv.Brush.Color := bg;
  if act then
    cv.Pen.Color := ClrPrimary
  else
    cv.Pen.Color := ClrLine;
  r := ClientRect;
  cv.RoundRect(r.Left, r.Top, r.Right, r.Bottom, S(8), S(8));
  if act then
  begin
    cv.Brush.Style := bsClear;
    cv.RoundRect(r.Left + 1, r.Top + 1, r.Right - 1, r.Bottom - 1, S(7), S(7));
    cv.Brush.Style := bsSolid;
  end;
  for k := -1 to 1 do
  begin
    if k = 0 then
      Continue;
    if k < 0 then
      x := ClientWidth - 2 * BtnW
    else
      x := ClientWidth - BtnW;
    if Enabled and ((FHover = k) or (FPress = k)) then
    begin
      cv.Brush.Color := IfThen(FPress = k, ClrLine, ClrSoft);
      cv.Pen.Color := cv.Brush.Color;
      cv.RoundRect(x + S(2), S(3), x + BtnW - S(2), ClientHeight - S(3), S(6), S(6));
    end;
    if k < 0 then
      DrawIcon(cv, 'minus', 'M', x + (BtnW - S(16)) div 2, (ClientHeight - S(16)) div 2, S(16))
    else
      DrawIcon(cv, 'plus', 'M', x + (BtnW - S(16)) div 2, (ClientHeight - S(16)) div 2, S(16));
  end;
  cv.Pen.Color := ClrLine;
  x := ClientWidth - 2 * BtnW;
  cv.Line(x, S(6), x, ClientHeight - S(6));
end;

procedure TTvkSpin.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (Button <> mbLeft) or not Enabled then
    Exit;
  FPress := BtnAt(X);
  if FPress = 0 then
  begin
    FEdit.SetFocus;
    Exit;
  end;
  if FEdit.CanFocus then
    FEdit.SetFocus;
  Bump(FPress);
  FRepeat.Interval := 400;
  FRepeat.Enabled := True;
  Invalidate;
end;

procedure TTvkSpin.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  FPress := 0;
  FRepeat.Enabled := False;
  Invalidate;
end;

procedure TTvkSpin.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  h: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  h := BtnAt(X);
  if h <> FHover then
  begin
    FHover := h;
    Invalidate;
  end;
end;

procedure TTvkSpin.MouseLeave;
begin
  inherited MouseLeave;
  FHover := 0;
  FPress := 0;
  FRepeat.Enabled := False;
  Invalidate;
end;

function TTvkSpin.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  // chỉ đổi số khi ô đang được chọn – tránh lỡ tay đổi khi cuộn trang Cài đặt
  Result := FEdit.Focused;
  if Result then
    Bump(Sign(WheelDelta));
end;

procedure TTvkSpin.EnabledChanged;
begin
  inherited EnabledChanged;
  if FEdit <> nil then
    FEdit.Enabled := Enabled;
  Invalidate;
end;

{ ===== TTabBar ===== }

constructor TTabBar.Create(AOwner: TComponent; APages: TPageControl);
begin
  inherited Create(AOwner);
  FPages := APages;
  FHover := -1;
  FLastIdx := -2;
  ControlStyle := ControlStyle + [csOpaque];
  Color := clWhite;
  Height := S(44);
end;

function TTabBar.Caps: string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to FPages.PageCount - 1 do
    Result := Result + FPages.Pages[i].Caption + #1;
end;

procedure TTabBar.Sync;
var
  c: string;
begin
  c := Caps;
  if (FPages.ActivePageIndex <> FLastIdx) or (c <> FLastCaps) then
  begin
    FLastIdx := FPages.ActivePageIndex;
    FLastCaps := c;
    Invalidate;
  end;
end;

procedure TTabBar.SplitCap(const C: string; out T, N: string);
var
  p: Integer;
begin
  T := C;
  N := '';
  p := LastDelimiter('(', C);
  if (p > 1) and (Length(C) > p + 1) and (C[Length(C)] = ')') and
    (StrToIntDef(Copy(C, p + 1, Length(C) - p - 1), -1) >= 0) then
  begin
    T := TrimRight(Copy(C, 1, p - 1));
    N := Copy(C, p + 1, Length(C) - p - 1);
  end;
end;

procedure TTabBar.Measure;
var
  i, x, w: Integer;
  t, n: string;
begin
  SetLength(FRects, FPages.PageCount);
  Canvas.Font := Font;
  Canvas.Font.Name := UIFontHead;
  Canvas.Font.Style := [fsBold];
  x := S(12);
  for i := 0 to FPages.PageCount - 1 do
  begin
    SplitCap(FPages.Pages[i].Caption, t, n);
    w := Canvas.TextWidth(t) + S(28);
    if (i <= High(Icons)) and (Icons[i] <> '') then
      Inc(w, S(24));
    if n <> '' then
      Inc(w, Canvas.TextWidth(n) + S(18));
    FRects[i] := Rect(x, 0, x + w, ClientHeight);
    Inc(x, w + S(2));
  end;
end;

function TTabBar.TabAt(X, Y: Integer): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to High(FRects) do
    if (X >= FRects[i].Left) and (X < FRects[i].Right) then
      Exit(i);
end;

procedure TTabBar.Paint;
var
  cv: TCanvas;
  i, x, cy, bw: Integer;
  t, n: string;
  r: TRect;
  act: Boolean;
begin
  cv := Canvas;
  Measure;
  cv.Brush.Color := clWhite;
  cv.FillRect(ClientRect);
  cv.Pen.Color := ClrLine;
  cv.Line(0, ClientHeight - 1, ClientWidth, ClientHeight - 1);
  cv.Font := Font;
  cv.Font.Name := UIFontHead;
  for i := 0 to High(FRects) do
  begin
    r := FRects[i];
    act := i = FPages.ActivePageIndex;
    SplitCap(FPages.Pages[i].Caption, t, n);
    if (i = FHover) and not act then
    begin
      cv.Brush.Color := ClrBg;
      cv.Pen.Color := ClrBg;
      cv.RoundRect(r.Left, r.Top + S(5), r.Right, r.Bottom - S(5), S(8), S(8));
    end;
    if act then
    begin
      cv.Font.Color := ClrPrimary;
      cv.Font.Style := [fsBold];
    end
    else
    begin
      cv.Font.Color := IfThen(i = FHover, ClrInk, ClrMuted);
      cv.Font.Style := [fsBold];
    end;
    cv.Brush.Style := bsClear;
    cy := (ClientHeight - cv.TextHeight(t)) div 2;
    x := r.Left + S(14);
    if (i <= High(Icons)) and (Icons[i] <> '') then
    begin
      if act then
        DrawIcon(cv, Icons[i], 'B', x, (ClientHeight - S(18)) div 2, S(18))
      else
        DrawIcon(cv, Icons[i], 'M', x, (ClientHeight - S(18)) div 2, S(18));
      Inc(x, S(24));
    end;
    cv.TextOut(x, cy, t);
    Inc(x, cv.TextWidth(t) + S(6));
    if n <> '' then
    begin
      bw := cv.TextWidth(n) + S(12);
      cv.Brush.Style := bsSolid;
      if act then
        cv.Brush.Color := ClrPrimary
      else
        cv.Brush.Color := ClrSoft;
      cv.Pen.Color := cv.Brush.Color;
      cv.RoundRect(x, (ClientHeight - S(20)) div 2, x + bw, (ClientHeight + S(20)) div 2, S(20), S(20));
      cv.Brush.Style := bsClear;
      if act then
        cv.Font.Color := clWhite
      else
        cv.Font.Color := ClrInk;
      cv.TextOut(x + S(6), (ClientHeight - cv.TextHeight(n)) div 2, n);
    end;
    cv.Brush.Style := bsSolid;
    if act then
    begin
      cv.Brush.Color := ClrPrimary;
      cv.Pen.Color := ClrPrimary;
      cv.RoundRect(r.Left + S(8), ClientHeight - S(4), r.Right - S(8), ClientHeight + S(2), S(4), S(4));
    end;
  end;
end;

procedure TTabBar.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  i := TabAt(X, Y);
  if (Button = mbLeft) and (i >= 0) and (i <> FPages.ActivePageIndex) then
  begin
    FPages.ActivePageIndex := i;
    if Assigned(FPages.OnChange) then
      FPages.OnChange(FPages);
    Sync;
  end;
end;

procedure TTabBar.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  i := TabAt(X, Y);
  if i <> FHover then
  begin
    FHover := i;
    if i >= 0 then
      Cursor := crHandPoint
    else
      Cursor := crDefault;
    Invalidate;
  end;
end;

procedure TTabBar.MouseLeave;
begin
  inherited MouseLeave;
  FHover := -1;
  Invalidate;
end;


{ ===== TCheckBox ===== }

constructor TCheckBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque, csSetCaption];
  TabStop := True;
  SetInitialBounds(0, 0, S(160), S(24));
end;

procedure TCheckBox.SetChecked(V: Boolean);
begin
  if V = FChecked then
    Exit;
  FChecked := V;
  Invalidate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TCheckBox.Toggle;
begin
  SetChecked(not FChecked);
  Click;
end;

procedure TCheckBox.Paint;
var
  cv: TCanvas;
  bx, by, bs: Integer;
  ts: TTextStyle;
  cap: string;
begin
  cv := Canvas;
  cv.Brush.Color := GetColorResolvingParent;
  cv.FillRect(ClientRect);
  bs := S(18);
  bx := 0;
  by := (ClientHeight - bs) div 2;
  if FChecked then
  begin
    cv.Brush.Color := IfThen(Enabled, ClrPrimary, ClrMuted);
    cv.Pen.Color := cv.Brush.Color;
  end
  else
  begin
    cv.Brush.Color := IfThen(Enabled, clWhite, ClrSoft);
    if Focused or (FHot and Enabled) then
      cv.Pen.Color := ClrPrimary
    else
      cv.Pen.Color := ClrMuted;
  end;
  cv.RoundRect(bx, by, bx + bs, by + bs, S(6), S(6));
  if FChecked then
    DrawIcon(cv, 'check', 'W', bx + (bs - S(16)) div 2, by + (bs - S(16)) div 2, S(16));
  if Focused then
  begin
    cv.Brush.Style := bsClear;
    cv.Pen.Color := ClrPrimary;
    cv.RoundRect(bx - 2, by - 2, bx + bs + 2, by + bs + 2, S(8), S(8));
    cv.Brush.Style := bsSolid;
  end;
  cv.Font := Font;
  cv.Font.Color := IfThen(Enabled, ClrInk, ClrMuted);
  cap := StringReplace(Caption, '&&', '&', [rfReplaceAll]);
  ts := cv.TextStyle;
  ts.Layout := tlCenter;
  ts.SingleLine := True;
  ts.EndEllipsis := True;
  ts.Clipping := True;
  cv.Brush.Style := bsClear;
  cv.TextRect(Rect(bs + S(8), 0, ClientWidth, ClientHeight), bs + S(8), 0, cap, ts);
  cv.Brush.Style := bsSolid;
end;

procedure TCheckBox.MouseEnter;
begin
  inherited MouseEnter;
  FHot := True;
  Invalidate;
end;

procedure TCheckBox.MouseLeave;
begin
  inherited MouseLeave;
  FHot := False;
  Invalidate;
end;

procedure TCheckBox.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if (Button = mbLeft) and Enabled and PtInRect(ClientRect, Point(X, Y)) then
  begin
    if CanFocus then
      SetFocus;
    SetChecked(not FChecked);
  end;
end;

procedure TCheckBox.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if Key = VK_SPACE then
  begin
    Key := 0;
    Toggle;
  end;
end;

procedure TCheckBox.DoEnter;
begin
  inherited DoEnter;
  Invalidate;
end;

procedure TCheckBox.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

procedure TCheckBox.TextChanged;
begin
  inherited TextChanged;
  Invalidate;
end;

procedure TCheckBox.EnabledChanged;
begin
  inherited EnabledChanged;
  Invalidate;
end;

{ ===== TFieldBox ===== }

procedure TFieldBox.Paint;
var
  r: TRect;
begin
  r := ClientRect;
  Canvas.Brush.Color := GetColorResolvingParent;
  Canvas.FillRect(r);
  Canvas.Brush.Color := clWhite;
  Canvas.Pen.Color := ClrLine;
  Canvas.RoundRect(r.Left, r.Top, r.Right, r.Bottom, S(10), S(10));
end;

function WrapBox(C: TWinControl): TFieldBox;
var
  p: TWinControl;
  hd: TTableHead;
begin
  p := C.Parent;
  Result := TFieldBox.Create(C.Owner);
  Result.ControlStyle := Result.ControlStyle + [csOpaque];
  Result.Align := C.Align;
  Result.BorderSpacing.Assign(C.BorderSpacing);
  if C.Align = alNone then
    Result.BoundsRect := C.BoundsRect;
  Result.Parent := p;
  Result.ChildSizing.LeftRightSpacing := S(4);
  Result.ChildSizing.TopBottomSpacing := S(4);
  C.BorderSpacing.Around := 0;
  C.BorderSpacing.Left := 0;
  C.BorderSpacing.Right := 0;
  C.BorderSpacing.Top := 0;
  C.BorderSpacing.Bottom := 0;
  if C is TCustomListBox then
    TCustomListBox(C).BorderStyle := bsNone;
  if C is TListView then
  begin
    TListView(C).BorderStyle := bsNone;
    TListView(C).ShowColumnHeaders := False;
    hd := TTableHead.Create(C.Owner, TListView(C));
    hd.Align := alTop;
    hd.Parent := Result;
  end;
  C.Align := alClient;
  C.Parent := Result;
end;

{ ===== TTableHead ===== }

constructor TTableHead.Create(AOwner: TComponent; ALv: TListView);
begin
  inherited Create(AOwner);
  FLv := ALv;
  FDrag := -1;
  FHoverEdge := -1;
  ControlStyle := ControlStyle + [csOpaque];
  Height := S(34);
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 150;
  FTimer.OnTimer := @Tick;
end;

function TTableHead.Sig: string;
var
  i: Integer;
begin
  Result := '';
  if FLv.HandleAllocated then
    Result := IntToStr(FLv.ViewOrigin.X);
  for i := 0 to FLv.Columns.Count - 1 do
    Result := Result + '|' + IntToStr(FLv.Columns[i].Width) + FLv.Columns[i].Caption;
end;

procedure TTableHead.Tick(Sender: TObject);
var
  g: string;
begin
  if not IsVisible then
    Exit;
  g := Sig;
  if g <> FSig then
  begin
    FSig := g;
    Invalidate;
  end;
end;

{ mép phải của cột (vùng kéo ±4px) – -1 nếu không trúng }
function TTableHead.EdgeAt(X: Integer): Integer;
var
  i, x0: Integer;
begin
  Result := -1;
  x0 := 0;
  if FLv.HandleAllocated then
    x0 := -FLv.ViewOrigin.X;
  for i := 0 to FLv.Columns.Count - 1 do
  begin
    Inc(x0, FLv.Columns[i].Width);
    if (FLv.Columns[i].Width > 0) and (Abs(X - x0) <= S(4)) then
      Result := i;
  end;
end;

procedure TTableHead.Paint;
var
  cv: TCanvas;
  i, x0, w: Integer;
  ts: TTextStyle;
begin
  cv := Canvas;
  cv.Brush.Color := clWhite;
  cv.FillRect(ClientRect);
  cv.Font := FLv.Font;
  cv.Font.Name := UIFontBody;
  cv.Font.Style := [fsBold];
  cv.Font.Color := ClrMuted;
  ts := cv.TextStyle;
  ts.Layout := tlCenter;
  ts.SingleLine := True;
  ts.EndEllipsis := True;
  ts.Clipping := True;
  x0 := 0;
  if FLv.HandleAllocated then
    x0 := -FLv.ViewOrigin.X;
  cv.Brush.Style := bsClear;
  for i := 0 to FLv.Columns.Count - 1 do
  begin
    w := FLv.Columns[i].Width;
    if w > 0 then
    begin
      cv.TextRect(Rect(x0 + S(6), 0, x0 + w - S(4), ClientHeight - 1), x0 + S(6), 0, FLv.Columns[i].Caption, ts);
      if (i = FHoverEdge) or (i = FDrag) then
      begin
        cv.Pen.Color := ClrPrimary;
        cv.Line(x0 + w - 1, S(6), x0 + w - 1, ClientHeight - S(6));
      end
      else if i < FLv.Columns.Count - 1 then
      begin
        cv.Pen.Color := ClrSoft;
        cv.Line(x0 + w - 1, S(9), x0 + w - 1, ClientHeight - S(9));
      end;
    end;
    Inc(x0, w);
  end;
  cv.Brush.Style := bsSolid;
  cv.Pen.Color := ClrLine;
  cv.Line(0, ClientHeight - 1, ClientWidth, ClientHeight - 1);
end;

procedure TTableHead.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  FDrag := -1;
  if Button = mbLeft then
  begin
    FDrag := EdgeAt(X);
    if FDrag >= 0 then
    begin
      FStartX := X;
      FStartW := FLv.Columns[FDrag].Width;
    end;
  end;
end;

procedure TTableHead.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  e: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if FDrag >= 0 then
  begin
    FLv.Columns[FDrag].Width := Max(S(30), FStartW + X - FStartX);
    FSig := '';
    Invalidate;
    Exit;
  end;
  e := EdgeAt(X);
  if e <> FHoverEdge then
  begin
    FHoverEdge := e;
    if e >= 0 then
      Cursor := crHSplit
    else
      Cursor := crDefault;
    Invalidate;
  end;
end;

procedure TTableHead.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if FDrag >= 0 then
  begin
    FDrag := -1;
    Invalidate;
  end;
end;

end.
