unit frmmain;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.ExtCtrls, Vcl.Menus, util;

type
  TFormNoScreenSaver = class(TForm)
    TrayIcon: TTrayIcon;
    PopupMenu: TPopupMenu;
    MenuItemQuit: TMenuItem;
    procedure FormCreate(Sender: TObject);
    procedure MenuItemQuitClick(Sender: TObject);
  private
    { Private declarations }
    FBlocker: IInterface;
    procedure AppMessage(var Msg: TMsg; var handled: Boolean);
  public
    { Public declarations }
  end;

var
  FormNoScreenSaver: TFormNoScreenSaver;

implementation

{$R *.dfm}

function SetPowerRequest(const _Reason: WideString; _RequestType: TPowerRequestType): IInterface;
begin
  Result := TPowerRequestHandler.Create(_Reason, _RequestType);
end;

function BlockScreenSaver(const _Reason: WideString): IInterface;
begin
  Result := SetPowerRequest(_Reason, PowerRequestDisplayRequired);
end;

procedure TFormNoScreenSaver.AppMessage(var Msg: TMsg; var handled: Boolean);
begin
  if (Msg.Message = WM_SYSCOMMAND) and (Msg.wParam = SC_SCREENSAVE) then
    handled := True;
end;

procedure TFormNoScreenSaver.FormCreate(Sender: TObject);
var
ExecuteResult: Int64;
begin
  Application.OnMessage := AppMessage;
  Height := 0;
  Width := 0;
  Self.Hide;
  WindowState := wsMinimized;
  TrayIcon.Visible := True;

  ShowWindow(Application.Handle, SW_Hide);
//  FBlocker := BlockScreenSaver('none');

  ExecuteResult := SetThreadExecutionState(ES_CONTINUOUS or ES_SYSTEM_REQUIRED or ES_DISPLAY_REQUIRED);
end;

procedure TFormNoScreenSaver.MenuItemQuitClick(Sender: TObject);
begin
  SetThreadExecutionState(ES_CONTINUOUS);
  FBlocker := nil;
  Close;
end;

end.
