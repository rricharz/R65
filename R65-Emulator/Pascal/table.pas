{ TABLE: simple speadsheet program

  Usage:
  TABLE filespec
                                    }

program table;
uses syslib, arglib, strlib, striolib, txtgrlib,
     mouselib, writelib, teklib;

const
  MAXROWS     = 100;
  MAXCOLS     = 8;
  SCREENWIDTH = 56;

  T_TEXT      = 1;
  T_INTEGER   = 2;
  T_REAL      = 3;
  T_DATE      = 4;
  T_SUM       = 5;

  CUP         = chr($1a);
  CDOWN       = chr($18);
  CLEFT       = chr($03);
  CRIGHT      = chr($16);
  RUP         = chr($02);
  RDOWN       = chr($08);
  RUBOUT      = chr($7f);
  ENTER       = chr($0d);
  TAB         = chr($09);

  { TABLE commands }
  CEDIT   = chr($05);  { Ctrl+E: edit cell }
  CADD    = chr($01);  { Ctrl+A: add row after }
  CINSERT = chr($0e);  { Ctrl+N: insert row before }
  CDELETE = chr($04);  { Ctrl+D: delete row }
  CSAVE   = chr($13);  { Ctrl+S: save and continue }
  CQUIT   = chr($11);  { Ctrl+Q: save and quit }
  CKILL   = chr($0b);  { Ctrl+K: quit without saving }
  CPRINT  = chr($10);  { Ctrl+P: print table }
  CGRAPH  = chr($07);  { Ctrl+G: Tektronix graph }

  XLEFT   = 150;
  XRIGHT  = 983;
  YBOTTOM = 100;
  YTOP    = 700;

mem LEDREG=$1432: array[7] of char&;

var f:                  file;
    filename:           cpnt;
    cyclus,drive:       integer;
    datarow:            array[MAXROWS] of cpnt;
    ncols,i,lineno:     integer;
    colsize:            array[MAXCOLS] of integer;
    coltype:            array[MAXCOLS] of integer;
    colx:               array[MAXCOLS] of integer;
    totalmode:          array[MAXCOLS] of integer;
    titles:             cpnt;
    tablewidth, nrows:  integer;
    acc1,acc2:          cpnt;
    sumcolumn:          integer;
    emptyrow:           cpnt;
    firstrow:           integer;
    currow,curcol:      integer;
    editing, modified:  boolean;
    validationfail:     boolean;
    hastotals:          boolean;
    totalrow:           cpnt;
    datalines:          integer;
    status:             char;

{$I ITEKPLOT:P}

func fabs(x:real):real;
{*********************}
begin
  if x<0. then fabs:=-x else fabs:=x;
end;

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

{proc drawxaxis(amin,amax,step:real);}
{********************************}
{ var v:real;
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
end; } {drawxaxis}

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

func fieldreal(p0:cpnt):real;
{***************************}
var a:real;
    negative:boolean;
    p: cpnt;
begin
  a:=0.0;
  p:=p0;
  negative:=p[0]='-';
  if negative then p:=p+1;

  while (p[0]<>',') and (p[0]<>ENDMARK) do begin
    if p[0]<>'.' then
      a:=a*10.0+conv(ord(p[0])-ord('0'));
    p:=p+1;
  end;

  a:=a/100.0;

  if negative then a:=-a;
  fieldreal:=a;
end;

func getplotvalue(i,j:integer;
                  var v:real):boolean;
{**********************************}
{ Get numeric value from row i,
  column j. Return false if empty. }

var p:cpnt;
begin
  p:=datarow[i]+(colx[j]-1);

  while p[0]=' ' do p:=p+1;

  if (p[0]=',') or (p[0]=ENDMARK) then
    getplotvalue:=false
  else begin
    v:=fieldreal(p);
    getplotvalue:=true;
  end;
end {getplotvalue};

proc drawtablexaxis(spacing:real);
{*******************************}
var i,k,x,tick,ylabel,interval:integer;
    distance:real;
    s,p:cpnt;
begin
  s:=_new;

  tick:=floor(charheight/2.0+0.5);
  ylabel:=YBOTTOM-tick-floor(charheight+0.5);

  { Calculate minimum label interval }

  distance:=conv(colsize[0]+6)*charwidth;
  interval:=floor(distance/spacing)+1;

  { Draw ticks and labels }

  i:=0;
  while i<nrows do begin

    x:=XLEFT+floor((conv(i)+0.5)*spacing+0.5);

    { Copy field from column 1 }

    p:=datarow[i]+(colx[0]-1);
    _strcpy('',s);

    for k:=0 to colsize[1]-1 do
      write(@s,p[k]);

    { Draw tick and label }

    _drawvector(x,YBOTTOM,x,YBOTTOM-tick);
    plotstr(s,x,ylabel,CENTER);

    i:=i+interval;
  end;

  _release(s);

end {drawtablexaxis};

proc drawtabletitle(j:integer);
{****************************}
var p:cpnt;
begin
  p:=titles+(colx[j]-1);
  plotstr(p,(XLEFT+XRIGHT) div 2,
           (YTOP+MAXY) div 2,CENTER);
end {drawtabletitle};

proc plotcolumn(j:integer);
{*************************}
var i,x,y,yzero,barwidth:integer;
    xl,xr:integer;
    v,vmin,vmax:real;
    ymin,ymax,ystep:real;
    spacing:real;
    found:boolean;
