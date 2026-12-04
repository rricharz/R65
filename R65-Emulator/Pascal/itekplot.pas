{ ITEKPLOT:P }
{ Tektronix plotting helpers }

{ Requires TEKLIB or TEK4KLIB
  and STRLIB }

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
  coordinate units.
  Needs to be called after _starttek and
  before plotstr }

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
  Do not output partial strings.
  plotchsize needs to be called before
  calling plotstr }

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

proc normalize(vmin,vmax:real;
               includezero:boolean;
               var amin,amax,step:real);
{*************************************}
{ Calculate normalized axis limits
  and tick interval.
  Tick intervals are 1, 2 or 5 times
  a power of ten.
  Include zero if requested.
  Always produce a nonzero range. }

var lo,hi,r,p,t:real;

  func fabs(x:real):real;
  begin
    if x<0. then fabs:=-x else fabs:=x;
  end;

begin
  lo:=vmin;
  hi:=vmax;

  { Accept reversed limits }
  if lo>hi then begin
    t:=lo;
    lo:=hi;
    hi:=t;
  end;

  { Include zero if requested }
  if includezero then begin
    if lo>0.0 then lo:=0.0;
    if hi<0.0 then hi:=0.0;
  end;

  { Handle identical limits }
  if lo=hi then begin
    if lo=0.0 then
      hi:=1.0
    else begin
      t:=fabs(lo)/10.0;
      lo:=lo-t;
      hi:=hi+t;
    end;
  end;

  { Desired tick interval }
  r:=(hi-lo)/5.0;

  { Find power of ten }
  p:=1.0;
  while r>=10.0 do begin
    r:=r/10.0;
    p:=p*10.0;
  end;
  while r<1.0 do begin
    r:=r*10.0;
    p:=p/10.0;
  end;

  { Select tick interval }
  if r<=1.0 then step:=p
  else if r<=2.0 then step:=2.0*p
  else if r<=5.0 then step:=5.0*p
  else step:=10.0*p;

  { Protect floor against integer overflow }
  while (fabs(lo/step)>32000.0) or
        (fabs(hi/step)>32000.0) do
    step:=10.0*step;

  { Round limits outwards }
  amin:=conv(floor(lo/step))*step;
  amax:=-conv(floor(-hi/step))*step;

  { Ensure nonzero axis range }
  if amax<=amin then
    amax:=amin+step;

end {normalize};

func scale(v,vmin,vmax:real;
           pmin,pmax:integer):integer;
{************************************}
{ Convert real value v to an integer
  screen coordinate.
  Limit result to screen interval.
  Avoid division by zero. }

var r:real;
begin
  if vmax<=vmin then
    scale:=pmin
  else if v<=vmin then
    scale:=pmin
  else if v>=vmax then
    scale:=pmax
  else begin
    r:=(v-vmin)/(vmax-vmin);
    scale:=pmin+floor(r*conv(pmax-pmin)+0.5);
  end;
end {scale};

proc formataxislabel(s:cpnt;
                     v,step:real;
                     decimal:boolean);
{**********************************}
{ Format a numeric axis label.
  Determine decimal places from step.
  If decimal is true, avoid
  exponential notation for large
  multiples of powers of ten. }

var r,t:real;
    d,n,i:integer;

  func fabs(x:real):real;
  begin
    if x<0. then fabs:=-x else fabs:=x;
  end;

begin
  _strcpy('',s);

  r:=v;
  t:=fabs(step);
  d:=0;
  n:=0;

  { Determine decimal places }

  if t>0.0 then begin
    while (t<0.99999) and (d<3) do begin
      t:=t*10.0;
      d:=d+1;
    end;
  end;

  { Avoid exponential notation
    for large decimal values }

  if decimal and (d=0) then begin
    while (fabs(r)>=99999.5) and
          (t>=9.99999) do begin
      r:=r/10.0;
      t:=t/10.0;
      n:=n+1;
    end;
  end;

  { Format number }

  write(@s,r:0:d);

  { Restore trailing zeros }

  for i:=1 to n do
    write(@s,'0');

end {formataxislabel};

proc drawxaxis(amin,amax,step:real);
{********************************}
var v:real;
    x,i,n,tick,ylabel:integer;
    s:cpnt;
begin
  if (step<=0.0) or (amax<=amin) then
    exit;

  s:=_new;

  tick:=floor(charheight/2.0+0.5);
  ylabel:=YBOTTOM-tick-floor(charheight+0.5);

  n:=floor((amax-amin)/step+0.5);

  for i:=0 to n do begin
    v:=amin+conv(i)*step;
    x:=scale(v,amin,amax,XLEFT,XRIGHT);

    _drawvector(x,YBOTTOM,x,YBOTTOM-tick);
    if (i>0) and (i<n) then begin
      _setlinemode(DOTTED);
      _drawvector(x,YBOTTOM,x,YTOP);
      _setlinemode(SOLID);
    end;

    formataxislabel(s,v,step,true);
    plotstr(s,x,ylabel,CENTER);
  end;

  _release(s);
end {drawxaxis};

proc drawyaxis(amin,amax,step:real);
{********************************}
var v:real;
    y,i,n,tick,xlabel:integer;
    s:cpnt;
begin
  if (step<=0.0) or (amax<=amin) then
    exit;

  s:=_new;

  tick:=floor(charheight/2.0+0.5);
  xlabel:=XLEFT-tick-floor(charwidth/2.0+0.5);

  n:=floor((amax-amin)/step+0.5);

  for i:=0 to n do begin
    v:=amin+conv(i)*step;
    y:=scale(v,amin,amax,YBOTTOM,YTOP);

    _drawvector(XLEFT-tick,y,XLEFT,y);
    if (i>0) and (i<n) then begin
      _setlinemode(DOTTED);
      _drawvector(XLEFT,y,XRIGHT,y);
      _setlinemode(SOLID);
    end;

    formataxislabel(s,v,step,true);
    plotstr(s,xlabel,y,RIGHT);
  end;

  _release(s);
end {drawyaxis};
