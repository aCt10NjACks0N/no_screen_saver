unit frmmain;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.ExtCtrls, Vcl.Menus, Vcl.StdCtrls, util;

type
  TFormNoScreenSaver = class(TForm)
    TrayIcon: TTrayIcon;
    PopupMenu: TPopupMenu;
    MenuItemQuit: TMenuItem;
    Panel1: TPanel;
    Panel2: TPanel;
    MemoMessages: TMemo;
    ButtonHide: TButton;
    ButtonQuit: TButton;
    MenuItemShowMgs: TMenuItem;
    MenuItemPause: TMenuItem;
    MenuItemSep: TMenuItem;
    TimerIdleCheck: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure MenuItemQuitClick(Sender: TObject);
    procedure MenuItemShowMgsClick(Sender: TObject);
    procedure MenuItemPauseClick(Sender: TObject);
    procedure ButtonHideClick(Sender: TObject);
    procedure TimerIdleCheckTimer(Sender: TObject);
  private
    FBlocker: IInterface;
    FPaused: Boolean;
    FQuitting: Boolean;
    FRunningElevated: Boolean;
    procedure StartKeepAwake;
    procedure StopKeepAwake;
    procedure SetPaused(Value: Boolean);
    procedure UpdateTrayIcon;
    procedure Log(const Msg: string);
    procedure WMQueryEndSession(var Msg: TWMQueryEndSession); message WM_QUERYENDSESSION;
  end;

var
  FormNoScreenSaver: TFormNoScreenSaver;

implementation

{$R *.dfm}

const
  // teams marks you away after 5 minutes without input; nudge well before that.
  IdleThresholdSecs = 240;
  PowerRequestReason = 'No Screensaver is keeping the display on';

function LoadSmallIcon(const ResName: string): HICON;
begin
  Result := LoadImage(HInstance, PChar(ResName), IMAGE_ICON,
    GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), LR_DEFAULTCOLOR);
end;

procedure TFormNoScreenSaver.Log(const Msg: string);
begin
  MemoMessages.Lines.Add(FormatDateTime('yyyy-mm-dd hh:nn:ss AM/PM', Now) + ' - ' + Msg);
end;

procedure TFormNoScreenSaver.StartKeepAwake;
begin
  // windows 11
  SetThreadExecutionState(ES_CONTINUOUS or ES_SYSTEM_REQUIRED or ES_DISPLAY_REQUIRED);

  // windows 10 - shows up in "powercfg /requests"
  try
    FBlocker := TPowerRequestHandler.Create(PowerRequestReason,
      [PowerRequestDisplayRequired, PowerRequestSystemRequired, PowerRequestExecutionRequired]);
  except
    on E: Exception do
      Log('Power request failed: ' + E.Message);
  end;

  // keeps teams from showing you as away
  TimerIdleCheck.Enabled := True;
end;

procedure TFormNoScreenSaver.StopKeepAwake;
begin
  TimerIdleCheck.Enabled := False;
  FBlocker := nil; // releases the power request
  SetThreadExecutionState(ES_CONTINUOUS);
end;

procedure TFormNoScreenSaver.SetPaused(Value: Boolean);
begin
  FPaused := Value;
  if FPaused then
  begin
    StopKeepAwake;
    Log('Paused - screensaver, sleep and teams idle behave normally');
  end
  else
  begin
    StartKeepAwake;
    Log('Running - keeping the display awake and Teams active');
  end;
  MenuItemPause.Checked := FPaused;
  UpdateTrayIcon;
end;

procedure TFormNoScreenSaver.UpdateTrayIcon;
const
  IconNames: array [Boolean] of string = ('MAINICON', 'PAUSEDICON');
  Hints: array [Boolean] of string = ('No Screensaver - active', 'No Screensaver - paused');
var
  IconHandle: HICON;
begin
  IconHandle := LoadSmallIcon(IconNames[FPaused]);
  if IconHandle <> 0 then
    TrayIcon.Icon.Handle := IconHandle; // TIcon takes ownership and frees the previous one
  TrayIcon.Hint := Hints[FPaused];
end;

procedure TFormNoScreenSaver.FormCreate(Sender: TObject);
begin
  Height := 0;
  Width := 0;
  Self.Hide;
  WindowState := wsMinimized;
  ShowWindow(Application.Handle, SW_HIDE);
  TrayIcon.Visible := True;
  FRunningElevated := IsElevated;
  SetPaused(False);
end;

procedure TFormNoScreenSaver.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  // The title-bar X hides to the tray like the Hide button; only Quit or Windows shutting down exits
  CanClose := FQuitting;
  if not CanClose then
    ButtonHideClick(Sender);
end;

procedure TFormNoScreenSaver.WMQueryEndSession(var Msg: TWMQueryEndSession);
begin
  FQuitting := True; // never block shutdown/logoff
  inherited; //by calling inherited it should answer yes to any shutdown/restart message, if not add Msg.Result := 1
end;

procedure TFormNoScreenSaver.ButtonHideClick(Sender: TObject);
begin
  Height := 0;
  Width := 0;
  Self.Hide;
  WindowState := wsMinimized;
  TrayIcon.Visible := True;
end;

procedure TFormNoScreenSaver.MenuItemShowMgsClick(Sender: TObject);
begin
  Height := 300;
  Width := 650;
  Self.Show;
  WindowState := wsNormal;
end;

procedure TFormNoScreenSaver.MenuItemPauseClick(Sender: TObject);
begin
  SetPaused(not FPaused);
end;

procedure TFormNoScreenSaver.MenuItemQuitClick(Sender: TObject);
begin
  FQuitting := True;
  StopKeepAwake;
  Close;
end;

procedure TFormNoScreenSaver.TimerIdleCheckTimer(Sender: TObject);
var
  ExeName: string;
begin
  if IdleTime < IdleThresholdSecs then
    Exit;

  // Windows drops simulated keys aimed at an elevated window (e.g. MMC consoles such as
  // Active Directory Users and Computers) unless we're elevated too, so Teams would go Away.
  // Bring the taskbar to the front first so the key lands on an ordinary window.
  if not FRunningElevated and ForegroundIsElevated(ExeName) then
  begin
    if ActivateTaskbar then
      Log('Moved focus from elevated ' + ExeName + ' to the taskbar so the keep-alive key counts')
    else
      Log('Could not move focus away from elevated ' + ExeName + ' - Teams may show Away');
  end;

  if not SendKeepAliveKey then
    Log('Keep-alive key failed: ' + SysErrorMessage(GetLastError));
end;

end.
