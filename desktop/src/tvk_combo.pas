{ tVKey – ô chọn xổ xuống tự vẽ (TTvkCombo) thay TComboBox của hệ điều hành:
  nền trắng, viền bo tròn, mũi tên Lucide, viền xanh khi đang chọn / mở; danh sách xổ xuống phẳng – rê chuột tô nền,
  mục đang chọn chữ xanh + dấu ✓, thanh cuộn mảnh. Giống nhau trên Windows / macOS / Linux.
  Giữ các thuộc tính TComboBox mà app dùng: Items, ItemIndex, Text, Style (csDropDownList / csDropDown – ô gõ được),
  DropDownCount, OnChange, OnSelect. Đặt ItemIndex / Text bằng code không gọi OnChange (như TComboBox). }
unit tvk_combo;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Controls, Graphics, StdCtrls, Forms, LCLType, LCLIntf, Types;

type
  TTvkCombo = class;

  { TComboDrop – danh sách trong cửa sổ xổ xuống }

  TComboDrop = class(TCustomControl)
  private
    FCombo: TTvkCombo;
    FTop, FHover, FCur: Integer;
    FDrag: Boolean;
    FDragOfs: Integer;
    function ItemH: Integer;
    function Visible_: Integer;
    function NeedBar: Boolean;
    function ThumbRect: TRect;
    procedure SetTop(V: Integer);
    procedure EnsureVis(I: Integer);
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  end;

  { TTvkCombo }

  TTvkCombo = class(TCustomControl)
  private
    FItems: TStringList;
    FIndex: Integer;
    FStyle: TComboBoxStyle;
    FEdit: TEdit;
    FDropCount: Integer;
    FPop: TForm;
    FList: TComboDrop;
    FHot, FLock: Boolean;
    FClosedAt: QWord;
    FOnChange, FOnSelect: TNotifyEvent;
    function GetItems: TStrings;
    procedure SetItemIndex(V: Integer);
    function GetItemIndex: Integer;
    procedure SetStyle(V: TComboBoxStyle);
    procedure ItemsChanged(Sender: TObject);
    procedure EditChange(Sender: TObject);
    procedure EditFocus(Sender: TObject);
    procedure EditKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure PopDeactivate(Sender: TObject);
    function GetDropped: Boolean;
    function BtnW: Integer;
    procedure PlaceEdit;
    procedure Pick(I: Integer);
    procedure Step(D: Integer);
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure EnabledChanged; override;
    procedure FontChanged(Sender: TObject); override;
    function RealGetText: TCaption; override;
    procedure RealSetText(const AValue: TCaption); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure DropDown;
    procedure CloseUp;
    procedure Clear;
    { độ rộng vừa mục dài nhất (chữ + lề + mũi tên), không quá MaxW }
    function IdealWidth(MaxW: Integer; OnlyCurrent: Boolean = False): Integer;
    property Items: TStrings read GetItems;
    property ItemIndex: Integer read GetItemIndex write SetItemIndex;
    property Style: TComboBoxStyle read FStyle write SetStyle;
    property DropDownCount: Integer read FDropCount write FDropCount;
    property DroppedDown: Boolean read GetDropped;
  published
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
    property OnClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property TabStop default True;
    property Text;
  end;

implementation

uses
  tvk_ui;

var
  ClrHover, ClrSelBg: TColor;

{ ===== TComboDrop ===== }

function TComboDrop.ItemH: Integer;
begin
  Canvas.Font := FCombo.Font;
  Result := Max(S(28), Canvas.TextHeight('Ây') + S(12));  {noi18n}
end;

function TComboDrop.Visible_: Integer;
begin
  Result := Max(1, (ClientHeight - S(8)) div ItemH);
end;

function TComboDrop.NeedBar: Boolean;
begin
  Result := FCombo.FItems.Count > Visible_;
end;

function TComboDrop.ThumbRect: TRect;
var
  n, vis, track, th, y: Integer;
begin
  n := FCombo.FItems.Count;
  vis := Visible_;
  track := ClientHeight - S(8);
  th := Max(S(24), track * vis div Max(1, n));
  y := S(4) + (track - th) * FTop div Max(1, n - vis);
  Result := Rect(ClientWidth - S(8), y, ClientWidth - S(4), y + th);
