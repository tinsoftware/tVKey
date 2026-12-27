# Gõ thật trên Windows: tVKey.exe chạy riêng, phím được gửi như bàn phím thật, đọc lại chữ trong ô nhập và trong Edge.
# Dùng: pwsh tests/windows.ps1 <thư mục chứa tVKey.exe> <thư mục ảnh>
param([string]$Bin, [string]$Shots)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class K {
  [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte sc, uint f, UIntPtr x);
  [DllImport("user32.dll")] static extern uint MapVirtualKey(uint c, uint t);
  [DllImport("user32.dll")] static extern short VkKeyScan(char c);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  public static void Down(byte vk) { keybd_event(vk, (byte)MapVirtualKey(vk, 0), 0, UIntPtr.Zero); }
  public static void Up(byte vk) { keybd_event(vk, (byte)MapVirtualKey(vk, 0), 2, UIntPtr.Zero); }
  public static int Scan(char c) { return VkKeyScan(c); }
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, Rt, B; }
  delegate bool EnumCb(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h, EnumCb cb, IntPtr p);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, StringBuilder s);
  [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] static extern void mouse_event(uint f, uint x, uint y, uint d, UIntPtr e);
  // các ô nhập đang hiện, từ trên xuống
  public static IntPtr[] Edits(IntPtr w) {
    var l = new System.Collections.Generic.List<IntPtr>();
    EnumChildWindows(w, (h, p) => { var c = new StringBuilder(64); GetClassName(h, c, 64); if (IsWindowVisible(h) && c.ToString() == "Edit") l.Add(h); return true; }, IntPtr.Zero);
    l.Sort((a, b) => { R x, y; GetWindowRect(a, out x); GetWindowRect(b, out y); return x.T.CompareTo(y.T); });
    return l.ToArray();
  }
  public static void Click(IntPtr h) { R r; GetWindowRect(h, out r); SetCursorPos(r.L + 40, r.T + 30); mouse_event(2, 0, 0, 0, UIntPtr.Zero); mouse_event(4, 0, 0, 0, UIntPtr.Zero); }
  public static string Text(IntPtr h) { var s = new StringBuilder(65536); SendMessage(h, 0x0D, (IntPtr)65535, s); return s.ToString(); }
  public static string Title() { var s = new StringBuilder(1024); GetWindowText(GetForegroundWindow(), s, 1024); return s.ToString(); }
}
'@
New-Item -ItemType Directory -Force $Shots | Out-Null
$env:TVK_DATA = Join-Path ([IO.Path]::GetTempPath()) "tvk-$PID"
New-Item -ItemType Directory -Force $env:TVK_DATA | Out-Null
$exe = Join-Path $Bin 'tVKey.exe'
$script:bad = 0

function Pause-Ms([int]$ms) { $t = [Environment]::TickCount + $ms; do { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 3 } while ([Environment]::TickCount -lt $t) }
function Tap([int]$vk) { [K]::Down($vk); [K]::Up($vk); Pause-Ms 12 }
function Combo([int[]]$vks) { foreach ($v in $vks) { [K]::Down($v) }; Pause-Ms 20; [array]::Reverse($vks); foreach ($v in $vks) { [K]::Up($v) }; Pause-Ms 60 }
function Send-Text([string]$s) {
  foreach ($c in $s.ToCharArray()) {
    if ($c -eq '<') { Tap 8; continue }          # < = xoá lùi
    if ($c -eq '|') { Tap 9; continue }          # | = Tab
    $r = [K]::Scan($c); $sh = $r -band 0x100
    if ($sh) { [K]::Down(0x10) }
    Tap ($r -band 0xFF)
    if ($sh) { [K]::Up(0x10) }
  }
  Pause-Ms 80
}
function Same($got, $want, $name) {
  if ($got -ceq $want) { Write-Host "đạt  $name" }
  else { Write-Host "::error::$name — được '$got', cần '$want'"; $script:bad++ }
}
function Shot($name) {
  $b = [Windows.Forms.Screen]::PrimaryScreen.Bounds
  $m = New-Object Drawing.Bitmap $b.Width, $b.Height
  $g = [Drawing.Graphics]::FromImage($m); $g.CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size)
  $m.Save((Join-Path $Shots "$name.png")); $g.Dispose(); $m.Dispose()
}
function Start-Key($conf, $page = '') {
  $conf | ConvertTo-Json | Out-File -Encoding utf8NoBOM (Join-Path $env:TVK_DATA 'tvkey.json')
  $env:TVK_PAGE = $page
  $a = if ($page -eq '') { '--tray' } else { '--show' }
  $script:p = Start-Process $exe -ArgumentList $a -PassThru
  Pause-Ms 2500
  if ($script:p.HasExited) { throw "tVKey thoát ngay (mã $($script:p.ExitCode))" }
}
function Stop-Key { Stop-Process -Id $script:p.Id -Force; $script:p.WaitForExit(); Pause-Ms 200 }