begin
  { Check column type }

  if (coltype[j]<>T_REAL) and
     (coltype[j]<>T_SUM) then
    exit;

  { Find minimum and maximum }

  found:=false;

  for i:=0 to nrows-1 do begin
    if getplotvalue(i,j,v) then begin
      if not found then begin
        vmin:=v;
        vmax:=v;
        found:=true;
      end
      else begin
        if v<vmin then vmin:=v;
        if v>vmax then vmax:=v;
      end;
    end;
  end;

  if not found then exit;

  { Start Tektronix terminal }

  if not _trystarttek then exit;

  plotchsize(2);

  { Normalize vertical axis }

  normalize(vmin,vmax,true,
            ymin,ymax,ystep);

  { Draw frame and vertical axis }

  _drawrectangle(XLEFT,YBOTTOM,XRIGHT,YTOP);
  drawtabletitle(j);
  drawyaxis(ymin,ymax,ystep);

  { Calculate column geometry }

  spacing:=conv(XRIGHT-XLEFT)/conv(nrows);
  barwidth:=floor(0.75*spacing+0.5);

  drawtablexaxis(spacing);

  yzero:=scale(0.0,ymin,ymax,YBOTTOM,YTOP);

  { Draw columns }

  for i:=0 to nrows-1 do begin
    if getplotvalue(i,j,v) then begin

      x:=XLEFT+floor((conv(i)+0.5)*spacing+0.5);
      y:=scale(v,ymin,ymax,YBOTTOM,YTOP);

      xl:=x-barwidth div 2;
      xr:=xl+barwidth;

      if y>yzero then
        _drawrectangle(xl,yzero,xr,y)
      else if y<yzero then
        _drawrectangle(xl,y,xr,yzero);

    end;
  end;

  { Park cursor }

  _moveto(0,MAXY-25);
  _endtek;

end {plotcolumn};

proc signalerror; forward;

proc showerror(message:cpnt);
{***************************}
begin
  if editing then begin
    validationfail:=true;
    signalerror;
  end
  else begin
    write(INVVID,message);
    if nrows>=0 then write(' at line ',lineno,
                              ', row ',nrows+1);
    writeln(NORVID);
    _abort;
  end;
end;

proc setnumlin(l,c:integer);
{**************************}
mem numlin=$1789: integer&;
    numchr=$178a: integer&;
begin
  numlin:=l; numchr:=c;
end;

proc writetableline(s:cpnt; selectedcol:integer);
{*********************************************}
var i,j:integer;
begin
  i:=0;
  j:=0;

  { Left border }
  if (selectedcol=0) or (selectedcol=-2) then
    write(INVVID);
  _writetxtgr(TGR_UP+TGR_DOWN);

  { First field }
  if (selectedcol<>0) and (selectedcol<>-2) then
    write(NORVID);

  while s[i]<>ENDMARK do begin
    if s[i]=',' then begin
      { Separator belongs to both adjacent cells }
      if (j=selectedcol) or
         (j=selectedcol-1) or
         (selectedcol=-2) then
        write(INVVID)
      else
        write(NORVID);

      _writetxtgr(TGR_UP+TGR_DOWN);
      j:=j+1;

      if (j=selectedcol) or (selectedcol=-2) then
        write(INVVID)
      else
        write(NORVID);
    end
    else
      write(s[i]);
    i:=i+1;
  end;

  { Right border }
  if (selectedcol=ncols-1) or (selectedcol=-2) then
    write(INVVID)
  else
    write(NORVID);

  _writetxtgr(TGR_UP+TGR_DOWN);
  write(NORVID);
end;

proc _delay10msec(time:integer);
{******************************}
mem
{$I IHIDDENMEM}
var i:integer;
begin
  for i:=1 to time do
    emucom:=6;
end;

func initfile: file;
{******************}
var default: boolean;
begin
  cyclus  :=  0;
  drive :=  1;
  default :=  true;
  _sgetstring(filename, _carg, default);
  _ssetsubtype(filename,'D', true);
  _agetval(cyclus,    default);
  _agetval(drive,     default);
  _strfio(filename, cyclus, drive);
  openr(f);
  initfile  :=  f;
end;

func validatedate(s:cpnt;pos:integer):boolean;
{*******************************************}
var i,j,n,limit:integer;
    sep:char;
begin
  validatedate:=false;
  i:=pos;

  { Empty date is allowed }
  if (s[i]=',') or (s[i]=ENDMARK) then begin
    validatedate:=true;
    exit;
  end;

  { First component: day or month }
  j:=i;
  n:=0;
  while (s[i]>='0') and (s[i]<='9') do begin
    n:=n*10+ord(s[i])-ord('0');
    i:=i+1;
  end;

  sep:=s[i];
  if (sep<>'.') and (sep<>'/') then exit;
  if (i-j<1) or (i-j>2) then exit;

  if sep='.' then limit:=31 else limit:=12;
  if (n<1) or (n>limit) then exit;

  if i-j=1 then begin
    _strinsc('0',j,s);
    i:=i+1;
  end;

  i:=i+1;
  j:=i;
  n:=0;

  { Second component: month or day }
  while (s[i]>='0') and (s[i]<='9') do begin
    n:=n*10+ord(s[i])-ord('0');
    i:=i+1;
  end;

  if s[i]<>sep then exit;
  if (i-j<1) or (i-j>2) then exit;

  if sep='.' then limit:=12 else limit:=31;
  if (n<1) or (n>limit) then exit;

  if i-j=1 then begin
    _strinsc('0',j,s);
    i:=i+1;
  end;

  i:=i+1;

  { Year: exactly four digits }
  for j:=1 to 4 do begin
    if (s[i]<'0') or (s[i]>'9') then exit;
    i:=i+1;
  end;

  if (s[i]<>',') and (s[i]<>ENDMARK) then exit;

  validatedate:=true;
end;

func validateinteger(s:cpnt):boolean;
{***********************************}
var i:integer;
begin
  validateinteger:=false;
  i:=0;

  if s[i]='-' then i:=i+1;

  if (s[i]=',') or (s[i]=ENDMARK) then begin
    if i<>0 then exit;
    validateinteger:=true;
    exit;
  end;

  while (s[i]<>',') and (s[i]<>ENDMARK) do begin
    if (s[i]<'0') or (s[i]>'9') then exit;
    i:=i+1;
  end;

  validateinteger:=true;
end;

proc rightjustify(s:cpnt;start,len,width:integer);
{**********************************************}
var i,n:integer;
begin
  n:=width-len;

  for i:=len-1 downto 0 do
    s[start+i+n]:=s[start+i];

  for i:=0 to n-1 do
    s[start+i]:=' ';
