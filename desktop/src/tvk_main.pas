{ tVKey – cửa sổ cài đặt, biểu tượng khay hệ thống, cứu chữ ở vùng đang chọn. }
unit tvk_main;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Menus, Dialogs, Clipbrd, LCLType, LCLIntf, Types,
  tvk_core, tvk_conf, tvk_hook, tvk_hint, tvk_ui, tvk_field, tvk_combo;

type
  TMainForm = class(TForm)
  private
    C: TConf;
    Core: TCore;                 // máy gõ riêng cho chuyển bảng mã (không đụng luồng móc phím)
    HintForm: THintForm;
    Tray: TTrayIcon;
    TrayMenu: TPopupMenu;
    IcoV, IcoE: TIcon;
    Head: TTvkHeader;
    BLang: TTvkButton;
    Tabs: TTabBar;
    Pages: TPageControl;
    BState: TTvkButton;
    LState: TLabel;
    CbMethod, CbToggle, CbRescue, CbFrom, CbTo, CbKind, CbDup: TTvkCombo;
    XTone, XSpell, XRestore, XFree, XSuggest, XSheet, XFix, XPerApp, XAuto, XMacro, XNote, XCleanNote, XFixSpell, XSort: TCheckBox;
    EExclude: TEdit;
    MMacro, MSrc, MDst, MOld, MNew, MDirty, MClean: TMemo;
    LDetect, LAddr, LClean: TLabel;
    SaveTimer, RescueTimer, ListTimer: TTimer;
    RescueStep, RescueTry: Integer;
    RescueOld: string;
    RescueHadText: Boolean;
    FLoading, FQuit, FTold: Boolean;
    procedure Build;
    function Page(const Cap: string): TScrollBox;
    function Lab(P: TWinControl; const T: string; X, Y, W: Integer; Muted: Boolean = False): TLabel;
    function Chk(P: TWinControl; const T: string; X, Y: Integer): TCheckBox;
    function Combo(P: TWinControl; X, Y, W: Integer; const Items: array of string): TTvkCombo;
    function Btn(P: TWinControl; const T, Ico: string; K: TBtnKind; X, Y: Integer; H: TNotifyEvent): TTvkButton;
    procedure BuildTray;
    procedure ShowConf;
    procedure ReadConf(Sender: TObject);
    procedure DoSave(Sender: TObject);
    procedure ShowState;
    procedure MethodMenu(Sender: TObject);
    procedure ToggleClick(Sender: TObject);
    procedure TrayClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure OpenConvert(Sender: TObject);
    procedure OpenAddress(Sender: TObject);
    procedure OpenCleaner(Sender: TObject);
    procedure QuitClick(Sender: TObject);
    procedure LangClick(Sender: TObject);
    procedure AboutClick(Sender: TObject);
    procedure SiteClick(Sender: TObject);
    procedure ConvChange(Sender: TObject);
    procedure OpenTxt(Sender: TObject);
    procedure CopyOut(Sender: TObject);
    procedure ClipConv(Sender: TObject);
    procedure AddrChange(Sender: TObject);
    procedure OpenAddr(Sender: TObject);
    procedure CopyAddr(Sender: TObject);
    procedure CleanChange(Sender: TObject);
    procedure Later(Sender: TObject);
    procedure ListTick(Sender: TObject);
    procedure OpenClean(Sender: TObject);
    procedure CopyClean(Sender: TObject);
    procedure ShowLines(const Raw, Empty, Sum: string; Dst: TMemo; L: TLabel; Notes: Boolean);
    function ReadTxt(const Filter: string; out S: string): Boolean;
    procedure RescueTick(Sender: TObject);
    procedure Balloon(const S: string);
  protected
    procedure DoClose(var A: TCloseAction); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Event(Data: PtrInt);
    procedure OpenWindow;
    { bật bộ gõ; Hidden: chỉ hiện ở khay }
    function Start(Hidden: Boolean): Boolean;
  end;

var
  MainForm: TMainForm;

implementation

uses
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  LConvEncoding, LazUTF8, Math, tvk_brand, tvk_assets, tvk_i18n;

const
  W0 = 720;

{$IFDEF WINDOWS}
function GetClipboardSequenceNumber: DWORD; stdcall; external 'user32.dll';
{$ENDIF}

procedure OnHook(E: THookEvent);
begin
  Application.QueueAsyncCall(@MainForm.Event, Ord(E));
end;

function LoadIco(const Res: string): TIcon;
var
  s: TStream;
begin
  Result := TIcon.Create;
  s := ResStream(Res);
  if s <> nil then
  try
    Result.LoadFromStream(s);
  finally
    s.Free;
  end;
end;

{ ===== dựng giao diện ===== }

constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  FLoading := True;                // dựng giao diện không được ghi đè cài đặt; ShowConf mở lại
  C := LoadConf;
  Core := TCore.Create;
  Caption := AppName;
  Position := poScreenCenter;
  Font.Name := UIFontBody;
  Font.Size := FS(9);
  Font.Color := ClrText;
  Color := clWhite;
  ClientWidth := S(W0);
  ClientHeight := Min(S(640), Screen.WorkAreaHeight * 85 div 100 - S(40));
  Constraints.MinWidth := S(560);
  Constraints.MinHeight := S(380);
  IcoV := LoadIco('ICO_V');
  IcoE := LoadIco('ICO_E');
  SaveTimer := TTimer.Create(Self);
  SaveTimer.Enabled := False;
  SaveTimer.Interval := 600;
  SaveTimer.OnTimer := @DoSave;
  ListTimer := TTimer.Create(Self);
  ListTimer.Enabled := False;
  ListTimer.Interval := 250;
  ListTimer.OnTimer := @ListTick;
  RescueTimer := TTimer.Create(Self);
  RescueTimer.Enabled := False;
  RescueTimer.Interval := 40;
  RescueTimer.OnTimer := @RescueTick;
  HintForm := THintForm.Create(Self);
  Build;
  BuildTray;
  ShowConf;
end;

destructor TMainForm.Destroy;
begin
  HookStop;
  Application.RemoveAsyncCalls(Self);
  Core.Free;
  IcoV.Free;
  IcoE.Free;
  inherited Destroy;
end;

function TMainForm.Page(const Cap: string): TScrollBox;
var
  t: TTabSheet;
begin
  t := Pages.AddTabSheet;
  t.Caption := Cap;
  Result := TScrollBox.Create(t);
  Result.Parent := t;
  Result.Align := alClient;
  Result.BorderStyle := bsNone;
  Result.Color := clWhite;
  Result.ParentBackground := False;
  Result.HorzScrollBar.Visible := False;
  Result.VertScrollBar.Tracking := True;
end;

function TMainForm.Lab(P: TWinControl; const T: string; X, Y, W: Integer; Muted: Boolean): TLabel;
var
  b: Graphics.TBitmap;
  r: Types.TRect;
begin
  Result := TLabel.Create(P);
  Result.Parent := P;
  Result.WordWrap := True;
  Result.AutoSize := False;
  Result.Caption := T;
  Result.Font.Name := UIFontBody;
  Result.Font.Size := FS(9);
  Result.Font.Color := ClrText;
  if Muted then
  begin
    Result.Font.Size := FS(8);
    Result.Font.Color := ClrMuted;
  end;
  // đo trước khi đặt (tGKIT mục 7)
  b := Graphics.TBitmap.Create;
  try
    b.Canvas.Font.Assign(Result.Font);
    r := Types.Rect(0, 0, W, 0);
    LCLIntf.DrawText(b.Canvas.Handle, PChar(T), Length(T), r, DT_CALCRECT or DT_WORDBREAK or DT_NOPREFIX);
    Result.SetBounds(X, Y, W, Max(r.Bottom, S(18)) + S(2));
  finally
    b.Free;
  end;
end;

function TMainForm.Chk(P: TWinControl; const T: string; X, Y: Integer): TCheckBox;
begin
  Result := TCheckBox.Create(P);
  Result.Parent := P;
  Result.Font.Name := UIFontBody;
  Result.Font.Size := FS(9);
  Result.Caption := T;
  Result.SetBounds(X, Y, S(W0 - 60) - X, S(28));
  Result.OnChange := @ReadConf;
end;

function TMainForm.Combo(P: TWinControl; X, Y, W: Integer; const Items: array of string): TTvkCombo;
var
  i: Integer;
begin
  Result := TTvkCombo.Create(P);
  Result.Parent := P;
  Result.Style := csDropDownList;
  Result.Font.Name := UIFontBody;
  Result.Font.Size := FS(9);
  Result.SetBounds(X, Y, W, S(34));
  for i := 0 to High(Items) do
    Result.Items.Add(Items[i]);
  Result.OnChange := @ReadConf;
end;

function TMainForm.Btn(P: TWinControl; const T, Ico: string; K: TBtnKind; X, Y: Integer; H: TNotifyEvent): TTvkButton;
begin
  Result := TTvkButton.Create(P);
  Result.Parent := P;
  Result.Kind := K;
  Result.Icon := Ico;
  Result.Caption := T;
  Result.Height := S(36);
  Result.FitWidth;
  Result.Left := X;
  Result.Top := Y;
  Result.OnClick := H;
end;

procedure TMainForm.Build;
const
  L = 24;