end;

procedure TComboDrop.SetTop(V: Integer);
begin
  V := EnsureRange(V, 0, Max(0, FCombo.FItems.Count - Visible_));
  if V <> FTop then
  begin
    FTop := V;
    Invalidate;
  end;
end;

procedure TComboDrop.EnsureVis(I: Integer);
begin
  if I < FTop then
    SetTop(I)
  else if I >= FTop + Visible_ then
    SetTop(I - Visible_ + 1);
end;

procedure TComboDrop.Paint;
var
  cv: TCanvas;
  i, y, h, rw: Integer;
  r: TRect;
  ts: TTextStyle;
begin
  cv := Canvas;
  cv.Font := FCombo.Font;
  h := ItemH;
  cv.Brush.Color := clWhite;
  cv.Pen.Color := ClrLine;
  cv.Rectangle(0, 0, ClientWidth, ClientHeight);
  rw := ClientWidth - S(4);
  if NeedBar then
    Dec(rw, S(8));
  ts := cv.TextStyle;
  ts.Layout := tlCenter;
  ts.SingleLine := True;
  ts.EndEllipsis := True;
  ts.Clipping := True;
  y := S(4);
  for i := FTop to Min(FCombo.FItems.Count - 1, FTop + Visible_ - 1) do
  begin
    r := Rect(S(4), y, rw, y + h);
    if (i = FHover) or (i = FCur) then
    begin
      cv.Brush.Color := IfThen(i = FHover, ClrHover, ClrSelBg);
      cv.Pen.Color := cv.Brush.Color;
      cv.RoundRect(r.Left, r.Top, r.Right, r.Bottom, S(6), S(6));
    end;
    cv.Brush.Style := bsClear;
    if i = FCombo.FIndex then
    begin
      cv.Font.Color := ClrPrimary;
      cv.Font.Style := [fsBold];
      DrawIcon(cv, 'check', 'B', r.Right - S(24), r.Top + (h - S(16)) div 2, S(16));
    end
    else
    begin
      cv.Font.Color := ClrInk;
      cv.Font.Style := [];
    end;
    cv.TextRect(Rect(r.Left + S(10), r.Top, r.Right - S(30), r.Bottom), r.Left + S(10), r.Top, SafeSym(FCombo.FItems[i]), ts);
    cv.Brush.Style := bsSolid;
    Inc(y, h);
  end;
  if NeedBar then
  begin
    r := ThumbRect;
    cv.Brush.Color := IfThen(FDrag, ClrMuted, ClrLine);
    cv.Pen.Color := cv.Brush.Color;
    cv.RoundRect(r.Left, r.Top, r.Right, r.Bottom, S(4), S(4));
  end;
end;

procedure TComboDrop.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  r: TRect;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if NeedBar and (X >= ClientWidth - S(12)) then
  begin
    r := ThumbRect;
    if (Y >= r.Top) and (Y < r.Bottom) then
    begin
      FDrag := True;
      FDragOfs := Y - r.Top;
    end
    else if Y < r.Top then
      SetTop(FTop - Visible_)
    else
      SetTop(FTop + Visible_);
    Invalidate;
  end;
end;

procedure TComboDrop.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  i, track, th, n, vis: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if FDrag then
  begin
    n := FCombo.FItems.Count;
    vis := Visible_;
    track := ClientHeight - S(8);
    th := ThumbRect.Bottom - ThumbRect.Top;
    if track > th then
      SetTop(Round((Y - FDragOfs - S(4)) * (n - vis) / (track - th)));
    Exit;
  end;
  i := -1;
  if (Y >= S(4)) and not (NeedBar and (X >= ClientWidth - S(12))) then
  begin
    i := FTop + (Y - S(4)) div ItemH;
    if (i >= FCombo.FItems.Count) or (i >= FTop + Visible_) then
      i := -1;
  end;
  if i <> FHover then
  begin
    FHover := i;
    if i >= 0 then
      FCur := i;
    Invalidate;
  end;
end;

procedure TComboDrop.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if FDrag then
  begin
    FDrag := False;
    Invalidate;
    Exit;
  end;
  if (Button = mbLeft) and (FHover >= 0) then
    FCombo.Pick(FHover);
end;