end;

func validatereal(s:cpnt;pos:integer):boolean;
{********************************************}
var i,j,k,n,decimals:integer;
    negative:boolean;
begin
  validatereal:=false;
  i:=pos;
  negative:=false;

  { Empty field }
  if (s[i]=',') or (s[i]=ENDMARK) then begin
    validatereal:=true;
    exit;
  end;

  { Optional minus }
  if s[i]='-' then begin
    negative:=true;
    i:=i+1;
  end;

  { Count integer digits }
  j:=i;
  while (s[i]>='0') and (s[i]<='9') do
    i:=i+1;

  { Insert zero before decimal point if needed }
  if i=j then begin
    if s[i]<>'.' then exit;
    _strinsc('0',i,s);
    i:=i+1;
  end;

  { Remove unnecessary leading zeros }
  j:=pos;
  if negative then j:=j+1;

  while (s[j]='0') and
        (s[j+1]>='0') and (s[j+1]<='9') do
    _strdelc(j,s);

  { Find decimal point or end of field }
  i:=j;
  while (s[i]>='0') and (s[i]<='9') do
    i:=i+1;

  if (s[i]=',') or (s[i]=ENDMARK) then
    _strinsc('.',i,s)
  else if s[i]<>'.' then exit;

  i:=i+1;
  decimals:=0;

  while (s[i]>='0') and (s[i]<='9') do begin
    decimals:=decimals+1;
    i:=i+1;
  end;

  if decimals>2 then exit;
  if (s[i]<>',') and (s[i]<>ENDMARK) then exit;

  { Complete two decimal places }
  while decimals<2 do begin
    _strinsc('0',i,s);
    i:=i+1;
    decimals:=decimals+1;
  end;

  { Remove minus sign from zero }
  if negative then begin
    j:=pos+1;
    while (s[j]='0') or (s[j]='.') do
      j:=j+1;

    if (s[j]=',') or (s[j]=ENDMARK) then
      _strdelc(pos,s);
  end;

  validatereal:=true;
end;

func add(a,b,r:cpnt;size:integer):boolean;
{****************************************}
var
  a1,b1,t:cpnt;
  i,j,k,n,carry,cmp:integer;
  sa,sb,negative,subtract:boolean;
begin
  add:=false;
  if (size<4) or (size>16) then exit;

  { Determine signs }
  a1:=a;
  b1:=b;
  sa:=false;
  sb:=false;
  if a1[0]='-' then begin
    sa:=true;
    a1:=a1+1;
  end;
  if b1[0]='-' then begin
    sb:=true;
    b1:=b1+1;
  end;

  { Find ends of input fields }
  i:=0;
  while (a1[i]<>ENDMARK) and (a1[i]<>',') do i:=i+1;
  j:=0;
  while (b1[j]<>ENDMARK) and (b1[j]<>',') do j:=j+1;

  { Check decimal points }
  if (i<4) or (j<4) then exit;
  if (a1[i-3]<>'.') or (b1[j-3]<>'.') then exit;

  subtract:=sa<>sb;
  negative:=sa;

  { For subtraction, larger magnitude first }
  if subtract then begin
    if i>j then
      cmp:=1
    else if i<j then
      cmp:=-1
    else
      cmp:=_strncmp(a1,b1,i);

    if cmp<0 then begin
      t:=a1;
      a1:=b1;
      b1:=t;
      k:=i;
      i:=j;
      j:=k;
      negative:=sb;
    end;
  end;

  { Prepare result }
  for k:=0 to size-1 do r[k]:='0';
  r[size]:=ENDMARK;
  r[size-3]:='.';

  { Add or subtract digits from right to left }
  i:=i-1;
  j:=j-1;
  k:=size-1;
  carry:=0;

  while k>=0 do begin
    if k=size-3 then
      k:=k-1
    else begin
      if (i>=0) and (a1[i]='.') then i:=i-1;
      if (j>=0) and (b1[j]='.') then j:=j-1;

      n:=carry;

      if i>=0 then begin
        if (a1[i]<'0') or (a1[i]>'9') then exit;
        n:=n+ord(a1[i])-ord('0');
        i:=i-1;
      end;

      if j>=0 then begin
        if (b1[j]<'0') or (b1[j]>'9') then exit;
        if subtract then
          n:=n-ord(b1[j])+ord('0')
        else
          n:=n+ord(b1[j])-ord('0');
        j:=j-1;
      end;

      if n<0 then begin
        n:=n+10;
        carry:=-1;
      end
      else begin
        carry:=n div 10;
        n:=_mod(n,10);
      end;

      r[k]:=chr(ord('0')+n);
      k:=k-1;
    end;
  end;

  { Overflow or unprocessed input }
  if (i>=0) or (j>=0) or (carry<>0) then exit;

  { Remove leading zeros, keeping one integer digit }
  k:=0;
  while (r[k]='0') and (k<size-4) do k:=k+1;

  { Check if result is zero }
  if r[k]='0' then begin
    if (r[k+2]='0') and (r[k+3]='0') then
      negative:=false;
  end;

  { Check width including possible minus sign }
  if negative and (size-k+1>size) then exit;

  { Move result to beginning }
  i:=0;
  if negative then begin
    r[0]:='-';
    i:=1;
  end;

  while r[k]<>ENDMARK do begin
    r[i]:=r[k];
    i:=i+1;
    k:=k+1;
  end;
  r[i]:=ENDMARK;

  add:=true;
end;

proc calculatesum(s:cpnt);
{***********************}
var a,b,t,p:cpnt;
    i,k,n,start:integer;
