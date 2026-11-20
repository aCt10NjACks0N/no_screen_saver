program noscr;

uses
  Vcl.Forms,
  Windows,
  frmmain in 'frmmain.pas' {FormNoScreenSaver};

{$R *.res}
{$R noscr_icons.res} // PAUSEDICON; regenerate with icons\ico_to_res.ps1

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := False;
  Application.ShowMainForm := False; 
  Application.CreateForm(TFormNoScreenSaver, FormNoScreenSaver);
  ShowWindow(Application.Handle, SW_HIDE);
  Application.Run;
end.