var
  p: TScrollBox;
  y, cx: Integer;
  t: TLabel;
  b: TTvkButton;

  procedure Row(const Cap: string; out Cb: TTvkCombo; const Items: array of string);
  begin
    Lab(p, Cap, S(L), y + S(7), S(190));
    Cb := Combo(p, S(L + 200), y, S(300), Items);
    Inc(y, S(44));
  end;

  procedure Sec(const Cap: string);
  var
    h: TLabel;
  begin
    Inc(y, S(10));
    h := Lab(p, Cap, S(L), y, S(W0 - 60));
    h.Font.Name := UIFontHead;
    h.Font.Style := [fsBold];
    h.Font.Size := FS(11);
    h.Font.Color := ClrInk;
    h.Height := S(26);
    Inc(y, S(32));
  end;

  procedure Tick(out X: TCheckBox; const Cap: string);
  begin
    X := Chk(p, Cap, S(L), y);
    Inc(y, S(32));
  end;

  procedure Note(const T_: string; Muted: Boolean = True);
  begin
    t := Lab(p, T_, S(L), y, S(W0 - 60), Muted);
    y := t.Top + t.Height + S(8);
  end;

  { ô dán vào, dòng tổng kết, ô kết quả, nút }
  procedure Lists(out Src: TMemo; out Sum: TLabel; out Dst: TMemo; out Notes: TCheckBox; OnCh, OnCopy, OnOpen: TNotifyEvent;
    const Hint_: string);

    function Memo(H: Integer): TMemo;
    begin
      Result := TMemo.Create(p);
      Result.Parent := p;
      Result.Font.Size := FS(9);
      Result.WordWrap := False;
      Result.ScrollBars := ssAutoBoth;
      Result.SetBounds(S(L), y, cx, S(H));
      Inc(y, S(H + 8));
    end;

  begin
    Src := Memo(130);
    Src.TextHint := Hint_;
    Src.OnChange := @Later;
    Sum := Lab(p, ' ', S(L), y, cx, True);
    Sum.Height := S(26);
    Inc(y, S(30));
    Dst := Memo(150);
    Dst.ReadOnly := True;
    Notes := Chk(p, _('Thêm cột ghi chú cho dòng cần xem lại'), S(L), y);
    Notes.Checked := True;
    Notes.OnChange := OnCh;
    Inc(y, S(36));
    b := Btn(p, _('Sao chép'), 'copy', bkLight, S(L), y, OnCopy);
    Btn(p, _('Mở tệp .txt, .csv'), 'folder-open', bkLight, b.Left + b.Width + S(10), y, OnOpen);
    Inc(y, S(46));
  end;