begin
  if sumcolumn<0 then exit;

  a:=acc1;
  b:=acc2;
  _strcpy('0.00',a);

  for i:=0 to ncols-1 do begin
    if coltype[i]=T_REAL then begin
      start:=colx[i]-1;
      p:=s+start;

      { Skip leading blanks }
      while p[0]=' ' do p:=p+1;

      { Ignore empty fields }
      if (p[0]<>',') and (p[0]<>ENDMARK) then begin
        if not add(a,p,b,16) then begin
          showerror('TABLE: SUM overflow');
          exit;
        end;
        t:=a;
        a:=b;
        b:=t;
      end;
    end;
  end;

  { Locate SUM field }
  start:=colx[sumcolumn]-1;


  { Check result fits }
  n:=_strlen(a);
  if n>colsize[sumcolumn] then begin
    showerror('TABLE: SUM field too small');
     exit;
  end;

  { Write right-justified result }
  for k:=0 to colsize[sumcolumn]-1 do
    s[start+k]:=' ';

  for k:=0 to n-1 do
    s[start+colsize[sumcolumn]-n+k]:=a[k];
end;

proc calculatesumt(j:integer);
{************* **************}
var a,b,t,p,s:cpnt;
    i,k,n,start:integer;
    overflow:boolean;
begin
  a:=acc1;
  b:=acc2;
  _strcpy('0.00',a);
  overflow:=false;
  start:=colx[j]-1;

  i:=0;
  while (i<nrows) and not overflow do begin
    s:=datarow[i];
    p:=s+start;

    { Skip leading blanks }
    while p[0]=' ' do p:=p+1;

    { Ignore empty fields }
    if (p[0]<>',') and (p[0]<>ENDMARK) then begin
      if add(a,p,b,16) then begin
        t:=a;
        a:=b;
        b:=t;
      end
      else
        overflow:=true;
    end;

    i:=i+1;
  end;

  n:=_strlen(a);

  { Check result fits }
  if overflow or (n>colsize[j]) then begin
    for k:=0 to colsize[j]-1 do
      totalrow[start+k]:='*';
  end
  else begin
    { Write right-justified result }
    for k:=0 to n-1 do
      totalrow[start+colsize[j]-n+k]:=a[k];
  end;
end;

proc writetrend(j:integer; b0:real);
{********************************}
var p:cpnt;
    i,n,start:integer;
    direction:char;
    b: real;
begin
  b:=b0;
  start:=colx[j]-1;

  direction:='^';
  if b<0.0 then begin
    direction:='v';
    b:=-b;
  end;

  acc1[0]:=ENDMARK;
  write(@acc1,b:colsize[j]-1:2);

  { Skip leading blanks }
  p:=acc1;
  while p[0]=' ' do p:=p+1;

  { Determine zero trend after rounding }
  if _strcmp(p,'0.00')=0 then
    direction:='=';

  totalrow[start]:=direction;

  n:=_strlen(p);

  { Check width, reserving one character }
  if n>colsize[j]-1 then begin
    for i:=1 to colsize[j]-1 do
      totalrow[start+i]:='*';
  end
  else begin
    { Write right-justified result }
    for i:=0 to n-1 do
      totalrow[start+colsize[j]-n+i]:=p[i];
  end;
end;

func datevalue(s:cpnt):real;
{**************************}
var d,m,y,i,n:integer;
    days:real;
    leap:boolean;
begin
  d:=10*(ord(s[0])-ord('0'))+ord(s[1])-ord('0');
  m:=10*(ord(s[3])-ord('0'))+ord(s[4])-ord('0');

  { American date format }
  if s[2]='/' then begin
    i:=d;
    d:=m;
    m:=i;
  end;

  y:=0;
  for i:=6 to 9 do
    y:=10*y+ord(s[i])-ord('0');

  { Days in preceding years }
  n:=y-1;
  days:=365.0*conv(n)+conv(n div 4)
        -conv(n div 100)+conv(n div 400);

  { Determine leap year }
  leap:=(_mod(y,4)=0) and
        ((_mod(y,100)<>0) or (_mod(y,400)=0));

  { Days in preceding months }
  for i:=1 to m-1 do begin
    if i=2 then begin
      days:=days+28.0;
      if leap then days:=days+1.0;
    end
    else if (i=4) or (i=6) or (i=9) or (i=11) then
      days:=days+30.0
    else
      days:=days+31.0;
  end;

  datevalue:=days+conv(d);
end;

proc calculatetrend(j:integer);
{*****************************}
var i,n,start,first:integer;
    s,p:cpnt;
    x,y,sx,sy,sxx,sxy,d,b,basedate:real;
begin
  start:=colx[j]-1;
  totalrow[start]:='?';

  first:=nrows-totalmode[j];
  if first<0 then first:=0;

  n:=0;
  sx:=0.0;
  sy:=0.0;
  sxx:=0.0;
  sxy:=0.0;

  for i:=first to nrows-1 do begin
    s:=datarow[i];
    p:=s+start;

    { Skip leading blanks }
    while p[0]=' ' do p:=p+1;

    { Ignore empty fields }
    if (p[0]<>',') and (p[0]<>ENDMARK) then begin
      if coltype[0]=T_DATE then begin
        x:=datevalue(s+(colx[0]-1));
        if n=0 then basedate:=x;
        x:=(x-basedate)/365.25;
      end
      else
        x:=conv(i-first);
      y:=fieldreal(p);

      sx:=sx+x;
      sy:=sy+y;
      sxx:=sxx+x*x;
      sxy:=sxy+x*y;
      n:=n+1;
    end;
  end;

  { Check sufficient observations }
  if n<2 then exit;

  { Calculate slope }
  d:=conv(n)*sxx-sx*sx;
  if d=0.0 then exit;

  b:=(conv(n)*sxy-sx*sy)/d;

  { Format and display result }
  writetrend(j,b);
end;

proc calculatetotals;
{*******************}
var j:integer;
begin
  if not hastotals then exit;

  _strcpy(emptyrow,totalrow);

  for j:=0 to ncols-1 do begin
    if totalmode[j]=1 then
      calculatesumt(j)
    else if totalmode[j]>1 then
      calculatetrend(j);
  end;
end;

