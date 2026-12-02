{  Plot routines for Tektronix 4010 graphics
   on the R65 PRINTER port. On the original
   R65 computer, a PRINTER or PLOTTER could
   be hooked up using RS-232. On the R65
   emulator, the OUTPUT is stored in the Linux
   file printout.txt. The tek4010 tektronix
   emulator (github.com/rricharz/tek4010) must
   be installed. starttek opens a tek4010 window }

{$U+}

library teklib;

const MAXX = 1023; { Tektronix 4010 graphic mode }
      MAXY = 780;

      MAXCOLUMNS = 74;
      MAXLINES   = 35;

      SOLID      = 1;
      DOTTED     = 2;
      DOTDASH    = 3;
      SHORTDASH  = 4;
      LONGDASH   = 5;

      PLOTTER    = @254;

mem KEYPRESSED=$1785: char&;

var   _xs,_ys: integer;

proc _delay10msec(time:integer);
{******************************}
{ _delay10msec: delay 10 msec }
{ process is suspended during delay }
mem
{$I IHIDDENMEM}
var i:integer;
begin
  for i:=1 to time do
    emucom:=6;
end;

proc _clearscreen;
{****************}
begin
  write(@PLOTTER,chr(27),chr(12));
end;

func _trystarttek:boolean;
{************************}
{ Check presence of Tektronix terminal
  and clear screen.
  Return false if not available. }

mem
{$I IHIDDENMEM:P}

begin
  emucom:=11;
  if emures<>0 then
    _trystarttek:=false
  else begin
    _clearscreen;
    _trystarttek:=true
  end;
end {_trystarttek};


proc _starttek;
{*************}
{ Check presence of Tektronix terminal
  and clear screen. Abort if not available. }

const STOPCODE = $2010;
      NORVID   = chr($0b);
      INVVID   = chr($0e);

begin
  if not _trystarttek then begin
    writeln(INVVID,'tek4010 not running');
    writeln('Quit R65 and restart it with "tekR65"',
          NORVID);
    call(STOPCODE);
  end;
end {_starttek};

proc _endtek;
{***********}
begin
  write(@PLOTTER,chr($1f));
end;

proc _startdraw(x1,y1:integer);
{*****************************}
var x,y: integer;
begin
  x:=x1;
  y:=y1;
  if x<0 then x:=0;
  if x>=MAXX then x:=MAXX-1;
  if y<0 then y:=0;
  if y>=MAXY then y:=MAXY;
  write(@PLOTTER,chr(29));
  write(@PLOTTER,chr((y shr 5)+32));
  write(@PLOTTER,chr((y and 31)+96));
  write(@PLOTTER,chr((x shr 5)+32));
  write(@PLOTTER,chr((x and 31)+64));
  _xs:=x;
  _ys:=y;
end;

proc _draw(x2,y2:integer);
{************************}
var x,y: integer;
    hxchange,lychange:boolean;
begin
  x:=x2;
  y:=y2;
  if x<0 then x:=0;
  if x>=MAXX then x:=MAXX-1;
  if y<0 then y:=0;
  if y>=MAXY then y:=MAXY;
  if (y shr 5)<>(_ys shr 5) then
    write(@PLOTTER,chr((y shr 5)+32));
  hxchange:=(x shr 5) <> (_xs shr 5);
  lychange:=(y and 31) <> (_ys and 31);
  if hxchange or lychange then
    write(@PLOTTER,chr((y and 31)+96));
  if hxchange then
    write(@PLOTTER,chr((x shr 5)+32));
  write(@PLOTTER,chr((x and 31)+64));
  _xs:=x;
  _ys:=y;
end;

proc _enddraw;
{************}
begin
  write(@PLOTTER,chr(31));
end;

proc _drawvector(x1,y1,x2,y2:integer);
{************************************}
begin
  _startdraw(x1,y1);
  _draw(x2,y2);
  _enddraw;
end;

proc _drawrectangle(x1,y1,x2,y2:integer);
{***************************************}
begin
  _startdraw(x1,y1);
  _draw(x2,y1);
  _draw(x2,y2);
  _draw(x1,y2);
  _draw(x1,y1);
  _enddraw;
end;

proc _moveto(x1,y1: integer);
{***************************}
{ move in graphics coordinate space }
begin
  _startdraw(x1,y1);
  _enddraw;
end;

proc _setchsize(size:integer);
{****************************}
{ set character size }
begin
  if (size>=1)and(size <= 4) then begin
  write(@PLOTTER,chr(27));
  write(@PLOTTER,chr(ord('7') + size));
  end;
end;