begin
  Head := TTvkHeader.Create(Self);
  Head.Parent := Self;
  Head.Align := alTop;
  Head.OnLogoClick := @AboutClick;
  Head.Hint := _('Giới thiệu tVKey');
  Head.ShowHint := True;
  Head.SetBounds(0, 0, ClientWidth, S(60));
  BLang := Btn(Head, 'EN', 'languages', bkDark, 0, S(12), @LangClick);
  if not IsVi then
    BLang.Caption := 'VI';
  BLang.FitWidth;
  BLang.Hint := _('Đổi ngôn ngữ giao diện');
  BLang.ShowHint := True;
  BLang.Left := ClientWidth - BLang.Width - S(14);
  BLang.Anchors := [akTop, akRight];

  Pages := TPageControl.Create(Self);
  Pages.Parent := Self;
  Pages.ShowTabs := False;
  Pages.Align := alClient;
  Tabs := TTabBar.Create(Self, Pages);
  Tabs.Parent := Self;
  Tabs.Font.Size := FS(9);
  Tabs.Height := S(44);
  Tabs.Top := S(61);
  Tabs.Align := alTop;
  Tabs.Icons := ['keyboard', 'zap', 'languages', 'brush-cleaning', 'map-pin', 'info'];

  { ---- Bộ gõ ---- }
  p := Page(_('Bộ gõ'));
  y := S(16);
  BState := Btn(p, _('Đang gõ tiếng Việt'), 'check', bkOk, S(L), y, @ToggleClick);
  LState := Lab(p, '', S(L + 230), y + S(8), S(W0 - 60 - 230), True);
  Inc(y, S(50));
  Row(_('Kiểu gõ'), CbMethod, ['Telex', 'Simple Telex', 'VNI', 'VIQR']);
  Row(_('Phím bật / tắt tiếng Việt'), CbToggle, ['Ctrl + Shift', 'Alt + Z', _('Không dùng')]);
  Row(_('Phím cứu chữ'), CbRescue, ['Ctrl + Alt + Z', 'Ctrl + Shift + Z', _('Không dùng')]);
  Note(_('Quên bật bộ gõ, lỡ gõ "tieengs vieetj"? Nhấn phím cứu chữ là thành "tiếng việt". Chữ cũ hơn thì bôi đen rồi nhấn.'));
  Sec(_('Khi gõ'));
  Tick(XSuggest, _('Gợi ý chính tả, số tiền thành chữ, ngày âm lịch, địa chỉ mới (nhấn Tab để chèn)'));
  Tick(XSheet, _('Trong Excel, phím Tab vẫn sang ô bên (bấm chuột để chèn gợi ý)'));
  Tick(XSpell, _('Kiểm tra chính tả âm tiết'));
  Tick(XRestore, _('Tự trả lại phím gốc khi từ không phải tiếng Việt'));
  Tick(XFree, _('Cho gõ dấu ở cuối từ'));
  Tick(XTone, _('Đặt dấu kiểu mới: hoà, thuý (tắt: hòa, thúy)'));
  Sec(_('Ứng dụng'));
  Tick(XAuto, _('Khởi động cùng Windows'));
  Tick(XPerApp, _('Nhớ bật / tắt riêng cho từng ứng dụng'));
  Tick(XFix, _('Sửa lỗi lặp chữ ở thanh địa chỉ trình duyệt và Excel'));
  Lab(p, _('Không gõ tiếng Việt trong'), S(L), y + S(7), S(190));
  EExclude := TEdit.Create(p);
  EExclude.Parent := p;
  EExclude.Font.Size := FS(9);
  EExclude.SetBounds(S(L + 200), y, S(W0 - 60 - 200), S(34));
  EExclude.TextHint := 'game.exe, putty.exe';
  EExclude.OnChange := @ReadConf;
  Inc(y, S(44));
  Note(_('Tên tệp chương trình, cách nhau bằng dấu phẩy.'));

  { ---- Gõ tắt ---- }
  p := Page(_('Gõ tắt'));
  y := S(14);
  Tick(XMacro, _('Bật gõ tắt'));
  Note(_('Mỗi dòng một mục: chữ tắt = chữ đầy đủ. Gõ chữ tắt rồi nhấn phím cách. Dùng \n để xuống dòng.'));
  MMacro := TMemo.Create(p);
  MMacro.Parent := p;
  MMacro.Font.Size := FS(9);
  MMacro.ScrollBars := ssAutoVertical;
  MMacro.SetBounds(S(L), y, S(W0 - 60), S(360));
  MMacro.OnChange := @ReadConf;

  { ---- Bảng mã ---- }
  p := Page(_('Bảng mã'));
  y := S(16);
  cx := S(W0 - 60);
  Lab(p, _('Từ'), S(L), y + S(7), S(50));
  CbFrom := Combo(p, S(L + 56), y, S(330), [_('Tự nhận biết'), _('Unicode dựng sẵn'), _('Unicode tổ hợp'),
    'TCVN3 (ABC) – .VnTime', 'VNI Windows – VNI-Times', 'VIQR', _('UTF-8 bị lỗi hiển thị')]);
  CbFrom.ItemIndex := 0;
  CbFrom.OnChange := @ConvChange;
  Btn(p, _('Mở tệp .txt'), 'folder-open', bkLight, S(L + 400), y - S(1), @OpenTxt);
  Inc(y, S(44));
  MSrc := TMemo.Create(p);
  MSrc.Parent := p;
  MSrc.Font.Size := FS(9);
  MSrc.ScrollBars := ssAutoVertical;
  MSrc.SetBounds(S(L), y, cx, S(140));
  MSrc.OnChange := @ConvChange;
  Inc(y, S(148));
  LDetect := Lab(p, ' ', S(L), y, cx, True);
  LDetect.Height := S(36);
  Inc(y, S(40));
  Lab(p, _('Sang'), S(L), y + S(7), S(50));
  CbTo := Combo(p, S(L + 56), y, S(330), [_('Unicode dựng sẵn'), _('Unicode tổ hợp'), 'TCVN3 (ABC) – .VnTime',
    'VNI Windows – VNI-Times', 'VIQR', _('Không dấu')]);
  CbTo.ItemIndex := 0;
  CbTo.OnChange := @ConvChange;
  Btn(p, _('Sao chép'), 'copy', bkLight, S(L + 400), y - S(1), @CopyOut);
  Inc(y, S(44));
  MDst := TMemo.Create(p);
  MDst.Parent := p;
  MDst.Font.Size := FS(9);
  MDst.ReadOnly := True;
  MDst.ScrollBars := ssAutoVertical;
  MDst.SetBounds(S(L), y, cx, S(140));
  Inc(y, S(152));
  Btn(p, _('Chuyển chữ đang sao chép (clipboard)'), 'clipboard-paste', bkLight, S(L), y, @ClipConv);

  { ---- Làm sạch ---- }
  p := Page(_('Làm sạch'));
  y := S(14);
  Note(_('Dán một cột từ Excel, chọn loại dữ liệu, sao chép lại. Mỗi dòng một ô.'));
  Lab(p, _('Loại dữ liệu'), S(L), y + S(7), S(100));
  CbKind := Combo(p, S(L + 104), y, S(236), [_('Văn bản'), _('Họ tên'), _('Họ tên, tách ba cột'), _('Điện thoại: 0912 345 678'),
    _('Điện thoại: 0912345678'), _('Ngày tháng'), _('Số tiền'), _('Mã số thuế, CCCD')]);
  CbKind.ItemIndex := 0;
  CbKind.OnChange := @CleanChange;
  Lab(p, _('Dòng trùng'), S(L + 360), y + S(7), S(90));
  CbDup := Combo(p, S(L + 454), y, cx - S(454), [_('Không xét'), _('Đánh dấu'), _('Bỏ, giữ dòng đầu')]);
  CbDup.ItemIndex := 0;
  CbDup.OnChange := @CleanChange;
  Inc(y, S(42));
  XFixSpell := Chk(p, _('Sửa lỗi chính tả thường gặp'), S(L), y);
  XFixSpell.Width := S(330);
  XFixSpell.Checked := True;
  XFixSpell.OnChange := @CleanChange;
  XSort := Chk(p, _('Sắp xếp theo bảng chữ cái tiếng Việt'), S(L + 360), y);
  XSort.OnChange := @CleanChange;
  Inc(y, S(34));
  Lists(MDirty, LClean, MClean, XCleanNote, @CleanChange, @CopyClean, @OpenClean, '');

  { ---- Địa chỉ ---- }
  p := Page(_('Địa chỉ'));
  y := S(14);
  Note(_('Đổi địa chỉ trước 01/07/2025 sang địa chỉ hai cấp. Mỗi dòng một địa chỉ; dán thẳng cột từ Excel được.'));
  Lists(MOld, LAddr, MNew, XNote, @AddrChange, @CopyAddr, @OpenAddr, '12 Lê Lợi, P. Bến Nghé, Q.1, TP.HCM');   // {noi18n}
  Note(_('Phường, xã cũ bị chia cho nhiều nơi: tVKey điền nơi nhận phần lớn và ghi các nơi còn lại để bạn xem.'));

  { ---- Giới thiệu ---- }
  p := Page(_('Giới thiệu'));
  y := S(16);
  Note(Format(_('tVKey %s · Windows · bản thử nghiệm'), [AppVersion]), False);
  Note(_('Bộ gõ tiếng Việt của tinsoftware: gọn, chạy ngay, không cần cài.'), False);
  b := Btn(p, 'tinsoftware.net', 'external-link', bkLight, S(L), y, @SiteClick);
  y := b.Top + b.Height + S(4);
  Sec(_('Quyền riêng tư'));
  Note(_('tVKey không ghi lại và không gửi phím bạn gõ đi đâu. Dòng đang gõ chỉ nằm trong bộ nhớ và bị xoá khi bạn chuyển chỗ gõ.'), False);
  Note(_('Ô mật khẩu chuẩn của Windows: phím đi thẳng. Ô mật khẩu trong trình duyệt không nhận ra được, hãy tắt tiếng Việt khi gõ.'), False);
  Note(Format(_('Cài đặt lưu ở: %s'), [DataDir]), False);
  Sec(_('Giới hạn'));
  Note(_('Không gõ được vào cửa sổ đang chạy quyền quản trị, trừ khi tVKey cũng chạy quyền đó.'), False);
  Note(_('Đừng bật cùng lúc với bộ gõ khác như UniKey, EVKey hay bàn phím tiếng Việt của Windows.'), False);
  Sec(_('Giấy phép'));
  Note('Chakra Petch, Exo 2: SIL Open Font License 1.1 · Lucide: ISC');

  Pages.ActivePageIndex := 0;
