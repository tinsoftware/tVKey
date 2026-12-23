{ tVKey – bộ gõ tiếng Việt cho Windows (tinsoftware).
  --tray: chạy ẩn ở khay (khởi động cùng Windows). }
program tvkey;

{$mode objfpc}{$H+}
{$R assets/tvk_assets.res}   // biểu tượng Lucide, logo, phông (scripts/build-assets.sh)

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Dialogs, SysUtils,
  tvk_brand, tvk_core, tvk_conf, tvk_i18n, tvk_ui, tvk_hook, tvk_main;

{$R *.res}

var
  i: Integer;
  tray: Boolean = False;
  cfg: TConf;
begin
  for i := 1 to ParamCount do
    if ParamStr(i) = '--tray' then
      tray := True;
  if ShowRunning then
    Halt(0);
  cfg := LoadConf;
  I18nInit(cfg.Lang);
  UiZoom := cfg.Zoom;
  RequireDerivedFormResource := False;
  Application.Scaled := False;
  Application.UpdateFormatSettings := False;
  Application.Title := AppName;
  Application.Initialize;
  TranslateLclStrings;
  RegisterBrandFonts;
  if CoreAbi <> ABI then
  begin
    MessageDlg(AppName, _('Tệp tvkey.dll không cùng phiên bản với tVKey.exe. Hãy giải nén lại đủ hai tệp.'), mtError, [mbOK], 0);
    Halt(2);
  end;
  Application.ShowMainForm := False;
  Application.CreateForm(TMainForm, MainForm);
  if not MainForm.Start(tray) then
    MessageDlg(AppName, _('Windows không cho tVKey đọc bàn phím. Phần mềm diệt virus có thể đang chặn.'), mtError, [mbOK], 0);
  Application.Run;
end.