# ảnh giao diện
foreach ($i in 0, 1, 2, 5) { Start-Key @{ lang = 'vi' } "$i"; Shot "cai-dat-$i"; Stop-Key }

# mở cửa sổ không được tự ghi đè cài đặt
Start-Key @{ suggest = $true; spellCheck = $true } '0'; Stop-Key
$j = Get-Content -Raw (Join-Path $env:TVK_DATA 'tvkey.json') | ConvertFrom-Json
Same "$($j.suggest) $($j.spellCheck)" 'True True' 'mở lên không làm mất cài đặt'

# trang Làm sạch
Start-Key @{ lang = 'vi' } '3'
$boxes = [K]::Edits([K]::GetForegroundWindow())
if ($boxes.Count -ne 2) { Shot 'cai-dat-3'; throw "thẻ Làm sạch: thấy $($boxes.Count) ô trong '$([K]::Title())'" }
[Windows.Forms.Clipboard]::SetText("Nghành  y tế ,bổ xung`tcột hai `r`nanh chia sẽ`r`nĐã sạch")
[K]::Click($boxes[0]); Pause-Ms 200; Combo 0x11, 0x56; Pause-Ms 700
$out = [K]::Text($boxes[1]) -split "`r?`n"
Same $out[0] "Ngành y tế, bổ sung`tcột hai`tNghành → Ngành; bổ xung → bổ sung" 'làm sạch: chính tả, khoảng trắng, nhiều cột'
Same $out[1] "anh chia sẻ`tchia sẽ → chia sẻ" 'làm sạch: chỗ chưa chắc có ghi chú'
Same $out[2] 'Đã sạch' 'làm sạch: dòng đúng giữ nguyên'
Shot 'cai-dat-3'; Stop-Key

# trang Địa chỉ: dán danh sách như từ Excel, đọc kết quả trong ô bên dưới
Start-Key @{ lang = 'vi' } '4'
$script:p.Refresh(); $top = [K]::GetForegroundWindow(); $boxes = [K]::Edits($top)
if ($boxes.Count -ne 2) { Shot 'cai-dat-4'; throw "thẻ Địa chỉ: thấy $($boxes.Count) ô trong '$([K]::Title())'" }
[Windows.Forms.Clipboard]::SetText("12 Lê Lợi`tP. Bến Nghé`tQ.1`tTP.HCM`r`nP. Đa Kao, Quận 1, TP.HCM`r`n5 Lê Duẩn, Phường Bến Thành, TP.HCM`r`nThôn 3, xã Tam Hợp, huyện Bình Xuyên, Vĩnh Phúc`r`nQuận 1, TP.HCM")
[K]::Click($boxes[0]); Pause-Ms 200; Combo 0x11, 0x56; Pause-Ms 700
$out = [K]::Text($boxes[1]) -split "`r?`n"
Same $out[0] '12 Lê Lợi, Phường Sài Gòn, Thành phố Hồ Chí Minh' 'địa chỉ: dán cột từ Excel'
Same $out[1] "Phường Sài Gòn, Thành phố Hồ Chí Minh`tCó thể là: Phường Tân Định" 'địa chỉ: phường bị chia có ghi chú'
Same $out[4] "Quận 1, TP.HCM`tThiếu hoặc không thấy phường, xã" 'địa chỉ: thiếu phường thì giữ nguyên'
Shot 'cai-dat-4'; Stop-Key

$f = New-Object Windows.Forms.Form -Property @{ Text = 'tVKey thử'; Width = 700; Height = 420; TopMost = $true; StartPosition = 'CenterScreen' }
$t = New-Object Windows.Forms.TextBox -Property @{ Multiline = $true; AcceptsTab = $true; Dock = 'Top'; Height = 200; Font = (New-Object Drawing.Font 'Segoe UI', 16) }
$pw = New-Object Windows.Forms.TextBox -Property @{ UseSystemPasswordChar = $true; Dock = 'Bottom' }
$f.Controls.Add($t); $f.Controls.Add($pw); $f.Show(); $f.Activate(); [void][K]::SetForegroundWindow($f.Handle); Pause-Ms 500
function Fresh { [void][K]::SetForegroundWindow($f.Handle); [void]$pw.Focus(); Pause-Ms 40; $t.Text = ''; [void]$t.Focus(); Pause-Ms 80 }
function Case($keys, $want, $name) { Fresh; Send-Text $keys; Same $t.Text $want $name }