end;

procedure TMainForm.BuildTray;

  function Item(Parent_: TMenuItem; const T: string; H: TNotifyEvent; Tag_: Integer = 0): TMenuItem;
  begin
    Result := TMenuItem.Create(TrayMenu);
    Result.Caption := T;
    Result.OnClick := H;
    Result.Tag := Tag_;
    Parent_.Add(Result);
  end;

const
  M: array[0..3] of string = ('Telex', 'Simple Telex', 'VNI', 'VIQR');
var
  i: Integer;
begin
  TrayMenu := TPopupMenu.Create(Self);
  Item(TrayMenu.Items, _('Gõ tiếng Việt'), @ToggleClick);
  Item(TrayMenu.Items, '-', nil);
  for i := 0 to 3 do
    Item(TrayMenu.Items, M[i], @MethodMenu, i).RadioItem := True;
  Item(TrayMenu.Items, '-', nil);
  Item(TrayMenu.Items, _('Chuyển bảng mã'), @OpenConvert);
  Item(TrayMenu.Items, _('Làm sạch dữ liệu'), @OpenCleaner);
  Item(TrayMenu.Items, _('Đổi địa chỉ cũ sang mới'), @OpenAddress);
  Item(TrayMenu.Items, _('Cài đặt'), @OpenClick);
  Item(TrayMenu.Items, '-', nil);
  Item(TrayMenu.Items, _('Thoát tVKey'), @QuitClick);
  Tray := TTrayIcon.Create(Self);
  Tray.PopUpMenu := TrayMenu;
  Tray.OnClick := @TrayClick;
  Tray.OnDblClick := @OpenClick;
end;

{ ===== cài đặt ===== }

procedure TMainForm.ShowConf;
begin
  FLoading := True;
  try
    CbMethod.ItemIndex := C.Method;
    CbToggle.ItemIndex := C.HotToggle;
    CbRescue.ItemIndex := C.HotRescue;
    XTone.Checked := C.ModernTone;
    XSpell.Checked := C.SpellCheck;
    XRestore.Checked := C.Restore;
    XFree.Checked := C.FreeMarking;
    XSuggest.Checked := C.Suggest;
    XSheet.Checked := C.SheetTab;
    XFix.Checked := C.FixAuto;
    XPerApp.Checked := C.PerApp;
    XAuto.Checked := AutoStart;
    XMacro.Checked := C.MacroOn;
    MMacro.Text := C.Macros;
    EExclude.Text := C.Exclude;
  finally
    FLoading := False;
  end;
  ConvChange(nil);
  ShowState;
end;

procedure TMainForm.ReadConf(Sender: TObject);
begin
  if FLoading then
    Exit;
  if Sender = XAuto then
  begin
    SetAutoStart(XAuto.Checked);
    Exit;
  end;
  C.Method := Max(0, CbMethod.ItemIndex);
  C.HotToggle := Max(0, CbToggle.ItemIndex);
  C.HotRescue := Max(0, CbRescue.ItemIndex);
  C.ModernTone := XTone.Checked;
  C.SpellCheck := XSpell.Checked;
  C.Restore := XRestore.Checked;
  C.FreeMarking := XFree.Checked;
  C.Suggest := XSuggest.Checked;
  C.SheetTab := XSheet.Checked;
  C.FixAuto := XFix.Checked;
  C.PerApp := XPerApp.Checked;
  C.MacroOn := XMacro.Checked;
  C.Macros := MMacro.Text;
  C.Exclude := EExclude.Text;
  ShowState;
  SaveTimer.Enabled := False;
  SaveTimer.Enabled := True;       // gõ xong mới áp dụng và lưu
end;