proc validaterow(s:cpnt);
{***********************}
var i,j,k,start,len:integer;
begin
  i:=0;

  for j:=0 to ncols-1 do begin
    k:=0;
    start:=i;

    { Validate field }
    if coltype[j]=T_DATE then
      if not validatedate(s,start) then begin
        showerror('TABLE: Invalid date');
        exit;
      end;

    if coltype[j]=T_INTEGER then
      if not validateinteger(s+start) then begin
        showerror('TABLE: Invalid integer');
        exit;
      end;

    if coltype[j]=T_REAL then
      if not validatereal(s,start) then begin
        showerror('TABLE: Invalid real');
        exit;
      end;

    { Find end of current field }
    while (s[i]<>',') and (s[i]<>ENDMARK) do begin
      k:=k+1;
      i:=i+1;
    end;

    { Check field width }
    if k>colsize[j] then begin
      showerror('TABLE: Field width');
      exit;
    end;

    { Check separator }
    if j<ncols-1 then begin
      if s[i]<>',' then begin
        showerror('TABLE: Missing field');
        exit;
      end;
    end
    else
      if s[i]<>ENDMARK then begin
        showerror('TABLE: Too many fields');
        exit;
      end;

    len:=k;

    { Expand field with trailing blanks }
    while k<colsize[j] do begin
      _strinsc(' ',i,s);
      i:=i+1;
      k:=k+1;
    end;

    { Right justify numeric fields }
    if (coltype[j]=T_INTEGER) or (coltype[j]=T_REAL)
    then
      rightjustify(s,start,len,colsize[j]);

    { Advance past separator }
    if j<ncols-1 then i:=i+1;
  end;
  calculatesum(s);
end;

proc readrows(f:file);
{********************}
var eof:boolean;
    len:integer;
begin
  nrows:=0;
  eof:=false;

  while not eof do begin
    len:=_strread(f,datarow[nrows],eof);
    lineno := lineno + 1;

    if len>0 then begin
      if nrows>=MAXROWS then
        showerror('TABLE: Too many rows');

      validaterow(datarow[nrows]);

      nrows:=nrows+1;
    end;
  end;
  if nrows=0 then begin
    _strcpy(emptyrow,datarow[0]);
    nrows:=1;
    currow:=0;
    firstrow:=0;
  end;
end;

proc parsetitle(s:cpnt;len:integer);
{*********************************}
var i,j,k,x:integer;
begin
  if _strncmp(s,'TITLE=',6)<>0 then
    showerror('TABLE: TITLE expected');


  i:=6;
  for j:=0 to ncols-1 do begin
    x:=colx[j]-1;
    k:=0;

    while (i<len) and (s[i]<>',') do begin
      if k>=colsize[j] then
        showerror('TABLE: Title too long');

      titles[x+k]:=s[i];
      k:=k+1;
      i:=i+1;
    end;

    while k<colsize[j] do begin
      titles[x+k]:=' ';
      k:=k+1;
    end;

    if j<ncols-1 then begin
      if (i>=len) or (s[i]<>',') then
        showerror('TABLE: Missing title');

      titles[x+colsize[j]]:=',';
      i:=i+1;
    end;
  end;

  if i<>len then
    showerror('TABLE: Too many titles');

  titles[tablewidth-2]:=ENDMARK;
end;

proc parsetype(s:cpnt;len:integer);
{********************************}
var i,j,k,t:integer;
begin
  sumcolumn := -1;
  if _strncmp(s,'TYPE=',5)<>0 then
    showerror('TABLE: TYPE expected');

  i:=5;
  for j:=0 to ncols-1 do begin
    k:=i;
    while (i<len) and (s[i]<>',') do i:=i+1;

    s[i]:=ENDMARK;

    t:=0;
    if _strcmp(s+k,'TEXT')=0 then t:=T_TEXT
    else if _strcmp(s+k,'INTEGER')=0 then t:=T_INTEGER
    else if _strcmp(s+k,'REAL')=0 then t:=T_REAL
    else if _strcmp(s+k,'DATE')=0 then t:=T_DATE
    else if _strcmp(s+k,'SUM')=0 then t:=T_SUM;

    if t=0 then
      showerror('TABLE: Invalid TYPE');

    coltype[j]:=t;
    if t=T_SUM then begin
      if sumcolumn>=0 then
        showerror('TABLE: Multiple SUM columns');
      sumcolumn:=j;
    end;
    i:=i+1;
  end;

  if i<>len+1 then
    showerror('TABLE: Wrong number of types');
end;

proc parsetotal(s:cpnt; len:integer);
{*********************************}
var i,j,k,n,t:integer;
begin
  i:=6;

  for j:=0 to ncols-1 do begin
    k:=i;
    while (i<len) and (s[i]<>',') do i:=i+1;

    s[i]:=ENDMARK;

    t:=0;
    if i>k then begin
      if _strcmp(s+k,'SUM')=0 then
        t:=1
      else if _strncmp(s+k,'TREND',5)=0 then begin
        k:=k+5;
        n:=0;
        while k<i do begin
          if (s[k]<'0') or (s[k]>'9') then
            showerror('TABLE: Invalid TREND');
          n:=10*n+ord(s[k])-ord('0');
          if n>MAXROWS then
            showerror('TABLE: Invalid TREND');
          k:=k+1;
        end;
        if n<2 then
          showerror('TABLE: Invalid TREND');
        t:=n;
      end
      else
        showerror('TABLE: Invalid TOTAL');

      if (coltype[j]<>T_REAL) and
         (coltype[j]<>T_SUM) then
        showerror('TABLE: Invalid total type');

      hastotals:=true;
    end;

    totalmode[j]:=t;

    if j<ncols-1 then begin
      if i>=len then
        showerror('TABLE: Invalid TOTAL');
      i:=i+1;
    end;
  end;

  if i<>len then
    showerror('TABLE: Invalid TOTAL');
end;

proc parse(f:file);
{*****************}
var s:cpnt;
    eof:boolean;
    len,i,j,n,x:integer;
