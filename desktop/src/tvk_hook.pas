{ tVKey – móc bàn phím và gửi chữ (Windows). Chạy ở luồng riêng để cửa sổ cài đặt có bận cũng không làm chậm phím.

  Luật: không ghi, không gửi phím gõ đi đâu. "Dòng đang gõ" (FLine) chỉ ở trong bộ nhớ, tối đa 200 ký tự, xoá ngay khi
  bấm chuột, di chuyển con trỏ, đổi ô nhập hoặc đổi ứng dụng. Ô mật khẩu chuẩn của Windows: phím đi thẳng, không giữ lại gì. }
unit tvk_hook;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tvk_core, tvk_conf;

type
  THookEvent = (heState, heHints, heRescueSelection, heShowWindow);
  { gọi ở luồng móc phím – nơi nhận phải tự chuyển về luồng giao diện }
  THookNotify = procedure(E: THookEvent);

function HookStart(const C: TConf; Notify: THookNotify): Boolean;
procedure HookStop;
procedure HookApply(const C: TConf);
procedure HookToggle;
{ chọn gợi ý thứ I (bấm chuột) }
procedure HookAccept(I: Integer);
{ đang gõ tiếng Việt được ở ứng dụng hiện tại }
function HookEnabled: Boolean;
{ người dùng đang bật tiếng Việt (kể cả khi ứng dụng hiện tại bị loại trừ) }
function HookWanted: Boolean;
{ bản chép an toàn của danh sách gợi ý đang hiện }
function HookHints: THints;
{ phím Tab có chèn gợi ý ở ứng dụng hiện tại không (bảng tính: Tab để sang ô bên) }
function HookTab: Boolean;
{ cửa sổ gợi ý: bấm vào đây không tính là rời chỗ gõ }
procedure HookSetHintWindow(H: PtrUInt);
{ gửi Ctrl + phím (chép, dán) mà bộ gõ không xử lý lại }
procedure SendCtrl(Vk: Word);
{ đã có tVKey đang chạy → nhờ phiên đó mở cửa sổ }
function ShowRunning: Boolean;

implementation

{$IFDEF WINDOWS}
uses
  Windows, Messages, syncobjs;

const
  TAG = PtrUInt($74564B31);     // "tVK1" – phím do chính tVKey gửi
  WM_CONF = WM_APP + 1;
  WM_TOGGLE = WM_APP + 2;
  WM_SUGGEST = WM_APP + 3;
  WM_ACCEPT = WM_APP + 4;
  WM_RESCUE = WM_APP + 5;
  WM_SHOWAPP = WM_APP + 6;
  WND_TITLE = 'tVKey.hook.window';
  MAX_LINE = 200;
  LLKHF_EXTENDED = 1;
  VK_PACKET_ = $E7;
  { ứng dụng tự điền tiếp chữ rồi bôi đen: phím xoá đầu tiên chỉ xoá phần bôi đen }
  AUTOFILL: array[0..9] of string = ('chrome.exe', 'msedge.exe', 'firefox.exe', 'brave.exe', 'opera.exe', 'vivaldi.exe',
    'browser.exe', 'coccoc.exe', 'iexplore.exe', 'excel.exe');
  SHEETS = ',excel.exe,et.exe,';     // Microsoft Excel, WPS Spreadsheets

