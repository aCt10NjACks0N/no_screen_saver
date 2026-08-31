program noscr;

uses
  Vcl.Forms,
  Windows,
  frmmain in 'frmmain.pas' {FormNoScreenSaver};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TFormNoScreenSaver, FormNoScreenSaver);
  ShowWindow(Application.Handle, SW_HIDE);
  Application.Run;
end.