begin
  s:=_new;
  len:=_strread(f,s,eof);
  lineno := lineno + 1;

  if _strncmp(s,'SIZE=',5)<>0 then
    showerror('TABLE: SIZE expected');

  i:=5;
  ncols:=0;
  x:=1;

  while (i<len) and (ncols<MAXCOLS) do begin

    { Read decimal column width }
    n:=0;
    while (i<len) and (s[i]<>',') do begin
      if (s[i]<'0') or (s[i]>'9') then
        showerror('TABLE: Invalid SIZE');

      n:=n*10+ord(s[i])-ord('0');
      i:=i+1;
    end;

    if n=0 then
      showerror('TABLE: Invalid column width');

    colsize[ncols]:=n;
    colx[ncols]:=x;
    x:=x+n+1;
    ncols:=ncols+1;

    if (i<len) and (s[i]=',') then i:=i+1;
  end;

  tablewidth:=x;

  if x>SCREENWIDTH then
    showerror('TABLE: Table too wide');

  len:=_strread(f,s,eof);
  lineno := lineno + 1;
  parsetype(s,len);

  len:=_strread(f,s,eof);
  lineno := lineno + 1;
  parsetitle(s,len);

  { Optional TOTAL specification }
  hastotals:=false;
  for j:=0 to ncols-1 do totalmode[j]:=0;

  len:=_strread(f,s,eof);
  lineno:=lineno+1;

  if _strncmp(s,'TOTAL=',6)=0 then begin
    parsetotal(s,len);

    len:=_strread(f,s,eof);
    lineno:=lineno+1;
  end;

  datalines:=12;
  if hastotals then datalines:=10;

  if _strcmp(s,'DATA=')<>0 then
    showerror('TABLE: DATA expected');

  nrows:=0;
  readrows(f);

  _release(s);
end;

proc showstatus;
{**************}
var r,c:integer;
begin
  r:=currow+1;
  c:=curcol+1;

  LEDREG[0]:=chr(ord('0')+r div 100);
  LEDREG[1]:=chr(ord('0')+_mod(r div 10,10));
  LEDREG[2]:=chr(ord('0')+_mod(r,10));
  LEDREG[3]:='-';
  LEDREG[4]:=chr(ord('0')+c div 10);
  LEDREG[5]:=chr(ord('0')+_mod(c,10));
  LEDREG[6]:=' ';
  LEDREG[7]:=status;
end;

proc showdata;
{*************}
var i,row:integer;
begin
  for i:=0 to datalines-1 do begin
    _setcursor(0,i+3);
    row:=firstrow+i;

    if row<nrows then begin
      if row=currow then
        writetableline(datarow[row],curcol)
      else
        writetableline(datarow[row],-1);
    end
    else
      writetableline(emptyrow,-1);
  end;

  showstatus;
  _parkcursor;
end;

proc signalerror;
{***************}
var i:integer;
begin
  for i:=1 to 3 do begin
    _setcursor(0,currow-firstrow+3);
    writetableline(datarow[currow],-2);
    {_syncscreen;}
    _delay10msec(10);

    _setcursor(0,currow-firstrow+3);
    writetableline(datarow[currow],-1);
    {_syncscreen;}
    _delay10msec(10);
  end;
  showdata;
end;

proc showtotals;
{***************}
begin
  if hastotals then begin
    _setcursor(0,14);
    writetableline(totalrow,-1);
    _parkcursor;
  end;
end;

proc showtable;
{*************}
var i:integer;
begin
  _htxtgr(0,tablewidth-1,0,CYAN);
  _htxtgr(0,tablewidth-1,2,CYAN);
  _htxtgr(0,tablewidth-1,15,CYAN);

  if hastotals then
    _htxtgr(0,tablewidth-1,13,CYAN);

  _vtxtgr(tablewidth-1,0,15,CYAN);

  for i:=0 to ncols-1 do
    _vtxtgr(colx[i]-1,0,15,CYAN);

  _setcursor(0,1);
  writetableline(titles,-1);

  if hastotals then begin
    calculatetotals;
    showtotals;
  end;

  showdata;
end;

proc prepareemptyrow;
{*******************}
var i:integer;
begin
  for i:=0 to tablewidth-3 do
    emptyrow[i]:=' ';

  for i:=1 to ncols-1 do
    emptyrow[colx[i]-2]:=',';

  emptyrow[tablewidth-2]:=ENDMARK;
end;

proc insertrow(pos:integer);
{**************************}
var i:integer;
    p:cpnt;
begin
  if nrows>=MAXROWS then begin
    signalerror;
    exit;
  end;

  { Save spare string pointer }
  p:=datarow[nrows];

  { Shift pointers down }
  for i:=nrows downto pos+1 do
    datarow[i]:=datarow[i-1];

  datarow[pos]:=p;
  _strcpy(emptyrow,p);

  nrows:=nrows+1;
  currow:=pos;
  modified:=true;
  status:='U';
  showstatus;

  if currow<firstrow then firstrow:=currow;
  if currow>=firstrow+datalines then
    firstrow:=currow-datalines+1;

  calculatetotals
  showtotals;
  showdata;
end;

proc movecell(key:char);
{*********************}
begin
  if key=CUP then begin
    if currow>0 then
      currow:=currow-1;
  end;

  if key=CDOWN then begin
    if currow<nrows-1 then
      currow:=currow+1;
  end;

  if key=CLEFT then begin
    if curcol>0 then
      curcol:=curcol-1;
  end;

  if key=CRIGHT then begin
    if curcol<ncols-1 then
      curcol:=curcol+1;
  end;

  if key=TAB then begin
    if curcol<ncols-1 then
      curcol:=curcol+1
    else begin
      curcol:=0;
      if currow<nrows-1 then
        currow:=currow+1
      else if nrows<MAXROWS then
        insertrow(nrows);
    end;
  end;

  if currow<firstrow then
    firstrow:=currow;

  if currow>=firstrow+datalines then
    firstrow:=currow-datalines+1;

  showdata;
end;

