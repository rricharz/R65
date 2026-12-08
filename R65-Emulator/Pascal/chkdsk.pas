{  ***************************************         }
{  * chkdsk: check and fix a floppy disk *         }
{  ***************************************         }

{  usage: chkdsk [d]      check drive d            }
{         chkdsk [d] /F   check and fix drive d    }

{         Default for d is disk 1                  }

{  2024   rricharz                                 }

{  The directory table has 256 entries of 32 bytes }
{  The disk name is stored in the last entry (255) }
{  The last currently used entry has filtyp=TEND.  }

{$U+}

program chkdsk;
uses syslib,arglib,filelib,writelib;

const aprepdo  = $f4a7;
      aenddo   = $f625;
      agetentx = $f63a;
      putfentp3  = $f583;
      MAXENT   = 255;    {number of entries in table}
      TSECTORS = 4096;   {number of sectors on disk }
      TEND     = chr(0); {end mark last used entry  }

mem
      filtyp   = $0300:char&;
      filloc   = $0313:integer;
      filsiz   = $0315:integer;
      fillnk   = $031e:integer;
      scyfc    = $037c:integer&;

var entry, sector,drive: integer;
    done,default,notok,repair: boolean;

proc checkfilerr;
{***************}
begin
  if FILERR<>0 then begin
    call(aenddo);
    writeln(INVVID,'Cannot read directory',NORVID);
    _abort;
  end;
end;

proc getdrive;
{************}
var i:integer;
{ get drive number, default drive 1 }
begin
  drive:=1; {default drive}
  FILERR:=0;
  if ARGTYPE[_carg]='i' then _agetval(drive,default);
  if (drive<0) or (drive>1) then begin
    writeln(INVVID,'Drive must be 0 or 1',NORVID);
    _abort
  end;
  FILDRV:=drive;
  write('Checking drive ',drive,': ');
  call(aprepdo);
  checkfilerr;
  scyfc:=255; { disk name }
  call(agetentx);
  checkfilerr;
  for i:=0 to 15 do
    write(FILNAM[i]);
  writeln;
end;

proc check;
{*********}
{ check one entry }
var i:integer;
    ok:boolean;
begin
  write(entry+1:3,' ');
  if (fillnk and 255) >= 128 then
    write('[')
  else
    write(' ');
  i:=0;
  while (FILNAM[i]<>' ') and (i<15) do begin
    write(FILNAM[i]);
    i:=i+1;
  end;
  write('.',hexb(FILCYC));
  if (fillnk and 255) >= 128 then
    write('] ')
  else
    write('  ');
  while i<15 do begin
    write(' ');
    i:=i+1;
  end;
  ok:=(sector=filloc);
  write(sector:4,'-',
    (sector+((filsiz+1) shr 8)-1):4,' ');
  sector:=sector+((filsiz+1) shr 8);
  if (filtyp<>TEND) and (FILCYC=0) then begin
    if repair then begin
      FILCYC:=$10;
      call(putfentp3);
      writeln(INVVID,'SET TO .10',NORVID);
    end else begin
      writeln(INVVID,'FILCYC=0',NORVID);
      notok:=true;
    end;
  end else if sector>TSECTORS then begin
    writeln(INVVID,'END OF DISK',NORVID);
    notok:=true;
  end else if (ok) then writeln('OK')
  else begin
    writeln(INVVID,'SECTOR START',NORVID);
    notok:=true;
  end;
end;

begin {main}
{**********}
  done:=false;
  sector:=0;
  entry:=0;
  getdrive;
  repair:=option('R');

  notok:=false;
  scyfc:=entry;
  call(agetentx);
  checkfilerr;
  repeat
    check;
    if filtyp<>TEND then begin
      entry:=entry+1;
      scyfc:=entry;
      call(agetentx);
      checkfilerr;
    end;
    until (filtyp=TEND) or (entry>=MAXENT);
  writeln('Last sector used ', sector,' of ',TSECTORS)
;
  writeln('Last entry used ', entry,' of ',MAXENT);
  if (entry >= MAXENT) then
    writeln(INVVID,'FILE TABLE ON DISK FULL',NORVID);
  if notok then begin
    writeln(INVVID,'INCONSISTENCY FOUND',NORVID);
    writeln('Try CHKDSK /R to repair');
  end;
  call(aenddo);
end.
