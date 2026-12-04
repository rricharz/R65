 {
         *****************
         *               *
         *    floppy     *
         *               *
         *****************

    2019 rricharz (r77@bluewin.ch)

Change floppy disk

Written 2019 to _test the R65 emulator and
to demonstrate the power of R65 Pascal.

Usage:  floppy name drive

  [drive]: disk drive (0,1), no default
}

program floppy;
uses syslib,arglib,filelib;

const afloppy=$c827; { exdos vector }
mem filerr=$db: integer&;

var cyclus,drive: integer;
    name: array[15] of char;
    default: boolean;

proc bcderror(e:integer);
begin
  write(INVVID,'ERROR ',(e shr 4) and 15);
  writeln(e and 15,NORVID);
end;

begin
  cyclus:=0; drive:=0;
  _agetstring(name,default,cyclus,drive);
  _asetfile(name,cyclus,drive,' ');
  call(afloppy);
  if filerr<>0 then bcderror(filerr);
end.
