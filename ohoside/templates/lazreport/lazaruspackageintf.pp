unit LazarusPackageIntf;
{$mode objfpc}{$H+}
interface
procedure RegisterUnit(const AUnitName: string; ARegisterProc: Pointer);
procedure RegisterPackage(const AName: string; ARegisterProc: Pointer);
implementation
procedure RegisterUnit(const AUnitName: string; ARegisterProc: Pointer); begin end;
procedure RegisterPackage(const AName: string; ARegisterProc: Pointer); begin end;
end.