procedure TMainForm.DoSave(Sender: TObject);
begin
  SaveTimer.Enabled := False;
  C.Enabled := HookWanted;
  HookApply(C);
  if not SaveConf(C) then
    Balloon(Format(_('Không lưu được cài đặt vào %s'), [DataDir]));
end;

procedure TMainForm.ShowState;
const
  M: array[0..3] of string = ('Telex', 'Simple Telex', 'VNI', 'VIQR');
  HK: array[0..2] of string = ('Ctrl + Shift', 'Alt + Z', '');
var
  on_: Boolean;
  i: Integer;
begin
  on_ := HookEnabled;
  if HookWanted then
  begin
    BState.Caption := _('Đang gõ tiếng Việt');
    BState.Icon := 'check';
    BState.Kind := bkOk;
  end
  else
  begin
    BState.Caption := _('Đang tắt tiếng Việt');
    BState.Icon := 'power';
    BState.Kind := bkDark;
  end;
  BState.FitWidth;
  if C.HotToggle < 2 then
    LState.Caption := Format(_('Bấm nút hoặc nhấn %s để đổi.'), [HK[C.HotToggle]])
  else
    LState.Caption := _('Bấm nút hoặc biểu tượng ở khay để đổi.');
  LState.Left := BState.Left + BState.Width + S(14);
  if Tray = nil then
    Exit;
  if on_ then
    Tray.Icon.Assign(IcoV)
  else
    Tray.Icon.Assign(IcoE);
  if HookWanted then
    Tray.Hint := AppName + ' – ' + M[C.Method]
  else
    Tray.Hint := AppName + ' – ' + _('đang tắt');
  TrayMenu.Items[0].Checked := HookWanted;
  for i := 0 to 3 do
    TrayMenu.Items[2 + i].Checked := i = C.Method;
end;

procedure TMainForm.MethodMenu(Sender: TObject);
begin
  CbMethod.ItemIndex := TMenuItem(Sender).Tag;
  ReadConf(CbMethod);
end;

procedure TMainForm.ToggleClick(Sender: TObject);
begin
  HookToggle;
  {$IFNDEF WINDOWS}ShowState;{$ENDIF}
end;

procedure TMainForm.TrayClick(Sender: TObject);
begin
  HookToggle;
end;

{ ===== cửa sổ ===== }

procedure TMainForm.OpenWindow;
begin
  Show;
  if WindowState = wsMinimized then
    WindowState := wsNormal;
  Application.BringToFront;
  BringToFront;
  Tabs.Sync;
end;

procedure TMainForm.OpenClick(Sender: TObject);
begin
  if Sender = Tray then
    HookToggle;                  // bấm đúp = 1 lần bấm đã đổi trạng thái → trả lại
  OpenWindow;
end;

procedure TMainForm.OpenConvert(Sender: TObject);
begin
  Pages.ActivePageIndex := 2;
  OpenWindow;
end;

procedure TMainForm.OpenCleaner(Sender: TObject);
begin
  Pages.ActivePageIndex := 3;
  OpenWindow;
end;

procedure TMainForm.OpenAddress(Sender: TObject);
begin
  Pages.ActivePageIndex := 4;
  OpenWindow;
end;

procedure TMainForm.AboutClick(Sender: TObject);
begin
  Pages.ActivePageIndex := 5;
  Tabs.Sync;
end;

procedure TMainForm.SiteClick(Sender: TObject);
begin
  OpenURL(DeveloperUrl);
end;

procedure TMainForm.DoClose(var A: TCloseAction);
begin
  if FQuit then
  begin
    inherited DoClose(A);
    Exit;
  end;
  A := caHide;
  if not FTold then
    Balloon(_('tVKey vẫn chạy ở khay hệ thống. Chuột phải vào biểu tượng để thoát.'));
  FTold := True;
end;

procedure TMainForm.QuitClick(Sender: TObject);
begin
  FQuit := True;
  if SaveTimer.Enabled then
    DoSave(nil);
  Tray.Visible := False;
  Application.Terminate;
end;

procedure TMainForm.LangClick(Sender: TObject);
var
  i: Integer;
begin
  if IsVi then
    C.Lang := 'en'
  else
    C.Lang := 'vi';
  I18nInit(C.Lang);
  TranslateLclStrings;
  C.Enabled := HookWanted;
  SaveConf(C);
  i := Pages.ActivePageIndex;
  // dựng lại giao diện theo ngôn ngữ mới, sau khi sự kiện bấm nút đã xong
  Application.QueueAsyncCall(@Event, 100 + i);
end;

procedure TMainForm.Balloon(const S: string);
begin
  Tray.BalloonTitle := AppName;
  Tray.BalloonHint := S;
  Tray.ShowBalloonHint;
end;

procedure TMainForm.Event(Data: PtrInt);
begin
  if Data >= 100 then
  begin
    FreeAndNil(Tabs);
    FreeAndNil(Pages);
    FreeAndNil(Head);
    FreeAndNil(Tray);
    FreeAndNil(TrayMenu);
    Build;
    BuildTray;
    ShowConf;
    Tray.Visible := True;
    Pages.ActivePageIndex := Data - 100;
    Tabs.Sync;
    Exit;
  end;
  case THookEvent(Data) of
    heState:
      begin
        ShowState;
        if C.Enabled <> HookWanted then
        begin
          C.Enabled := HookWanted;
          SaveTimer.Enabled := False;
          SaveConf(C);
        end;
      end;
    heHints: HintForm.ShowHints(HookHints);
    heShowWindow: OpenWindow;
    heRescueSelection:
      begin
        RescueStep := 0;
        RescueTry := 0;
        RescueTimer.Enabled := True;
      end;
  end;