type
  TKbd = record
    vkCode, scanCode, flags, time: DWORD;
    dwExtraInfo: PtrUInt;
  end;
  PKbd = ^TKbd;

  TMouseLL = record
    pt: TPoint;
    mouseData, flags, time: DWORD;
    dwExtraInfo: PtrUInt;
  end;
  PMouseLL = ^TMouseLL;

  TGuiInfo = record
    cbSize, flags: DWORD;
    hwndActive, hwndFocus, hwndCapture, hwndMenuOwner, hwndMoveSize, hwndCaret: HWND;
    rcCaret: TRect;
  end;

  { INPUT của Win32 (bản khai báo sẵn của FPC thiếu phần căn lề trên 64-bit ở vài phiên bản) }
  TIn = packed record
    typ: DWORD;
    {$IFDEF CPU64}pad1: DWORD;{$ENDIF}
    wVk, wScan: Word;
    dwFlags, time: DWORD;
    {$IFDEF CPU64}pad2: DWORD;{$ENDIF}
    extra: PtrUInt;
    pad3: array[0..7] of Byte;
  end;

  { THookThread }

  THookThread = class(TThread)
  private
    FCore: TCore;
    FConf: TConf;
    FOn, FExcluded, FPassword, FFix, FArmed, FRescueWait: Boolean;
    FApp: string;
    FFg, FFocus: HWND;
    FLine: UnicodeString;
    FHintLine: UnicodeString;     // dòng chữ lúc tính gợi ý; đã gõ thêm thì gợi ý hết hiệu lực
    FAppState: TStringList;
    FKb, FMs: HHOOK;
    function ToChar(const K: TKbd; Tid: DWORD): UnicodeString;
    function Bypass(Tid: DWORD): Boolean;
    procedure ForeignInput;
    procedure CheckFocus;
    procedure Forget;
    procedure LineEdit(Del: Integer; const Ins: UnicodeString);
    procedure Send(Del: Integer; const Ins: UnicodeString; Resend: Boolean; const K: TKbd);
    function Apply(const E: TEditCmd; const K: TKbd; Typed: WideChar): Boolean;
    function KeyDown(const K: TKbd): Boolean;
    procedure KeyUp(const K: TKbd);
    procedure SetOn(V: Boolean);
    procedure Configure;
    procedure Suggest;
    procedure DropHints;
    procedure Accept(I: Integer);
    procedure Rescue;
    procedure Hook;
  protected
    procedure Execute; override;
  end;

var
  T: THookThread = nil;
  Cs: TCriticalSection;
  GNotify: THookNotify = nil;
  GPending: TConf;
  GOn: Boolean = False;
  GWant: Boolean = False;
  GHints: THints = nil;
  GHintWnd: HWND = 0;
  GTab: Boolean = True;
  GReady: PRTLEvent;
  GOk: Boolean = False;

function SendInputRaw(n: UINT; p: Pointer; cb: LongInt): UINT; stdcall; external 'user32.dll' name 'SendInput';
function GetGuiInfo(tid: DWORD; var gi: TGuiInfo): BOOL; stdcall; external 'user32.dll' name 'GetGUIThreadInfo';
function ToUni(vk, sc: UINT; st: PByte; buf: PWideChar; n: LongInt; fl: UINT; kl: HKL): LongInt; stdcall;
  external 'user32.dll' name 'ToUnicodeEx';
function QueryImageName(p: THandle; fl: DWORD; buf: PWideChar; var n: DWORD): BOOL; stdcall;
  external 'kernel32.dll' name 'QueryFullProcessImageNameW';
function WinEventHook(a, b: DWORD; m: HMODULE; f: Pointer; pid, tid, fl: DWORD): THandle; stdcall;
  external 'user32.dll' name 'SetWinEventHook';
function GetAncestor(h: HWND; fl: UINT): HWND; stdcall; external 'user32.dll';
function AllowSetForegroundWindow(pid: DWORD): BOOL; stdcall; external 'user32.dll';
function WinEventUnhook(h: THandle): BOOL; stdcall; external 'user32.dll' name 'UnhookWinEvent';

function Down(Vk: Integer): Boolean;
begin
  Result := GetAsyncKeyState(Vk) < 0;
end;

function Kb(Vk, Scan: Word; Flags: DWORD): TIn;
begin
  Result := Default(TIn);
  Result.typ := 1;
  Result.wVk := Vk;
  Result.wScan := Scan;
  Result.dwFlags := Flags;
  Result.extra := TAG;
end;

procedure SendAll(var A: array of TIn; N: Integer);
begin
  if N > 0 then
    SendInputRaw(N, @A[0], SizeOf(TIn));
end;

procedure SendCtrl(Vk: Word);
var
  a: array[0..3] of TIn;