procedure TComboDrop.MouseLeave;
begin
  inherited MouseLeave;
  FHover := -1;
  Invalidate;
end;

function TComboDrop.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  SetTop(FTop - Sign(WheelDelta) * 3);
  Result := True;
end;

procedure TComboDrop.KeyDown(var Key: Word; Shift: TShiftState);
var
  n: Integer;
begin
  n := FCombo.FItems.Count;
  case Key of
    VK_UP: FCur := Max(0, FCur - 1);
    VK_DOWN: FCur := Min(n - 1, FCur + 1);
    VK_PRIOR: FCur := Max(0, FCur - Visible_);
    VK_NEXT: FCur := Min(n - 1, FCur + Visible_);
    VK_HOME: FCur := 0;
    VK_END: FCur := n - 1;
    VK_RETURN, VK_SPACE:
      begin
        Key := 0;
        if FCur >= 0 then
          FCombo.Pick(FCur)
        else
          FCombo.CloseUp;
        Exit;
      end;
    VK_ESCAPE, VK_TAB, VK_F4:
      begin
        Key := 0;
        FCombo.CloseUp;
        Exit;
      end;
  else
    begin
      inherited KeyDown(Key, Shift);
      Exit;
    end;
  end;
  Key := 0;
  FHover := -1;
  EnsureVis(FCur);
  Invalidate;
end;

{ ===== TTvkCombo ===== }

constructor TTvkCombo.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque] - [csSetCaption];
  FItems := TStringList.Create;
  FItems.OnChange := @ItemsChanged;
  FIndex := -1;
  FStyle := csDropDownList;
  FDropCount := 10;
  TabStop := True;
  Color := clWhite;
  SetInitialBounds(0, 0, S(160), S(28));
end;

destructor TTvkCombo.Destroy;
begin
  FreeAndNil(FPop);
  FItems.Free;
  inherited Destroy;
end;

function TTvkCombo.GetItems: TStrings;
begin
  Result := FItems;
end;

procedure TTvkCombo.ItemsChanged(Sender: TObject);
begin
  if FIndex >= FItems.Count then
    FIndex := -1;
  Invalidate;
end;

function TTvkCombo.GetItemIndex: Integer;
begin
  Result := FIndex;
  if (FEdit <> nil) and ((FIndex < 0) or (FIndex >= FItems.Count) or (FItems[FIndex] <> FEdit.Text)) then
    Result := FItems.IndexOf(FEdit.Text);
end;

procedure TTvkCombo.SetItemIndex(V: Integer);
begin
  if (V < -1) or (V >= FItems.Count) then
    V := -1;
  FIndex := V;
  if FEdit <> nil then
  begin
    FLock := True;
    try
      if V >= 0 then
        FEdit.Text := FItems[V]
      else
        FEdit.Text := '';
    finally
      FLock := False;
    end;
  end;
  Invalidate;
end;

function TTvkCombo.RealGetText: TCaption;
begin
  if FEdit <> nil then
    Result := FEdit.Text
  else if (FIndex >= 0) and (FIndex < FItems.Count) then
    Result := FItems[FIndex]
  else
    Result := '';
end;

procedure TTvkCombo.RealSetText(const AValue: TCaption);
begin
  if FEdit <> nil then
  begin
    FLock := True;
    try
      FEdit.Text := AValue;
    finally
      FLock := False;
    end;
    FIndex := FItems.IndexOf(AValue);
  end
  else
    FIndex := FItems.IndexOf(AValue);
  Invalidate;
end;

procedure TTvkCombo.SetStyle(V: TComboBoxStyle);
var
  t: string;
begin
  if V <> csDropDown then
    V := csDropDownList;
  if V = FStyle then
    Exit;
  t := RealGetText;
  FStyle := V;
  if V = csDropDown then
  begin
    FEdit := TEdit.Create(Self);
    FEdit.BorderStyle := bsNone;
    FEdit.Color := clWhite;
    FEdit.ParentFont := True;
    FEdit.Text := t;
    FEdit.OnChange := @EditChange;
    FEdit.OnEnter := @EditFocus;
    FEdit.OnExit := @EditFocus;
    FEdit.OnKeyDown := @EditKey;
    FEdit.Parent := Self;
    TabStop := False;
    PlaceEdit;
  end
  else
  begin
    FreeAndNil(FEdit);
    TabStop := True;
  end;
  Invalidate;
