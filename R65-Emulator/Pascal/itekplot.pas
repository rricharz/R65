{ ITEKPLOT:P }
{ Tektronix plotting helpers }

{ Requires TEKLIB or TEK4KLIB
  and string library }

const
  LEFT   = 0;
  CENTER = 1;
  RIGHT  = 2;

var
  charwidth,charheight:real;
  xoffset,yoffset:real;


proc plotchsize(size0:integer);
{*****************************}
{ Set character size and calculate
  character dimensions in Tektronix
  coordinate units. }

var size,columns,lines:integer;
begin
  size := size0;
  if (size<1) or (size>4) then
    size:=1;

  case size of
    1: begin columns:=74;  lines:=35 end;
    2: begin columns:=81;  lines:=38 end;
    3: begin columns:=121; lines:=58 end;
    4: begin columns:=133; lines:=64 end
  end;

  charwidth:=conv(MAXX+1)/conv(columns);
  charheight:=conv(MAXY+1)/conv(lines);

  { Approximate character offsets }

  xoffset:=0.16*charwidth;
  yoffset:=-0.20*charheight;

  _setchsize(size);
end {plotchsize};


proc plotstr(s:cpnt; x,y:integer;
                     justify:integer);
{************************************}
{ Plot a justified string, vertically
  centered at y.
  Do not output partial strings. }

var xpos,ypos,width:real;
begin
  width:=conv(_strlen(s))*charwidth;

  xpos:=conv(x);
  ypos:=conv(y);

  case justify of
    CENTER: xpos:=xpos-width/2.0;
    RIGHT:  xpos:=xpos-width
  end;

  { Check horizontal extent }

  if (xpos<0.0) or
     (xpos+width>conv(MAXX+1)) then
    exit;

  { Check vertical extent }

  if (ypos-charheight/2.0<0.0) or
     (ypos+charheight/2.0>conv(MAXY+1)) then
    exit;

  _moveto(floor(xpos+xoffset+0.5),
          floor(ypos+yoffset+0.5));

  write(@PLOTTER,s);
end {_plotstr};