begin
  a[0] := Kb(VK_CONTROL, MapVirtualKey(VK_CONTROL, 0), 0);
  a[1] := Kb(Vk, MapVirtualKey(Vk, 0), 0);
  a[2] := Kb(Vk, MapVirtualKey(Vk, 0), KEYEVENTF_KEYUP);
  a[3] := Kb(VK_CONTROL, MapVirtualKey(VK_CONTROL, 0), KEYEVENTF_KEYUP);
  SendAll(a, 4);
end;

{ Nuốt tổ hợp có Alt / Win thì Windows tưởng chỉ bấm mỗi Alt / Win và mở menu – chen một phím vô nghĩa để tránh. }
procedure MaskMenu;
var
  a: array[0..1] of TIn;
begin
  a[0] := Kb($E8, 0, 0);
  a[1] := Kb($E8, 0, KEYEVENTF_KEYUP);
  SendAll(a, 2);
end;

procedure Tell(E: THookEvent);
begin
  if Assigned(GNotify) then
    GNotify(E);
end;

function ExeOf(H: HWND): string;
var
  pid, n: DWORD;
  p: THandle;
  buf: array[0..1023] of WideChar;
begin
  Result := '';
  pid := 0;
  GetWindowThreadProcessId(H, @pid);
  p := OpenProcess($1000 {PROCESS_QUERY_LIMITED_INFORMATION}, False, pid);
  if p = 0 then
    Exit;
  n := Length(buf);
  if QueryImageName(p, 0, @buf[0], n) then
    Result := LowerCase(ExtractFileName(UTF8Encode(UnicodeString(PWideChar(@buf[0])))));
  CloseHandle(p);
end;

{ ===== THookThread ===== }

procedure THookThread.LineEdit(Del: Integer; const Ins: UnicodeString);
var
  n: Integer;