end;

function TTvkCombo.BtnW: Integer;
begin
  Result := S(30);
end;

procedure TTvkCombo.PlaceEdit;
var
  h: Integer;
begin
  if FEdit = nil then
    Exit;
  h := FEdit.Height;
  FEdit.SetBounds(S(9), Max(S(2), (ClientHeight - h) div 2), Max(S(10), ClientWidth - BtnW - S(10)), h);
end;

procedure TTvkCombo.Resize;
begin
  inherited Resize;
  PlaceEdit;
end;

procedure TTvkCombo.FontChanged(Sender: TObject);
begin
  inherited FontChanged(Sender);
  PlaceEdit;
end;

procedure TTvkCombo.EditChange(Sender: TObject);
begin
  if FLock then
    Exit;
  FIndex := FItems.IndexOf(FEdit.Text);
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTvkCombo.EditFocus(Sender: TObject);
begin
  Invalidate;
end;

procedure TTvkCombo.EditKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if ((Key = VK_DOWN) and (ssAlt in Shift)) or (Key = VK_F4) then
  begin
    Key := 0;
    DropDown;
  end;
end;

function TTvkCombo.GetDropped: Boolean;
begin
  Result := (FPop <> nil) and FPop.Visible;
end;

procedure TTvkCombo.Paint;
var
  cv: TCanvas;
  r: TRect;
  ts: TTextStyle;
  act: Boolean;
  bg: TColor;
begin
  cv := Canvas;
  cv.Brush.Color := GetColorResolvingParent;
  cv.FillRect(ClientRect);
  act := Focused or DroppedDown or ((FEdit <> nil) and FEdit.Focused);
  if Enabled then
    bg := clWhite
  else
    bg := ClrSoft;
  cv.Brush.Color := bg;
  if act then
    cv.Pen.Color := ClrPrimary
  else if FHot and Enabled then
    cv.Pen.Color := ClrMuted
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
  if FEdit <> nil then
    FEdit.Color := bg
  else
  begin
    cv.Font := Font;
    if Enabled then
      cv.Font.Color := ClrInk
    else
      cv.Font.Color := ClrMuted;
    ts := cv.TextStyle;
    ts.Layout := tlCenter;
    ts.SingleLine := True;
    ts.EndEllipsis := True;
    ts.Clipping := True;
    cv.Brush.Style := bsClear;
    cv.TextRect(Rect(S(10), 0, ClientWidth - BtnW, ClientHeight), S(10), 0, SafeSym(RealGetText), ts);
    cv.Brush.Style := bsSolid;
  end;
  if DroppedDown then
    DrawIcon(cv, 'chevron-up', 'M', ClientWidth - BtnW + S(5), (ClientHeight - S(16)) div 2, S(16))
  else
    DrawIcon(cv, 'chevron-down', 'M', ClientWidth - BtnW + S(5), (ClientHeight - S(16)) div 2, S(16));
end;

procedure TTvkCombo.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (Button <> mbLeft) or not Enabled then
    Exit;
  if FEdit = nil then
    SetFocus;
  if GetTickCount64 - FClosedAt < 250 then   // bấm lại vào ô để đóng danh sách vừa mở
    Exit;
  if DroppedDown then
    CloseUp
  else
    DropDown;
end;

procedure TTvkCombo.MouseEnter;
begin
  inherited MouseEnter;
  FHot := True;
  Invalidate;
end;

procedure TTvkCombo.MouseLeave;
begin
  inherited MouseLeave;
  FHot := False;
  Invalidate;
end;

procedure TTvkCombo.Step(D: Integer);
var
  i: Integer;
begin
  if FItems.Count = 0 then
    Exit;
  i := EnsureRange(FIndex + D, 0, FItems.Count - 1);
  if i <> FIndex then
    Pick(i);
end;

procedure TTvkCombo.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  case Key of
    VK_UP, VK_LEFT:
      if ssAlt in Shift then DropDown else Step(-1);
    VK_DOWN, VK_RIGHT:
      if ssAlt in Shift then DropDown else Step(1);
    VK_HOME: Step(-FItems.Count);
    VK_END: Step(FItems.Count);
    VK_SPACE, VK_RETURN, VK_F4: DropDown;
  else
    Exit;
  end;
  Key := 0;
