{ ***************************************
  *                                     *
  * COPY filename, source, destination) *
  *                                     *
  ***************************************

  2019 rricharz
  2023 RR: Added wildcard handling
  2024 RR: Small improvements
  2026 RR: New version using RALIB

  Usage
    COPY filename,sdrive,ddrive
    COPY filename,1 diskname            }

{$U+}

program copy;
uses syslib,arglib,wildlib,filelib,ralib,writelib;

const MAXLINES = 13;

mem   filsa=$031a,
      filea=$031c,
      filsa1=$0331: integer;
      filtyp=$0300: char&;

var name,savename,nname,olddname: array[15] of char;
    ii,fcount:integer;
    cyclus,scyclus,drive,ddrive: integer;
    ncyclus,ndrive: integer;
    default,dummy: boolean;
    ch,k: char;
    entry: integer;
    last, found, changed: boolean;
    var fin,fout:file;

proc error(x:integer); forward;

func isblockf(nm: array[15] of char): boolean;
{********************************************}
var j: integer;
begin
  j:=0;
  while (nm[j]<>':') and (j<14) do j:=j+1;
  if nm[j]=':' then
    begin
      if nm[j+1]='R' then isblockf:=true
      else isblockf:=false
    end
  else
    isblockf := true;
end;

proc getdiskname(var nm1:array[15] of char;
                                  drv: integer);
{**********************************************}
const aprepdo  = $f4a7;
      agetentx = $f63a;
      aenddo   = $f625;
      MAXENT   = 255;
mem   SCYFC    = $037c: integer&;
var   i: integer;
begin
  FILDRV := drv;
  call(aprepdo);
  if FILERR<>0 then error(FILERR);
  SCYFC := MAXENT;
  call(agetentx);
  if FILERR<>0 then error(FILERR);
  for i:=0 to 15 do
    nm1[i]:=FILNAM[i];
  call(aenddo);
end;

func change_disk(nm: array[15] of char;
                          drv: integer):boolean;
{**********************************************}
const afloppy = $c827;
var i:integer;
    newdname: array[15] of char;
    equal:boolean;
begin
  for i:=0 to 15 do
    FILNM1[i]:=nm[i];
  FILDRV:=drv;
  FILERR:=0;
  call(afloppy);
  change_disk:=(FILERR=0);
end;

proc error(x:integer);
{********************}
begin
  writeln;
  writeln(INVVID,'COPY: file error ',
    (x shr 4),(x and 15),NORVID);
  if fin<>NULLDEV then close(fin);
  if fout<>NULLDEV then close(fout);
  if changed then dummy:=change_disk(olddname,0);
  _abort;
end {error};

proc serror(s:cpnt);
{******************}
begin
  writeln(INVVID,s,NORVID);
  if fin<>NULLDEV then close(fin);
  if fout<>NULLDEV then close(fout);
  if changed then dummy:=change_disk(olddname,0);
  _abort;
end;

proc copyfile;
{************}
var i,size,value: integer;
begin

  if isblockf(name) then begin
    fin :=_attach(name,cyclus,drive,
                FREAD+FSILENT,0,0,'R');
    size:=_getsize;
    cyclus:=FILCYC;
    _write_label;
    writeln('=');

    fout:=_attach(name,cyclus,ddrive,
                    FNEW+FSILENT,size,0,'R');

    for i:=0 to size - 1 do begin
      getbyte(fin,i,value);
      if FILERR<>0 then serror('READ error');
      putbyte(fout,i,value);
      if FILERR<>0 then serror('WRITE error');
    end;

  end else begin
    _asetfile(name,cyclus,drive,' ');
   openr(fin);
    _write_label;
   writeln('=');
   FILCY1:=FILCYC;
   FILDRV:=ddrive;
   openw(fout);
   repeat
     read(@fin,ch);
     if (ch<>chr(31)) and (ch<>chr(0)) then
       write(@fout,ch);
   until (ch=EOF) or (ch=chr(31));
   write(@fout,EOF);
  end;

  if fin<>NULLDEV then close(fin);
  if fout<>NULLDEV then close(fout);
end;

func haswildcard(nm1:array[15] of char): boolean;
{***********************************************}
var kk:integer;
begin
  haswildcard:=false;
  for kk:=0 to 15 do
    if (nm1[kk]='*') or (nm1[kk]='?') then
      haswildcard:=true;
end;

{ **** main **** }

begin
  changed:=false;
  fin:=NULLDEV;
  fout:=NULLDEV;
  cyclus:=0;
  drive:=255;
  _agetstring(name,default,cyclus,drive);
  scyclus:=cyclus;

  if (drive<0) or (drive>1) then
    serror('Specify source drive (0 or 1)');

  if (ARGTYPE[_carg]='i') or
              (ARGTYPE[_carg]=chr(0)) then begin

    _agetval(ddrive,default); {destination drive}
    if default then
      serror('Specify destination drive (0 or 1)');
    if (ddrive<0) or (ddrive>1) then
      serror('Destination drive must be 0 or 1');
    if drive=ddrive then
      serror(
  'Source and destination drives must be different');

  end else begin

    if ARGTYPE[_carg]<>'s' then
      serror('Specify destination drive (0 or 1)');
    ncyclus:=0;
    ndrive:=0;
    _agetstring(nname,default,ncyclus,ndrive);
    if drive<>1 then
      serror('Source drive must be 1');
    getdiskname(olddname,0);
    changed:=true;
    if change_disk(nname,0)=false then
      serror('Specified disk unknown');
    ddrive:=0;

  end;

  if haswildcard(name) then begin
    fcount:=0; last:=false; entry:= 0;
    while (entry<NUMENTRIES) and not last do begin
      cyclus:=scyclus;
      _findentry(name,drive,entry,found,last);
      if found and (not last) and
        ((scyclus=0) or (scyclus=FILCYC)) then begin
        for ii:=0 to 15 do begin
          savename[ii]:=name[ii];
          name[ii]:=FILNAM[ii];
        end;
        cyclus:=FILCYC;
        copyfile;
        fcount:=fcount+1;
        for ii:=0 to 15 do
          name[ii]:=savename[ii];
      end;
    end;
      if fcount=0 then writeln('No files copied')
      else writeln(fcount, ' files copied');
  end else
    copyfile;

  if changed then dummy:=change_disk(olddname,0);
end.