proc draweditcell(s:cpnt; len,cursorpos:integer);
{***********************************************}
var i:integer;
begin
  _setcursor(colx[curcol],currow-firstrow+3);
  write(INVVID);

  for i:=0 to colsize[curcol]-1 do begin
    if i<len then
      write(s[i])
    else
      write(' ');
  end;

  write(NORVID);

  _setcursor(colx[curcol]+cursorpos,
             currow-firstrow+3);
end;

proc geteditcell(s:cpnt);
{***********************}
var i,start,len:integer;
    rowpnt:cpnt;
begin
  start:=colx[curcol]-1;
  len:=colsize[curcol];
  rowpnt:=datarow[currow];

  { Skip leading spaces }
  if (coltype[curcol]=T_INTEGER) or
     (coltype[curcol]=T_REAL) then begin
    while (len>0) and (rowpnt[start]=' ')
    do begin
      start:=start+1;
      len:=len-1;
    end;
  end
  else begin
    { Remove trailing spaces }
    while (len>0) and
          (rowpnt[start+len-1]=' ') do
      len:=len-1;
  end;

  for i:=0 to len-1 do
    s[i]:=rowpnt[start+i];

  s[len]:=ENDMARK;
end;

func acceptcell(editstr:cpnt):boolean;
{***********************************}
var s,rowpnt:cpnt;
    i,j,k,n,start,len:integer;
begin
  acceptcell:=false;
  s:=_new;
  rowpnt:=datarow[currow];
  k:=0;

  for j:=0 to ncols-1 do begin
    if j=curcol then begin
      { Copy edited field }
      i:=0;
      while editstr[i]<>ENDMARK do begin
        s[k]:=editstr[i];
        k:=k+1;
        i:=i+1;
      end;
    end
    else begin
      { Copy existing field without padding }
      start:=colx[j]-1;
      len:=colsize[j];

      { Remove leading spaces from numeric fields }
      if (coltype[j]=T_INTEGER) or
         (coltype[j]=T_REAL) or
         (coltype[j]=T_SUM) then begin
        while (len>0) and (rowpnt[start]=' ') do begin
          start:=start+1;
          len:=len-1;
        end;
      end;

      { Remove trailing spaces }
      while (len>0) and
            (rowpnt[start+len-1]=' ') do
        len:=len-1;

      for n:=0 to len-1 do begin
        s[k]:=rowpnt[start+n];
        k:=k+1;
      end;
    end;

    { Add field separator }
    if j<ncols-1 then begin
      s[k]:=',';
      k:=k+1;
    end;
  end;

  s[k]:=ENDMARK;

  { Validate and normalize temporary row }
  validationfail:=false;
  validaterow(s);

  if not validationfail then begin
    _strcpy(s,rowpnt);
    acceptcell:=true;
  end;

  _release(s);
end;

func editcell(firstkey:char; clickpos:integer;
        var mode,x,y:integer):char;
{*********************************************}
var editstr:cpnt;
    key:char;
    done,finish,scrollerror:boolean;
    len,cursorpos,i:integer;
begin
  LEDREG[7]:='E';
  editstr:=_new;
  scrollerror:=false;

  if firstkey=ENTER then
    geteditcell(editstr)
  else if firstkey=chr(0) then
    editstr[0]:=ENDMARK
  else begin
    editstr[0]:=firstkey;
    editstr[1]:=ENDMARK;
  end;

  len:=_strlen(editstr);
  cursorpos:=len;
  if clickpos>=0 then begin
    cursorpos:=clickpos;
    if cursorpos>len then cursorpos:=len;
  end;

  done:=false;
  draweditcell(editstr,len,cursorpos);

  repeat
    _waitinput(mode,x,y,key);
    finish:=false;

    if _isesc then begin
      key:=chr(0);
      mode:=0;
      done:=true;
    end
    else begin

      { Ignore repeated scrolling after an error }
      if scrollerror and
         ((key=RUP) or (key=RDOWN)) then begin
        key:=chr(0);
        mode:=0;
      end;

      case key of
        RUBOUT: begin
          if cursorpos>0 then begin
            for i:=cursorpos-1 to len-1 do
              editstr[i]:=editstr[i+1];
            len:=len-1;
            cursorpos:=cursorpos-1;
            scrollerror:=false;
          end;
        end;

        CLEFT: begin
          if cursorpos>0 then
            cursorpos:=cursorpos-1
          else
            finish:=true;
        end;

        CRIGHT: begin
          if cursorpos<len then
            cursorpos:=cursorpos+1
          else
            finish:=true;
        end

        else begin
          if (key>=' ') and (key<chr(127)) then begin
            if len<colsize[curcol] then begin
              for i:=len downto cursorpos do
                editstr[i+1]:=editstr[i];

              editstr[cursorpos]:=key;
              len:=len+1;
              cursorpos:=cursorpos+1;
              scrollerror:=false;
            end;
          end
          else if key<>chr(0) then
            finish:=true;
        end
      end;

      { Mouse click within the editing cell }
      if mode=1 then begin
        if (y=currow-firstrow+3) and
          (x>=colx[curcol]) and
          (x<=colx[curcol]+colsize[curcol]) then begin
          cursorpos:=x-colx[curcol];
          if cursorpos>len then cursorpos:=len;
          key:=chr(0);
          mode:=0;
        end
        else
          finish:=true;
      end;

      if finish then begin
        if key=CKILL then
          done:=true
        else if acceptcell(editstr) then begin
          modified:=true;
          status:='U';
          showstatus;
          calculatetotals;
          showtotals;
          done:=true;
        end
        else begin
          if (key=RUP) or (key=RDOWN) then
            scrollerror:=true;
          draweditcell(editstr,len,cursorpos);
        end;
      end
      else
        draweditcell(editstr,len,cursorpos);
    end;
  until done;

  _release(editstr);
  showdata;
  editcell:=key;
end;

proc selectcell(x,y:integer);
{************************}
var j,r:integer;
begin
  if (y<3) or (y>14) then exit;

  r:=firstrow+y-3;
  if r>=nrows then exit;

  for j:=0 to ncols-1 do begin
    if (x>=colx[j]) and
       (x<colx[j]+colsize[j]) then begin
      currow:=r;
      curcol:=j;
      showdata;
      exit;
    end;
  end;