end;

{ ===== cứu chữ ở vùng đang chọn: chép → sửa → dán → trả lại clipboard ===== }

procedure TMainForm.RescueTick(Sender: TObject);
{$IFDEF WINDOWS}
const
  Seq: DWORD = 0;
var
  s, r: string;
begin
  try
    case RescueStep of
      0:
        begin
          RescueHadText := Clipboard.HasFormat(Clipbrd.CF_Text);
          if (not RescueHadText) and (CountClipboardFormats > 0) then
          begin
            RescueTimer.Enabled := False;
            Balloon(_('Clipboard đang giữ ảnh hoặc tệp nên tVKey không cứu chữ ở vùng chọn, để khỏi làm mất.'));
            Exit;
          end;
          RescueOld := '';
          if RescueHadText then
            RescueOld := Clipboard.AsText;
          Seq := GetClipboardSequenceNumber;
          SendCtrl(Ord('C'));
          RescueStep := 1;
        end;
      1:
        begin
          Inc(RescueTry);
          if GetClipboardSequenceNumber = Seq then
          begin
            if RescueTry > 15 then
              RescueTimer.Enabled := False;      // không có gì được chọn
            Exit;
          end;
          s := Clipboard.AsText;
          Core.SetOpt(OPT_METHOD, C.Method);
          Core.SetOpt(OPT_MODERN_TONE, Ord(C.ModernTone));
          r := Core.Rescue(s);
          if (s <> '') and (r <> s) then
          begin
            Clipboard.AsText := r;
            SendCtrl(Ord('V'));
          end;
          if not HookWanted then
            HookToggle;
          RescueTry := 0;
          RescueStep := 2;
        end;
      2:
        begin
          Inc(RescueTry);
          if RescueTry < 12 then                 // chờ ứng dụng dán xong
            Exit;
          RescueTimer.Enabled := False;
          if RescueHadText then
            Clipboard.AsText := RescueOld
          else
            Clipboard.Clear;
        end;
    end;
  except
    // clipboard đang bị ứng dụng khác giữ: thử lại ở nhịp sau, quá lâu thì thôi
    Inc(RescueTry);
    if RescueTry > 40 then
      RescueTimer.Enabled := False;
  end;
end;
{$ELSE}
begin
  RescueTimer.Enabled := False;
end;
{$ENDIF}

{ ===== bảng mã ===== }

procedure TMainForm.ConvChange(Sender: TObject);
const
  FromId: array[1..6] of Integer = (CS_UNICODE, CS_DECOMPOSED, CS_TCVN3, CS_VNI, CS_VIQR, CS_MOJIBAKE);
  ToId: array[0..5] of Integer = (CS_UNICODE, CS_DECOMPOSED, CS_TCVN3, CS_VNI, CS_VIQR, CS_PLAIN);
var
  src, note: string;
  f, t: Integer;
begin
  src := MSrc.Text;
  if src = '' then
  begin
    MDst.Text := '';
    LDetect.Caption := _('Dán văn bản vào ô trên.');
    Exit;
  end;
  note := '';
  if CbFrom.ItemIndex <= 0 then
  begin
    f := DetectCharset(src);
    note := Format(_('Nhận ra: %s.'), [CbFrom.Items[f + 1]]) + ' ';
  end
  else
    f := FromId[CbFrom.ItemIndex];
  t := ToId[Max(0, CbTo.ItemIndex)];
  MDst.Text := Core.Convert(src, f, t);
  if (t = CS_TCVN3) and (Core.Convert(MDst.Text, CS_TCVN3, CS_UNICODE) <> Core.Convert(src, f, CS_UNICODE)) then
    note := note + _('TCVN3 không lưu được chữ hoa có dấu thanh; muốn hiện hoa hãy dùng phông .VnTimeH.');
  LDetect.Caption := note;
end;

{ Đọc tệp chữ người dùng chọn, trả về UTF-8. }
function TMainForm.ReadTxt(const Filter: string; out S: string): Boolean;
var
  d: TOpenDialog;
  f: TFileStream;
begin
  Result := False;
  S := '';
  d := TOpenDialog.Create(Self);
  try
    d.Filter := Filter + '|' + _('Mọi tệp') + '|*.*';
    if not d.Execute then
      Exit;
    try
      f := TFileStream.Create(d.FileName, fmOpenRead or fmShareDenyNone);
      try
        if f.Size > 5 * 1024 * 1024 then
          raise Exception.Create(_('Tệp lớn hơn 5 MB.'));
        SetLength(S, f.Size);
        if S <> '' then
          f.ReadBuffer(S[1], Length(S));
      finally
        f.Free;
      end;
      if Copy(S, 1, 3) = #$EF#$BB#$BF then
        System.Delete(S, 1, 3)
      else if Copy(S, 1, 2) = #$FF#$FE then
        S := UCS2LEToUTF8(Copy(S, 3, MaxInt))
      else if FindInvalidUTF8Codepoint(PChar(S), Length(S)) >= 0 then
        S := CP1252ToUTF8(S);        // tệp cũ: đọc từng byte, bộ chuyển mã lo phần còn lại
      Result := True;
    except
      on E: Exception do
        MessageDlg(AppName, _('Không mở được tệp.') + LineEnding + E.Message, mtError, [mbOK], 0);
    end;
  finally
    d.Free;
  end;
