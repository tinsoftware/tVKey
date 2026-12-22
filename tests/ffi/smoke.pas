{ Gọi lõi từ Free Pascal – chứng minh vỏ Lazarus (tGKIT) dùng chung được lõi Rust. }
program smoke;
{$mode objfpc}{$H+}
const
  {$IFDEF WINDOWS}LIB = 'tvkey.dll';{$ELSE}LIB = 'tvkey';{$ENDIF}
function tvk_new: Pointer; cdecl; external LIB;
procedure tvk_free(e: Pointer); cdecl; external LIB;
function tvk_key(e: Pointer; cp: LongWord): LongWord; cdecl; external LIB;
function tvk_word(e: Pointer): PByte; cdecl; external LIB;
function tvk_word_len(e: Pointer): SizeUInt; cdecl; external LIB;
var
  e: Pointer;
  s: AnsiString;
  c: AnsiChar;
  n: SizeUInt;
begin
  e := tvk_new;
  for c in 'dduwowngf' do
    tvk_key(e, Ord(c));
  n := tvk_word_len(e);
  SetString(s, PAnsiChar(tvk_word(e)), n);
  tvk_free(e);
  WriteLn(s);
  if s <> #$C4#$91#$C6#$B0#$E1#$BB#$9D'ng' then
    Halt(1);
end.