Start-Key @{ method = 0; macros = "vn = Việt Nam`n" }
Fresh
Case 'Tieengs Vieetj raats giauf ddepj' 'Tiếng Việt rất giàu đẹp' 'Telex'
Case 'nguowif dduwowngf thuowr' 'người đường thuở' 'Telex: ươ, uở'
Case 'windows test tesst' 'windows tét test' 'từ tiếng Anh, huỷ dấu'
Case 'DDAATS NUWOWCS' 'ĐẤT NƯỚC' 'chữ hoa giữ Shift'
Tap 0x14; Send-Text ' '; Case 'vieetj' 'VIỆT' 'Caps Lock'; Tap 0x14
Case 'vieetj<<eets' 'viết' 'xoá lùi rồi gõ tiếp'
Case 'vn ' 'Việt Nam ' 'gõ tắt'
Case 'Kroong Bucs pass error ' 'Krông Búc pass error ' 'tên Tây Nguyên, từ tiếng Anh gõ đúp'
Case 'cos 3 k|' "có 3 k`t" 'số cách chữ không coi là tiền'
Case '(P. Beens Nghes, Q.1).|' '(Phường Sài Gòn, Thành phố Hồ Chí Minh).' 'địa chỉ: giữ dấu câu đứng sau'
Case 'cocj 500k' 'cọc 500k' 'chưa nhấn Tab thì không đổi'; Shot 'goi-y'
Tap 9; Pause-Ms 200; Same $t.Text 'cọc 500.000 đồng (Năm trăm nghìn đồng)' 'Tab chèn số tiền'
Case 'rawmf thangs gieeng 2027|' 'Thứ Bảy, 20/02/2027' 'Tab chèn ngày âm lịch'
Case 'caafn boor xung|' 'cần bổ sung' 'Tab sửa chính tả'
Case 'soos 5 Lee Lowij, P. Beens Nghes, Q.1|' 'số 5 Lê Lợi, Phường Sài Gòn, Thành phố Hồ Chí Minh' 'Tab đổi địa chỉ cũ sang mới'
Case 'abc|x' "abc`tx" 'không có gợi ý thì Tab vẫn là Tab'
Case 'tieengs' 'tiếng' 'trước Enter'; Tap 13; Send-Text 'vieetj'; Same $t.Text "tiếng`r`nviệt" 'Enter giữ đúng thứ tự'
Case 'tieng' 'tieng' 'trước mũi tên'; Tap 0x25; Send-Text 's'; Same $t.Text 'tiensg' 'di chuyển con trỏ thì bắt đầu từ mới'
Fresh; [void]$pw.Focus(); $pw.Text = ''; Pause-Ms 60; Send-Text 'aas'; Same $pw.Text 'aas' 'ô mật khẩu: phím đi thẳng'

Fresh; Combo 0x11, 0x10; Send-Text 'mai minhf hopj'; Same $t.Text 'mai minhf hopj' 'Ctrl+Shift tắt tiếng Việt'
Combo 0x11, 0x12, 0x5A; Pause-Ms 400; Same $t.Text 'mai mình họp' 'cứu dòng vừa gõ'
Send-Text ' nhes'; Same $t.Text 'mai mình họp nhé' 'cứu chữ xong thì bật tiếng Việt'
Fresh; [Windows.Forms.Clipboard]::SetText('giữ nguyên'); $t.Text = 'chuwx cux ddaays'; Combo 0x11, 0x41
Combo 0x11, 0x12, 0x5A; Pause-Ms 1500
Same $t.Text 'chữ cũ đấy' 'cứu vùng đang chọn'
Same ([Windows.Forms.Clipboard]::GetText()) 'giữ nguyên' 'trả lại clipboard'
Fresh; $t.Text = ''; Send-Text 'Hoom nay troiwf ddepj quas, chungs ta ddi chowi nhes. '; Send-Text 'Hoom nay troiwf ddepj quas, chungs ta ddi chowi nhes.'
Same $t.Text 'Hôm nay trời đẹp quá, chúng ta đi chơi nhé. Hôm nay trời đẹp quá, chúng ta đi chơi nhé.' 'câu dài'
# gõ dồn: không chờ giữa các phím
Fresh; foreach ($c in 'tieengs vieetj nhanh nhuw gios'.ToCharArray()) { $v = [K]::Scan($c) -band 0xFF; [K]::Down($v); [K]::Up($v) }
Pause-Ms 800; Same $t.Text 'tiếng việt nhanh như gió' 'gõ dồn không mất phím, không đảo thứ tự'
Stop-Key

Start-Key @{ method = 2; hotToggle = 1 }
Case 'Tie6ng1 Vie6t5 d9u7o7ng2' 'Tiếng Việt đường' 'VNI'
Fresh; Send-Text 'a'; Tap 0x61; Same $t.Text 'a1' 'VNI: bàn phím số vẫn là số'
Fresh; Combo 0x12, 0x5A; Send-Text 'a1'; Same $t.Text 'a1' 'Alt+Z tắt'; Combo 0x12, 0x5A; Fresh; Send-Text 'a1'; Same $t.Text 'á' 'Alt+Z bật lại'
Stop-Key
Start-Key @{ exclude = 'abc.exe, pwsh.exe' }
Case 'aas' 'aas' 'ứng dụng bị loại trừ'
Stop-Key