end;

procedure TMainForm.OpenTxt(Sender: TObject);
var
  t: string;
begin
  if not ReadTxt(_('Tệp văn bản') + '|*.txt', t) then
    Exit;
  CbFrom.ItemIndex := 0;
  MSrc.Text := t;
  ConvChange(nil);
end;

procedure TMainForm.CopyOut(Sender: TObject);
begin
  Clipboard.AsText := MDst.Text;
end;

procedure TMainForm.ClipConv(Sender: TObject);
begin
  MSrc.Text := Clipboard.AsText;
  ConvChange(nil);
  if MDst.Text <> '' then
    Clipboard.AsText := MDst.Text;
end;

{ ===== danh sách: địa chỉ, làm sạch ===== }

{ Raw: mỗi dòng "trạng thái TAB chữ TAB ghi chú"; chữ có thể chứa TAB }
procedure TMainForm.ShowLines(const Raw, Empty, Sum: string; Dst: TMemo; L: TLabel; Notes: Boolean);
var
  src, res: TStringList;
  n: array[0..4] of Integer;
  i, k, a, z: Integer;
  t: string;
begin
  src := TStringList.Create;
  res := TStringList.Create;
  try
    src.Text := Raw;
    FillChar(n, SizeOf(n), 0);
    for i := 0 to src.Count - 1 do
    begin
      t := src[i];
      a := Pos(#9, t);
      z := LastDelimiter(#9, t);
      k := EnsureRange(StrToIntDef(Copy(t, 1, a - 1), 0), 0, 4);
      Inc(n[k]);
      if Notes and (z < Length(t)) then
        res.Add(Copy(t, a + 1, MaxInt))
      else
        res.Add(Copy(t, a + 1, z - a - 1));
    end;
    Dst.Text := res.Text;
    if n[1] + n[2] + n[3] + n[4] = 0 then
      L.Caption := Empty
    else
      L.Caption := Format(Sum, [n[1], n[2], n[3], n[4]]);
  finally
    src.Free;
    res.Free;
  end;
end;

{ Danh sách dài thì chờ ngừng gõ mới tính, để ô nhập không bị khựng }
procedure TMainForm.Later(Sender: TObject);
begin
  ListTimer.Enabled := False;
  ListTimer.Tag := Ord(Sender = MOld);
  if TMemo(Sender).GetTextLen > 20000 then
    ListTimer.Enabled := True
  else
    ListTick(nil);
end;

procedure TMainForm.ListTick(Sender: TObject);
begin
  ListTimer.Enabled := False;
  if ListTimer.Tag = 1 then
    AddrChange(nil)
  else
    CleanChange(nil);
end;

procedure TMainForm.CleanChange(Sender: TObject);
var
  f: LongWord;
begin
  if MClean = nil then
    Exit;                          // đang dựng giao diện
  XFixSpell.Enabled := CbKind.ItemIndex <= 0;
  f := Max(0, CbDup.ItemIndex);
  if XSort.Checked then
    f := f or 4;
  if XFixSpell.Checked then
    f := f or 8;
  ShowLines(Core.Clean(MDirty.Text, Max(0, CbKind.ItemIndex), f), _('Dán dữ liệu vào ô trên.'),
    _('Đã sửa %d · cần xem lại %d · vốn đã sạch %d · chưa xử lý được %d'), MClean, LClean, XCleanNote.Checked);
end;

procedure TMainForm.OpenClean(Sender: TObject);
var
  t: string;
begin
  if ReadTxt(_('Tệp văn bản') + '|*.txt;*.csv', t) then
    MDirty.Text := t;
end;

procedure TMainForm.CopyClean(Sender: TObject);
begin
  if ListTimer.Enabled then
    ListTick(nil);               // vừa dán xong đã bấm chép
  Clipboard.AsText := MClean.Text;
end;

procedure TMainForm.AddrChange(Sender: TObject);
begin
  ShowLines(Core.Address(MOld.Text), _('Dán địa chỉ vào ô trên.'),
    _('Đã đổi %d · cần xem lại %d · vốn đã mới %d · chưa đổi được %d'), MNew, LAddr, XNote.Checked);
end;

procedure TMainForm.OpenAddr(Sender: TObject);
var
  t: string;
begin
  if ReadTxt(_('Tệp văn bản') + '|*.txt;*.csv', t) then
    MOld.Text := t;
end;

procedure TMainForm.CopyAddr(Sender: TObject);
begin
  if ListTimer.Enabled then
    ListTick(nil);
  Clipboard.AsText := MNew.Text;
end;

function TMainForm.Start(Hidden: Boolean): Boolean;
begin
  Result := HookStart(C, @OnHook);
  AddrChange(nil);
  CleanChange(nil);
  ShowState;
  Tray.Visible := True;
  Pages.ActivePageIndex := EnsureRange(StrToIntDef(SysUtils.GetEnvironmentVariable('TVK_PAGE'), 0), 0, 5);   // chụp ảnh kiểm thử
  if not Hidden then
    OpenWindow;
end;

end.