end;


proc deleterow;
{**************}
var i:integer;
    p:cpnt;
begin
  if nrows=0 then exit;

  p:=datarow[currow];

  { Shift pointers up }
  for i:=currow to nrows-2 do
    datarow[i]:=datarow[i+1];

  nrows:=nrows-1;
  datarow[nrows]:=p;

  if currow>=nrows then
    currow:=nrows-1;

  if currow<0 then currow:=0;

  if firstrow>0 then
    if firstrow+datalines>nrows then
      firstrow:=firstrow-1;

  modified:=true;
  status:='U';
  showstatus;
  calculatetotals;
  showtotals;
  showdata;
end;

proc save;
{********}
var fr,fw:file;
    i,j,k,start,len:integer;
    p:cpnt;
    eof: boolean;
begin
  { Open original file }
  _strfio(filename,cyclus,drive);
  openr(fr);

  { Create new file cycle }
  cyclus:=0;
  _strfio(filename,cyclus,drive);
  openw(fw);

  { Copy complete header, including DATA= }
  p:=_new;
  repeat
    len:=_strread(fr,p,eof);
    writeln(@fw,p);
  until _strcmp(p,'DATA=')=0;
  _release(p);

  close(fr);

  { Write data rows }
  for i:=0 to nrows-1 do begin
    p:=datarow[i];

    for j:=0 to ncols-1 do begin
      start:=colx[j]-1;
      len:=colsize[j];

      { Remove leading blanks from numbers }
      if (coltype[j]=T_INTEGER) or
         (coltype[j]=T_SUM) or
         (coltype[j]=T_REAL) then begin
        while (len>0) and (p[start]=' ') do begin
          start:=start+1;
          len:=len-1;
        end;
      end;

      { Remove trailing blanks }
      while (len>0) and
            (p[start+len-1]=' ') do
        len:=len-1;

      for k:=0 to len-1 do
        write(@fw,p[start+k]);

      if j<ncols-1 then
        write(@fw,',');

    end;

    writeln(@fw);
  end;

  close(fw);
  modified:=false;
  status:='5';
  showstatus;
end;

proc printborder;
{****************}
var i,j:integer;
begin
  write(@PRINTER,'     +');
  for i:=0 to ncols-1 do begin
    for j:=1 to colsize[i]+2 do
      write(@PRINTER,'-');
    write(@PRINTER,'+');
  end;
  writeln(@PRINTER);
end;

proc printline(s:cpnt);
{*********************}
var i:integer;
begin
  write(@PRINTER,'     | ');
  i:=0;
  while s[i]<>ENDMARK do begin
    if s[i]=',' then
      write(@PRINTER,' | ')
    else
      write(@PRINTER,s[i]);
    i:=i+1;
  end;
  writeln(@PRINTER,' |');
end;

proc printtable;
{***************}
mem FILCYC = $0311: integer&;
var i:integer;
begin
  { Save first to obtain a valid file cycle }
  if modified then save;

  { Filename and cycle }
  writeln(@PRINTER,'     ',filename,'.',hexb(FILCYC));
  writeln(@PRINTER);

  { Title }
  printborder;
  printline(titles);
  printborder;

  { Data }
  for i:=0 to nrows-1 do
    printline(datarow[i]);

  { Totals }
  if hastotals then begin
    printborder;
    printline(totalrow);
  end;

  printborder;
  writeln(@PRINTER);
  status:='P';
  showstatus;
end;

proc tableinput;
{**************}
var mode,x,y:integer;
    key:char;
    done:boolean;
begin
  done := false;
  editing := true;

  repeat
    _waitinput(mode,x,y,key);

    { Start editing if required }
    if key=CEDIT then begin
      if coltype[curcol]=T_SUM then
        signalerror
      else
        key:=editcell(ENTER,-1,mode,x,y);
    end
    else if (key>=' ') and (key<chr(127)) then begin
      if coltype[curcol]=T_SUM then
        signalerror
      else
        key:=editcell(key,-1,mode,x,y);
    end;

    if mode=1 then begin
      if (y=currow-firstrow+3) and
        (x>=colx[curcol]) and
        (x<=colx[curcol]+colsize[curcol]) then begin
        key:=editcell(ENTER,x-colx[curcol],mode,x,y);
      end
      else
        selectcell(x,y);
    end;

    { Execute the returned command }
    case key of
      RDOWN:
        if firstrow+datalines<nrows then begin
          firstrow:=firstrow+1;
          showdata;
        end;

      RUP:
        if firstrow>0 then begin
          firstrow:=firstrow-1;
          showdata;
        end;

      CUP,CDOWN,CLEFT,CRIGHT,TAB:
        movecell(key);

      CADD: begin
          insertrow(currow+1);
          curcol:=0;
          showdata;
        end;

      CINSERT: begin
          insertrow(currow);
          curcol:=0;
          showdata;
        end;

      CDELETE:
        deleterow;

      CSAVE:
        save;

      CPRINT:
          printtable;

      CGRAPH:
          plotcolumn(curcol);

      CQUIT: begin
          if modified then save;
          done:=true;
        end;

      CKILL:
        done:=true
    end;

  until done;
end;

begin
  for i:=0 to MAXROWS do { alloc. MAXROWS+1 strings }
    datarow[i]:=_new;
  filename := _new;
  titles := _new;
  acc1 := _new;
  acc2 := _new;
  emptyrow:=_new;
  totalrow:=_new;
  status:=' ';
  editing := false;
  validationfail:= false;
  modified := false;
  f:=initfile;
  nrows := -1;
  lineno := 0;
  parse(f);
  close(f);

  firstrow := 0;
  currow := 0;
  curcol := 0;
  prepareemptyrow;
  setnumlin($0f,$37);
  write(HOM,CSC);
  showtable;
  tableinput;

  for i:=0 to 7 do
    LEDREG[i]:=' ';
  setnumlin($54,$2f);
  write(HOM,CSC);
end.


