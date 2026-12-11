{ This file was automatically created by Lazarus. Do not edit!
  This source is only used to compile and install the package.
 }

unit ohoside;

{$warn 5023 off : no warning about unused units}
interface

uses
  ohosideutils, ohosproject, ohoshelperform, ohosfinalizer, ohosideregister, 
  LazarusPackageIntf;

implementation

procedure Register;
begin
  RegisterUnit('ohosideregister', @ohosideregister.Register);
end;

initialization
  RegisterPackage('ohoside', @Register);
end.