begin
  while (Del > 0) and (FLine <> '') do
  begin
    n := Length(FLine);
    if (n > 1) and (FLine[n] >= #$DC00) and (FLine[n] <= #$DFFF) then
      Dec(n);
    SetLength(FLine, n - 1);
    Dec(Del);
  end;
  FLine := FLine + Ins;
  if Length(FLine) > MAX_LINE then
    System.Delete(FLine, 1, Length(FLine) - MAX_LINE);
end;

procedure THookThread.DropHints;
var
  had: Boolean;
begin
  Cs.Enter;
  had := Length(GHints) > 0;
  GHints := nil;
  Cs.Leave;
  if had then
    Tell(heHints);
end;

{ con trỏ đã rời chỗ đang gõ: quên hết }
procedure THookThread.Forget;
begin
  FCore.Reset;
  FLine := '';
  DropHints;
end;

{ ứng dụng / ô nhập đang có tiêu điểm }
procedure THookThread.CheckFocus;
var
  fg, fc: HWND;
  gi: TGuiInfo;
  i: Integer;
  cls: array[0..63] of WideChar;
  name: UnicodeString;
  was: Boolean;
begin
  fg := GetForegroundWindow;
  gi := Default(TGuiInfo);
  gi.cbSize := SizeOf(gi);
  fc := 0;
  if GetGuiInfo(GetWindowThreadProcessId(fg, nil), gi) then
    fc := gi.hwndFocus;
  if (fg = FFg) and (fc = FFocus) then
    Exit;
  Forget;
  FFocus := fc;
  FPassword := False;
  if fc <> 0 then
  begin
    cls[0] := #0;
    GetClassNameW(fc, cls, Length(cls));
    name := UpperCase(UnicodeString(PWideChar(@cls[0])));
    FPassword := (Pos(UnicodeString('EDIT'), name) > 0) and (GetWindowLongW(fc, GWL_STYLE) and ES_PASSWORD <> 0);
  end;
  if fg = FFg then
    Exit;
  FFg := fg;
  FApp := ExeOf(fg);
  FFix := False;
  for i := 0 to High(AUTOFILL) do
    FFix := FFix or (AUTOFILL[i] = FApp);
  GTab := not FConf.SheetTab or (FApp = '') or (Pos(',' + FApp + ',', SHEETS) = 0);
  was := FExcluded;
  FExcluded := (FApp <> '') and (Pos(',' + FApp + ',', ',' + StringReplace(LowerCase(FConf.Exclude), ' ', '', [rfReplaceAll]) + ',') > 0);
  if FConf.PerApp and (FApp <> '') then
  begin
    i := FAppState.IndexOfName(FApp);
    if i >= 0 then
      SetOn(FAppState.ValueFromIndex[i] = '1');
  end;
  if was <> FExcluded then
    SetOn(FOn);
end;

procedure THookThread.SetOn(V: Boolean);
var
  eff: Boolean;
begin
  FOn := V;
  if FConf.PerApp and (FApp <> '') then
    FAppState.Values[FApp] := IntToStr(Ord(V));
  FCore.Reset;
  DropHints;
  eff := V and not FExcluded;
  if (GOn <> eff) or (GWant <> V) then
  begin
    GOn := eff;
    GWant := V;
    Tell(heState);
  end;
end;

procedure THookThread.Configure;
var
  first: Boolean;
begin
  first := FAppState = nil;
  if first then
    FAppState := TStringList.Create;
  Cs.Enter;
  FConf := GPending;
  UniqueString(FConf.Macros);
  UniqueString(FConf.Exclude);
  Cs.Leave;
  FCore.SetOpt(OPT_METHOD, FConf.Method);
  FCore.SetOpt(OPT_MODERN_TONE, Ord(FConf.ModernTone));
  FCore.SetOpt(OPT_SPELL_CHECK, Ord(FConf.SpellCheck));
  FCore.SetOpt(OPT_RESTORE_INVALID, Ord(FConf.Restore));
  FCore.SetOpt(OPT_FREE_MARKING, Ord(FConf.FreeMarking));
  FCore.SetOpt(OPT_MACROS, Ord(FConf.MacroOn));
  FCore.SetMacros(FConf.Macros);
  if first then
    FOn := FConf.Enabled;
  FFg := 0;          // tính lại loại trừ
  Forget;
  SetOn(FOn);
end;

{ Bộ gõ Trung / Nhật / Hàn đang được chọn thì nhường }
function THookThread.Bypass(Tid: DWORD): Boolean;
begin
  Result := (PtrUInt(GetKeyboardLayout(Tid)) and $3FF) in [$04, $11, $12];
end;

function THookThread.ToChar(const K: TKbd; Tid: DWORD): UnicodeString;
var
  st: array[0..255] of Byte;
  buf: array[0..7] of WideChar;
  n: Integer;
begin
  Result := '';
  if K.vkCode = VK_PACKET_ then
    Exit;
  FillChar(st, SizeOf(st), 0);
  if Down(VK_SHIFT) then
    st[VK_SHIFT] := $80;
  if GetKeyState(VK_CAPITAL) and 1 <> 0 then
    st[VK_CAPITAL] := 1;
  // cờ 4: không đụng tới trạng thái phím chết của hệ thống (Windows 10 1607 trở lên)
  n := ToUni(K.vkCode, K.scanCode, @st[0], @buf[0], Length(buf), 4, GetKeyboardLayout(Tid));
  if (n = 1) and (buf[0] >= #32) and (buf[0] <> #127) then
    Result := buf[0];
end;

procedure THookThread.Send(Del: Integer; const Ins: UnicodeString; Resend: Boolean; const K: TKbd);
var
  a: array of TIn;
  n, i: Integer;
  bs: Word;
  ext: DWORD;

  procedure Put(const X: TIn);
  begin
    a[n] := X;
    Inc(n);
  end;

begin
  SetLength(a, (Del + 1 + Length(Ins) + 2) * 2);
  n := 0;
  bs := MapVirtualKey(VK_BACK, 0);
  if (Del > 0) and FFix and FConf.FixAuto then
  begin
    // gõ một ký tự tạm để ứng dụng bỏ phần tự điền, rồi xoá luôn ký tự đó
    Put(Kb(0, $202F, KEYEVENTF_UNICODE));
    Put(Kb(0, $202F, KEYEVENTF_UNICODE or KEYEVENTF_KEYUP));
    Inc(Del);
  end;
  for i := 1 to Del do
  begin
    Put(Kb(VK_BACK, bs, 0));
    Put(Kb(VK_BACK, bs, KEYEVENTF_KEYUP));
  end;
  for i := 1 to Length(Ins) do
    if Ins[i] = #10 then
    begin
      Put(Kb(VK_RETURN, MapVirtualKey(VK_RETURN, 0), 0));
      Put(Kb(VK_RETURN, MapVirtualKey(VK_RETURN, 0), KEYEVENTF_KEYUP));
    end
    else
    begin
      Put(Kb(0, Ord(Ins[i]), KEYEVENTF_UNICODE));
      Put(Kb(0, Ord(Ins[i]), KEYEVENTF_UNICODE or KEYEVENTF_KEYUP));
    end;
  if Resend then
  begin
    ext := 0;
    if K.flags and LLKHF_EXTENDED <> 0 then
      ext := KEYEVENTF_EXTENDEDKEY;
    Put(Kb(K.vkCode, K.scanCode, ext));     // phím nhả thật sẽ tới sau
  end;
  SendAll(a, n);
end;

{ True = nuốt phím gốc }
function THookThread.Apply(const E: TEditCmd; const K: TKbd; Typed: WideChar): Boolean;
var
  ins: UnicodeString;
begin
  Result := False;
  if (E.Del > 0) or (E.Ins <> '') then
  begin
    ins := UTF8Decode(E.Ins);
    LineEdit(E.Del, ins);
    Send(E.Del, ins, E.Pass, K);
    Result := True;
  end
  else if not E.Pass then
    Result := True;
  if E.Pass and (Typed <> #0) then
    LineEdit(0, Typed);
end;

function THookThread.KeyDown(const K: TKbd): Boolean;
var
  ctrl, alt, shift, win, on_: Boolean;
  tid: DWORD;
  c: UnicodeString;
  cnt: Integer;
begin
  Result := False;
  ctrl := Down(VK_CONTROL);
  alt := Down(VK_MENU);
  shift := Down(VK_SHIFT);
  win := Down(VK_LWIN) or Down(VK_RWIN);
  case K.vkCode of
    VK_CONTROL, VK_LCONTROL, VK_RCONTROL, VK_SHIFT, VK_LSHIFT, VK_RSHIFT:
      begin
        ctrl := ctrl or (K.vkCode in [VK_CONTROL, VK_LCONTROL, VK_RCONTROL]);
        shift := shift or (K.vkCode in [VK_SHIFT, VK_LSHIFT, VK_RSHIFT]);
        FArmed := ctrl and shift and not alt and not win;
        Exit;
      end;
    VK_MENU, VK_LMENU, VK_RMENU, VK_LWIN, VK_RWIN:
      begin
        FArmed := False;
        Exit;
      end;
    VK_CAPITAL, VK_NUMLOCK, VK_SCROLL:
      Exit;
  end;
  FArmed := False;
  CheckFocus;

  if ctrl or alt or win then
  begin
    if (K.vkCode = Ord('Z')) and not win then
    begin
      if (FConf.HotToggle = 1) and alt and not ctrl and not shift then
      begin
        SetOn(not FOn);
        MaskMenu;
        Exit(True);
      end;
      if ((FConf.HotRescue = 0) and ctrl and alt and not shift) or ((FConf.HotRescue = 1) and ctrl and shift and not alt) then
      begin
        FRescueWait := True;     // chờ nhả hết phím: đang giữ Ctrl mà gửi phím xoá là mất cả từ
        if alt then
          MaskMenu;
        Exit(True);
      end;
    end;
    Forget;
    Exit;
  end;

  if FExcluded or FPassword then
    Exit;
  Cs.Enter;
  cnt := Length(GHints);
  Cs.Leave;
  if (cnt > 0) and (FHintLine = FLine) then
    case K.vkCode of
      VK_TAB:
        if GTab and not shift then
        begin
          Accept(0);
          Exit(True);
        end;
      VK_ESCAPE:
        begin
          DropHints;
          Exit(True);
        end;
    end;

  tid := GetWindowThreadProcessId(FFg, nil);
  on_ := FOn and not Bypass(tid);
  case K.vkCode of
    VK_BACK:
      begin
        if on_ then
          Result := Apply(FCore.Backspace, K, #0);
        if not Result then
          LineEdit(1, '');
      end;
    VK_RETURN, VK_TAB:
      begin
        if on_ then
          Result := Apply(FCore.Key(#10), K, #0);
        Forget;
        Exit;
      end;
    VK_NUMPAD0..VK_DIVIDE:       // bàn phím số: luôn là số, không phải dấu của VNI
      begin
        FCore.Reset;
        c := ToChar(K, tid);
        LineEdit(0, c);
      end;
  else
    c := ToChar(K, tid);
    if c = '' then
    begin
      Forget;                    // mũi tên, Home, Delete, F1…
      Exit;
    end;
    if on_ then
      Result := Apply(FCore.Key(c[1]), K, c[1])
    else
      LineEdit(0, c);
  end;
  if on_ and FConf.Suggest then
    PostThreadMessage(ThreadID, WM_SUGGEST, 0, 0);
end;

procedure THookThread.KeyUp(const K: TKbd);

  function Held(V, L, R: DWORD): Boolean;
  begin
    // phím đang nhả vẫn còn được tính là giữ lúc này
    Result := ((K.vkCode <> L) and Down(L)) or ((K.vkCode <> R) and Down(R));
    if K.vkCode = V then
      Result := False;
  end;

begin
  if FArmed and (K.vkCode in [VK_CONTROL, VK_LCONTROL, VK_RCONTROL, VK_SHIFT, VK_LSHIFT, VK_RSHIFT]) then
  begin
    FArmed := False;
    if FConf.HotToggle = 0 then
      SetOn(not FOn);
  end;
  if FRescueWait and not Held(VK_CONTROL, VK_LCONTROL, VK_RCONTROL) and not Held(VK_MENU, VK_LMENU, VK_RMENU) and
    not Held(VK_SHIFT, VK_LSHIFT, VK_RSHIFT) then
  begin
    FRescueWait := False;
    PostThreadMessage(ThreadID, WM_RESCUE, 0, 0);
  end;
end;

procedure THookThread.ForeignInput;
begin
  FArmed := False;
  Forget;
end;

procedure THookThread.Suggest;
var
  h: THints;
  st: TSystemTime;
  had: Boolean;
begin
  h := nil;
  if FLine <> '' then
  begin
    GetLocalTime(st);
    h := FCore.Suggest(UTF8Encode(FLine), st.Year, st.Month, st.Day);
  end;
  Cs.Enter;
  had := Length(GHints) > 0;
  GHints := h;
  FHintLine := FLine;
  Cs.Leave;
  if had or (Length(h) > 0) then
    Tell(heHints);
end;

procedure THookThread.Accept(I: Integer);
var
  h: THint;
  ins: UnicodeString;
begin
  Cs.Enter;
  if (I < 0) or (I > High(GHints)) or (FHintLine <> FLine) then
  begin
    Cs.Leave;
    Exit;
  end;
  h := GHints[I];
  Cs.Leave;
  ins := UTF8Decode(h.Ins);
  FCore.Reset;
  Send(h.Del, ins, False, Default(TKbd));
  LineEdit(h.Del, ins);
  DropHints;
end;

{ Cứu chữ: có dòng vừa gõ thì sửa ngay dòng đó, không thì nhờ giao diện xử lý vùng đang chọn }
procedure THookThread.Rescue;
var
  now_: UnicodeString;
  i: Integer;
begin
  if FPassword then
    Exit;
  if FLine = '' then
  begin
    Tell(heRescueSelection);
    Exit;
  end;
  now_ := UTF8Decode(FCore.Rescue(UTF8Encode(FLine)));
  if not FOn then
    SetOn(True);
  if now_ = FLine then
    Exit;
  i := 1;
  while (i <= Length(now_)) and (i <= Length(FLine)) and (now_[i] = FLine[i]) do
    Inc(i);
  Send(Length(FLine) - i + 1, Copy(now_, i, MaxInt), False, Default(TKbd));
  FLine := now_;
  FCore.Reset;
  i := Length(now_);
  while (i > 0) and (now_[i] > #32) do
    Dec(i);
  FCore.LoadWord(UTF8Encode(Copy(now_, i + 1, MaxInt)));
end;

function KbProc(nCode: LongInt; w: WPARAM; l: LPARAM): LRESULT; stdcall;
begin
  if (nCode = 0) and (T <> nil) and (PKbd(l)^.dwExtraInfo <> TAG) then
  try
    if (w = WM_KEYDOWN) or (w = WM_SYSKEYDOWN) then
    begin
      if T.KeyDown(PKbd(l)^) then
        Exit(1);
    end
    else
      T.KeyUp(PKbd(l)^);
  except
    // lỗi trong bộ gõ không được làm mất phím của người dùng
  end;
  Result := CallNextHookEx(0, nCode, w, l);
end;

function MsProc(nCode: LongInt; w: WPARAM; l: LPARAM): LRESULT; stdcall;
begin
  if (nCode = 0) and (T <> nil) and ((w = WM_LBUTTONDOWN) or (w = WM_RBUTTONDOWN) or (w = WM_MBUTTONDOWN)) then
    if (GHintWnd = 0) or (WindowFromPoint(PMouseLL(l)^.pt) <> GHintWnd) then
      T.ForeignInput;
  Result := CallNextHookEx(0, nCode, w, l);
end;

procedure FgProc(h: THandle; ev: DWORD; wnd: HWND; obj, child: LongInt; tid, tm: DWORD); stdcall;
begin
  if T <> nil then
    T.CheckFocus;
end;

{ Ứng dụng tự chuyển ô nhập rồi có khi quay lại ngay, không qua phím hay chuột. Chỉ tính ô nằm trong chính cửa sổ đang gõ:
  danh sách gợi ý của trình duyệt là cửa sổ riêng, không được làm đứt từ đang gõ. }
procedure FocusProc(h: THandle; ev: DWORD; wnd: HWND; obj, child: LongInt; tid, tm: DWORD); stdcall;
begin
  if (T <> nil) and (obj = -4 {OBJID_CLIENT}) and (wnd <> T.FFocus) and (GetAncestor(wnd, 2 {GA_ROOT}) = T.FFg) then
  begin
    T.Forget;
    T.FFocus := 0;
  end;
end;

{ đặt lại móc: Windows lặng lẽ gỡ móc nếu máy từng bị treo quá lâu }
procedure THookThread.Hook;
var
  a, b: HHOOK;
begin
  a := SetWindowsHookExW(13 {WH_KEYBOARD_LL}, @KbProc, HInstance, 0);
  b := SetWindowsHookExW(14 {WH_MOUSE_LL}, @MsProc, HInstance, 0);
  if FKb <> 0 then
    UnhookWindowsHookEx(FKb);
  if FMs <> 0 then
    UnhookWindowsHookEx(FMs);
  FKb := a;
  FMs := b;
end;

procedure THookThread.Execute;
var
  m: TMsg;
  wnd: HWND;
  ev, ef: THandle;
begin
  PeekMessageW(m, 0, 0, 0, PM_NOREMOVE);
  FCore := TCore.Create;
  Configure;
  Hook;
  GOk := FKb <> 0;
  wnd := CreateWindowExW(0, 'STATIC', WND_TITLE, 0, 0, 0, 0, 0, 0, 0, HInstance, nil);
  ev := WinEventHook(3, 3, 0, @FgProc, 0, 0, 0);     // EVENT_SYSTEM_FOREGROUND
  ef := WinEventHook($8005, $8005, 0, @FocusProc, 0, 0, 0);     // EVENT_OBJECT_FOCUS
  SetTimer(0, 0, 60000, nil);
  RTLEventSetEvent(GReady);
  while GetMessageW(m, 0, 0, 0) do
    case m.message of
      WM_CONF: Configure;
      WM_TOGGLE: SetOn(not FOn);
      WM_SUGGEST: Suggest;
      WM_ACCEPT: Accept(m.wParam);
      WM_RESCUE: Rescue;
      WM_SHOWAPP: Tell(heShowWindow);
      WM_TIMER: if m.hwnd = 0 then Hook;
    else
      DispatchMessageW(m);
    end;
  if ev <> 0 then
    WinEventUnhook(ev);
  if ef <> 0 then
    WinEventUnhook(ef);
  UnhookWindowsHookEx(FKb);
  UnhookWindowsHookEx(FMs);
  DestroyWindow(wnd);
  FCore.Free;
  FAppState.Free;
end;

{ ===== phần gọi từ giao diện ===== }

function HookStart(const C: TConf; Notify: THookNotify): Boolean;
begin
  GPending := C;
  GNotify := Notify;
  GReady := RTLEventCreate;
  T := THookThread.Create(True);
  T.Priority := tpTimeCritical;
  T.Start;
  RTLEventWaitFor(GReady, 5000);
  Result := GOk;
end;

procedure HookStop;
begin
  if T = nil then
    Exit;
  GNotify := nil;
  PostThreadMessage(T.ThreadID, WM_QUIT, 0, 0);
  T.WaitFor;
  FreeAndNil(T);
end;

procedure HookApply(const C: TConf);
begin
  Cs.Enter;
  GPending := C;
  UniqueString(GPending.Macros);
  UniqueString(GPending.Exclude);
  Cs.Leave;
  if T <> nil then
    PostThreadMessage(T.ThreadID, WM_CONF, 0, 0);
end;

procedure HookToggle;
begin
  if T <> nil then
    PostThreadMessage(T.ThreadID, WM_TOGGLE, 0, 0);
end;

procedure HookAccept(I: Integer);
begin
  if T <> nil then
    PostThreadMessage(T.ThreadID, WM_ACCEPT, I, 0);
end;

function HookEnabled: Boolean;
begin
  Result := GOn;
end;

function HookWanted: Boolean;
begin
  Result := GWant;
end;

function HookHints: THints;
begin
  Cs.Enter;
  Result := Copy(GHints);
  Cs.Leave;
end;

function HookTab: Boolean;
begin
  Result := GTab;
end;

procedure HookSetHintWindow(H: PtrUInt);
begin
  GHintWnd := H;
end;

function ShowRunning: Boolean;
var
  h: HWND;
begin
  h := FindWindowW(nil, WND_TITLE);
  Result := h <> 0;
  if Result then
  begin
    AllowSetForegroundWindow(DWORD(-1));
    PostThreadMessage(GetWindowThreadProcessId(h, nil), WM_SHOWAPP, 0, 0);
  end;
end;

initialization
  Cs := TCriticalSection.Create;

finalization
  Cs.Free;
{$ELSE}
{ Hệ khác: chỉ để dựng và xem giao diện khi phát triển. Linux sẽ dùng IBus, macOS dùng InputMethodKit. }
var
  GOn: Boolean = True;

function HookStart(const C: TConf; Notify: THookNotify): Boolean;
begin
  GOn := C.Enabled;
  Result := True;
end;

procedure HookStop;
begin
end;

procedure HookApply(const C: TConf);
begin
end;

procedure HookToggle;
begin
  GOn := not GOn;
end;

procedure HookAccept(I: Integer);
begin
end;

function HookEnabled: Boolean;
begin
  Result := GOn;
end;

function HookWanted: Boolean;
begin
  Result := GOn;
end;

function HookHints: THints;
begin
  Result := nil;
end;

function HookTab: Boolean;
begin
  Result := True;
end;

procedure HookSetHintWindow(H: PtrUInt);
begin
end;

procedure SendCtrl(Vk: Word);
begin
end;

function ShowRunning: Boolean;
begin
  Result := False;
end;
{$ENDIF}

end.