proc _setlinemode(type:integer);
{******************************}
begin
  if (type>=SOLID)and(type<=LONGDASH) then begin
    write(@PLOTTER,chr(27));
    write(@PLOTTER,chr(95+type));
  end;
end;

proc _writethrough;
{*****************}
begin
  write(@PLOTTER,chr(27),'p');
end;

proc _endwritethrough;
begin
  write(@PLOTTER,chr(27),chr(96));
end;

func _tekread(var c: char): boolean;
{**********************************}
const
  TIMEOUT=20;                 { 200 ms }

var
  dummy,t,lastt,ticks: integer;

begin
  ticks:=0;

  { sample host clock }
  dummy:=mem[$17b9];
  lastt:=mem[$17b5];

  repeat
    c:=KEYPRESSED;

    if c<>chr(0) then begin
      KEYPRESSED:=chr(0);
      _tekread:=true;
      exit;
    end;

    { update and read host clock }
    dummy:=mem[$17b9];
    t:=mem[$17b5];

    if t<>lastt then begin
      lastt:=t;
      ticks:=ticks+1;
    end;

  until ticks>=TIMEOUT;

  _tekread:=false;
end;

func _coordinates(var x,y: integer): boolean;
{********************************************}
var
  i: integer;
  c: char;
  b: array[3] of integer;
  ok,got: boolean;

begin
  ok:=true;

  for i:=0 to 3 do begin
    got:=_tekread(c);

    if not got then
      ok:=false
    else if (ord(c)<$20) or (ord(c)>$3f) then
      ok:=false
    else
      b[i]:=ord(c)-$20;
  end;

  if ok then begin
    x:=b[0]*32+b[1];
    y:=b[2]*32+b[3];
  end;

  _coordinates:=ok;
end;

func _query(var x,y,mode: integer): boolean;
{*****************************************}
const
  QUERYTIMEOUT=500;          { 5 seconds }

var
  c: char;
  tx,ty,tmode: integer;
  ok,got: boolean;
  ticks: integer;

begin
  ok:=true;

  { request terminal status and coordinates }
  write(@PLOTTER,chr(27),chr(5));

  { the terminal may still be processing a
    large amount of preceding graphics output }
  ticks:=0;
  repeat
    c:=KEYPRESSED;

    if c=chr(0) then begin
      _delay10msec(1);
      ticks:=ticks+1;
    end;
  until (c<>chr(0)) or (ticks>=QUERYTIMEOUT);

  got:=c<>chr(0);

  if got then
    KEYPRESSED:=chr(0);

  { status byte }
  if not got then
    ok:=false
  else begin
    tmode:=ord(c)-$20;

    { valid values are 0,2,4,6 }
    if (tmode<0) or (tmode>6) or
       ((tmode and 1)<>0) then
      ok:=false;
  end;

  { four coordinate bytes }
  if not _coordinates(tx,ty) then
    ok:=false;

  { terminating CR }
  got:=_tekread(c);

  if not got then
    ok:=false
  else if c<>chr(13) then
    ok:=false;

  { modify result parameters only if the
    complete response was valid }
  if ok then begin
    x:=tx;
    y:=ty;
    mode:=tmode;
  end;

  _query:=ok;
end;

proc _purgeinput;
{***************}
begin
  repeat
    KEYPRESSED:=chr(0);
    _delay10msec(1);
  until KEYPRESSED=chr(0);
end;

func _getcrosshair(var c: char;
                var x,y: integer): boolean;
{*****************************************}
var
  tc,endc: char;
  tx,ty: integer;
  okay: boolean;

  func isesc:boolean;
  mem SFLAG=$1781:integer&;
  begin
    isesc:=((SFLAG and $80) <> 0);
    SFLAG:=SFLAG and $7f;
  end;


begin
  { enter GIN mode }
  write(@PLOTTER,chr(27),chr(26));

  { wait indefinitely for user selection }
  repeat
    tc:=KEYPRESSED;

    if tc=chr(0) then begin
      if isesc then begin
        _purgeinput;
        _getcrosshair:=false;
        exit;
      end;
      _delay10msec(1);
    end;
  until tc<>chr(0);

  KEYPRESSED:=chr(0);

  { read coordinates returned by Tek4010 }
  okay:=_coordinates(tx,ty);

  { consume and validate terminating CR }
  if not _tekread(endc) then
    okay:=false
  else if endc<>chr(13) then
    okay:=false;

  { return results only after a complete,
    valid GIN response }
  if okay then begin
    c:=tc;
    x:=tx;
    y:=ty;
  end;

  _getcrosshair:=okay;
end;

begin
end.