# bảng tính: một cửa sổ thử mang tên excel.exe, tiêu đề là chữ trong ô (TAB hiện thành »)
$xl = Join-Path $env:TVK_DATA 'excel.exe'; $cs = Join-Path $env:TVK_DATA 'excel.cs'
'using System; using System.Windows.Forms; static class P { [STAThread] static void Main() { var f = new Form { Width = 600, Height = 300, TopMost = true, Text = "o" }; var t = new TextBox { Multiline = true, AcceptsTab = true, Dock = DockStyle.Fill }; t.TextChanged += (s, e) => f.Text = t.Text.Replace("\t", "»"); f.Controls.Add(t); f.Shown += (s, e) => { f.Activate(); t.Focus(); }; Application.Run(f); } }' | Out-File -Encoding utf8BOM $cs
powershell -NoProfile -Command "Add-Type -TypeDefinition (Get-Content -Raw -Encoding UTF8 '$cs') -ReferencedAssemblies System.Windows.Forms -OutputAssembly '$xl' -OutputType WindowsApplication"
foreach ($c in @{ on = $true; want = 'cọc 500k»tiếng'; name = 'Excel: Tab sang ô bên' }, @{ on = $false; want = 'cọc 500.000 đồng (Năm trăm nghìn đồng)tiếng'; name = 'Excel: tắt tuỳ chọn thì Tab chèn gợi ý' }) {
  Start-Key @{ sheetTab = $c.on }
  $x = Start-Process $xl -PassThru; Pause-Ms 2500; $x.Refresh(); [void][K]::SetForegroundWindow($x.MainWindowHandle); Pause-Ms 300
  Send-Text 'cocj 500k'; Pause-Ms 200; Shot "excel-$($c.on)"; Send-Text '|'; Pause-Ms 300; Send-Text 'tieengs'; Pause-Ms 300
  Same ([K]::Title()) $c.want $c.name
  Stop-Process -Id $x.Id -Force; Stop-Key
}

# cài đặt hỏng hai lần liền: lần nào cũng còn bản sao để cứu gõ tắt
foreach ($i in 1, 2) {
  "hỏng $i {" | Out-File -Encoding utf8NoBOM (Join-Path $env:TVK_DATA 'tvkey.json')
  $script:p = Start-Process $exe -ArgumentList '--tray' -PassThru; Pause-Ms 2500; Stop-Key
}
Same @(Get-ChildItem $env:TVK_DATA -Filter 'tvkey.hong-*.json').Count 2 'cài đặt hỏng: giữ đủ bản sao'

# trình duyệt thật
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($edge) {
  $f.TopMost = $false
  $html = Join-Path $env:TVK_DATA 'thu.html'
  '<!doctype html><meta charset=utf-8><title>trong</title><textarea autofocus style="font-size:24px;width:90%;height:200px" oninput="document.title=this.value"></textarea>' | Out-File -Encoding utf8NoBOM $html
  Start-Key @{ method = 0 }
  Start-Process $edge -ArgumentList '--no-first-run', '--no-default-browser-check', '--disable-sync', "--user-data-dir=`"$env:TVK_DATA\edge`"", '--new-window', "`"file:///$($html.Replace('\','/'))`""
  Pause-Ms 9000; Shot 'edge-0'
  if ([K]::Title() -notlike 'trong*') { Write-Host "::error::Edge không mở được trang thử: '$([K]::Title())'"; $script:bad++ }
  else {
    Send-Text 'Tieengs Vieetj trong Edge ddaays'; Pause-Ms 400
    Same ([K]::Title() -replace ' [-–] .*$', '') 'Tiếng Việt trong Edge đấy' 'ô nhập trong Edge'
    Send-Text ' 500k'; Pause-Ms 400; Shot 'edge-1'
    # thanh địa chỉ có tự điền: gõ địa chỉ vừa vào rồi thử dấu
    Combo 0x11, 0x4C; Send-Text 'tieengs vieetj'; Pause-Ms 400; Combo 0x11, 0x41; Combo 0x11, 0x43; Pause-Ms 300
    Same ([Windows.Forms.Clipboard]::GetText()) 'tiếng việt' 'thanh địa chỉ Edge'
    Shot 'edge-2'
  }
  Stop-Key
  Get-Process msedge -ErrorAction SilentlyContinue | Stop-Process -Force
}
$f.Close()
if ($script:bad) { Write-Host "$($script:bad) mục chưa đạt"; exit 1 }
Write-Host 'Windows: đạt'