end;

procedure TTvkCombo.DoEnter;
begin
  inherited DoEnter;
  Invalidate;
end;

procedure TTvkCombo.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

procedure TTvkCombo.EnabledChanged;
begin
  inherited EnabledChanged;
  if FEdit <> nil then
    FEdit.Enabled := Enabled;
  Invalidate;
end;

procedure TTvkCombo.Pick(I: Integer);
var
  old: Integer;
begin
  CloseUp;
  if (I < 0) or (I >= FItems.Count) then
    Exit;
  old := FIndex;
  if FEdit <> nil then
  begin
    if FEdit.Text = FItems[I] then
      Exit;
    FEdit.Text := FItems[I];   // EditChange → OnChange
    FIndex := I;
    FEdit.SetFocus;
    FEdit.SelectAll;
  end
  else
  begin
    if I = old then
      Exit;
    FIndex := I;
    Invalidate;
    if Assigned(FOnChange) then
      FOnChange(Self);
  end;
  if Assigned(FOnSelect) then
    FOnSelect(Self);
  Click;
end;

procedure TTvkCombo.DropDown;
var
  p: TPoint;
  w, h, ih, n, tw, i: Integer;
  wa: TRect;
begin
  if DroppedDown or (FItems.Count = 0) or not Enabled then
    Exit;
  if FPop = nil then
  begin
    FPop := TForm.CreateNew(nil);
    FPop.BorderStyle := bsNone;
    FPop.ShowInTaskBar := stNever;
    FPop.OnDeactivate := @PopDeactivate;
    FList := TComboDrop.Create(FPop);
    FList.FCombo := Self;
    FList.Align := alClient;
    FList.TabStop := True;
    FList.Parent := FPop;
  end;
  FPop.PopupMode := pmExplicit;
  FPop.PopupParent := GetParentForm(Self);
  FList.Font := Font;
  ih := FList.ItemH;
  n := Min(FItems.Count, Max(1, FDropCount));
  h := n * ih + S(8);
  FList.Canvas.Font := Font;
  tw := 0;
  for i := 0 to FItems.Count - 1 do
    tw := Max(tw, FList.Canvas.TextWidth(FItems[i]));
  w := EnsureRange(tw + S(60), Width, Max(Width, S(460)));
  p := ClientToScreen(Point(0, Height + S(3)));
  wa := Screen.MonitorFromPoint(p).WorkareaRect;
  if (p.Y + h > wa.Bottom) and (p.Y - Height - S(6) - h >= wa.Top) then
    p.Y := p.Y - Height - S(6) - h;
  if p.X + w > wa.Right then
    p.X := Max(wa.Left, wa.Right - w);
  FList.FTop := 0;
  FList.FHover := -1;
  FList.FCur := FIndex;
  FPop.SetBounds(p.X, p.Y, w, h);
  if FIndex >= 0 then
    FList.EnsureVis(FIndex);
  FPop.Show;
  FList.SetFocus;
  Invalidate;
end;

procedure TTvkCombo.CloseUp;
begin
  if DroppedDown then
  begin
    FPop.Hide;
    FClosedAt := GetTickCount64;
    Invalidate;
  end;
end;

procedure TTvkCombo.PopDeactivate(Sender: TObject);
begin
  CloseUp;
end;

function TTvkCombo.IdealWidth(MaxW: Integer; OnlyCurrent: Boolean): Integer;
var
  i, tw: Integer;
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.Canvas.Font := Font;
    tw := bmp.Canvas.TextWidth(RealGetText);
    if not OnlyCurrent then
      for i := 0 to FItems.Count - 1 do
        tw := Max(tw, bmp.Canvas.TextWidth(FItems[i]));
  finally
    bmp.Free;
  end;
  Result := Min(MaxW, tw + S(10) + BtnW + S(4));
end;

procedure TTvkCombo.Clear;
begin
  FItems.Clear;
  ItemIndex := -1;
end;

initialization
  ClrHover := RGBToColor($EE, $F4, $FF);
  ClrSelBg := RGBToColor($F5, $F8, $FC);
end.
