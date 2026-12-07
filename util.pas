unit util;

interface

uses
  Winapi.Windows, System.SysUtils;

type
  EPowerRequestFailed = class(Exception)
  public
    ErrorCode: DWORD;
  end;

  TPowerRequestType = (PowerRequestDisplayRequired = 0, PowerRequestSystemRequired = 1,
    PowerRequestAwayModeRequired = 2, PowerRequestExecutionRequired = 3);
  TPowerRequestTypes = set of TPowerRequestType;

  // Holds one power request (PowerCreateRequest) with any number of request types set on it.
  // Everything is cleared and the handle closed when the last interface reference is released.
  TPowerRequestHandler = class(TInterfacedObject)
  private
    FRequestHandle: THandle;
    FReason: string; // kept alive for the lifetime of the request
    FActiveTypes: TPowerRequestTypes;
  public
    constructor Create(const AReason: string; ATypes: TPowerRequestTypes);
    destructor Destroy; override;
  end;

// Seconds since the last keyboard/mouse input in this session.
function IdleTime: DWORD;

// Presses and releases F15, which counts as user input (resets the idle timer that
// Teams and the screensaver watch) but has no effect in practically any application.
// Returns False only if SendInput rejected it outright. Windows also drops it silently
// when the foreground window is elevated and this process isn't - see ForegroundIsElevated.
function SendKeepAliveKey: Boolean;

// True when this process runs elevated (as administrator).
function IsElevated: Boolean;

// True when the foreground window belongs to an elevated process (e.g. an MMC console such
// as Active Directory Users and Computers), or one whose token can't be read; simulated input
// from a non-elevated process doesn't reach it. ExeName receives that process's file name.
function ForegroundIsElevated(out ExeName: string): Boolean;

// Brings the taskbar (an ordinary, non-elevated window) to the front. Windows only allows
// this from a background app once the user has been idle past the foreground lock timeout
// (200 seconds by default), which is always the case at the keep-alive threshold.
function ActivateTaskbar: Boolean;

implementation

const
  POWER_REQUEST_CONTEXT_VERSION = 0;
  POWER_REQUEST_CONTEXT_SIMPLE_STRING = 1;

type
  TReasonContext = record
    Version: ULONG;
    Flags: DWORD;
    case Boolean of
      False: (SimpleReasonString: PWideChar);
      True: (Detailed: record
          LocalizedReasonModule: HMODULE;
          LocalizedReasonId: ULONG;
          ReasonStringCount: ULONG;
          ReasonStrings: PPWideChar;
        end);
  end;
  PReasonContext = ^TReasonContext;

function PowerCreateRequest(Context: PReasonContext): THandle; stdcall;
  external kernel32 name 'PowerCreateRequest';
function PowerSetRequest(PowerRequest: THandle; RequestType: DWORD): BOOL; stdcall;
  external kernel32 name 'PowerSetRequest';
function PowerClearRequest(PowerRequest: THandle; RequestType: DWORD): BOOL; stdcall;
  external kernel32 name 'PowerClearRequest';

const
  PROCESS_QUERY_LIMITED_INFORMATION = $1000;

function QueryFullProcessImageName(Process: THandle; Flags: DWORD; ExeName: PWideChar;
  var Size: DWORD): BOOL; stdcall; external kernel32 name 'QueryFullProcessImageNameW';

procedure RaisePowerError(const FuncName: string);
var
  Code: DWORD;
  E: EPowerRequestFailed;
begin
  Code := GetLastError;
  E := EPowerRequestFailed.CreateFmt('%s failed with error %d (%s)', [FuncName, Code, SysErrorMessage(Code)]);
  E.ErrorCode := Code;
  raise E;
end;

{ TPowerRequestHandler }

constructor TPowerRequestHandler.Create(const AReason: string; ATypes: TPowerRequestTypes);
var
  Context: TReasonContext;
  T: TPowerRequestType;
begin
  inherited Create;
  FRequestHandle := INVALID_HANDLE_VALUE; // so Destroy is safe if we raise below
  FReason := AReason;

  FillChar(Context, SizeOf(Context), 0);
  Context.Version := POWER_REQUEST_CONTEXT_VERSION;
  Context.Flags := POWER_REQUEST_CONTEXT_SIMPLE_STRING;
  Context.SimpleReasonString := PChar(FReason);

  FRequestHandle := PowerCreateRequest(@Context);
  if FRequestHandle = INVALID_HANDLE_VALUE then
    RaisePowerError('PowerCreateRequest');

  for T in ATypes do
  begin
    if not PowerSetRequest(FRequestHandle, Ord(T)) then
      RaisePowerError('PowerSetRequest');
    Include(FActiveTypes, T);
  end;
end;

destructor TPowerRequestHandler.Destroy;
var
  T: TPowerRequestType;
begin
  if FRequestHandle <> INVALID_HANDLE_VALUE then
  begin
    for T in FActiveTypes do
      PowerClearRequest(FRequestHandle, Ord(T));
    CloseHandle(FRequestHandle);
  end;
  inherited;
end;

function IdleTime: DWORD;
var
  LastInput: TLastInputInfo;
  Elapsed: Int64;
begin
  LastInput.cbSize := SizeOf(LastInput);
  if not GetLastInputInfo(LastInput) then
    Exit(0);
  // Both values are 32-bit tick counts that wrap every ~49.7 days; do the math in
  // Int64 so it never trips overflow checking, and correct for a wrap in between.
  Elapsed := Int64(GetTickCount) - Int64(LastInput.dwTime);
  if Elapsed < 0 then
    Inc(Elapsed, Int64($100000000));
  Result := DWORD(Elapsed div 1000);
end;

function SendKeepAliveKey: Boolean;
var
  Inputs: array [0 .. 1] of TInput;
begin
  FillChar(Inputs, SizeOf(Inputs), 0);
  Inputs[0].Itype := INPUT_KEYBOARD;
  Inputs[0].ki.wVk := VK_F15;
  Inputs[1] := Inputs[0];
  Inputs[1].ki.dwFlags := KEYEVENTF_KEYUP;
  Result := SendInput(Length(Inputs), Inputs[0], SizeOf(TInput)) = UINT(Length(Inputs));
end;

// True if the process is elevated, or if its token can't be read (which, for a process in
// our own session, also means it's at a higher integrity level than we are).
function ProcessIsElevated(Process: THandle): Boolean;
var
  Token: THandle;
  Elevation: TTokenElevation;
  Len: DWORD;
begin
  if not OpenProcessToken(Process, TOKEN_QUERY, Token) then
    Exit(True);
  try
    Result := not GetTokenInformation(Token, TokenElevation, @Elevation, SizeOf(Elevation), Len)
      or (Elevation.TokenIsElevated <> 0);
  finally
    CloseHandle(Token);
  end;
end;

function IsElevated: Boolean;
begin
  Result := ProcessIsElevated(GetCurrentProcess);
end;

function ForegroundIsElevated(out ExeName: string): Boolean;
var
  Wnd: HWND;
  Pid, Size: DWORD;
  Process: THandle;
  Buf: array [0 .. MAX_PATH] of WideChar;
begin
  ExeName := '';
  Wnd := GetForegroundWindow;
  if Wnd = 0 then
    Exit(False); // nothing in front (e.g. locked); nothing to switch away from
  GetWindowThreadProcessId(Wnd, Pid);
  ExeName := Format('process %d', [Pid]);
  Process := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, Pid);
  if Process = 0 then
    Exit(True);
  try
    Size := Length(Buf);
    if QueryFullProcessImageName(Process, 0, Buf, Size) then
      ExeName := ExtractFileName(Buf);
    Result := ProcessIsElevated(Process);
  finally
    CloseHandle(Process);
  end;
end;

function ActivateTaskbar: Boolean;
var
  Taskbar: HWND;
begin
  Taskbar := FindWindow('Shell_TrayWnd', nil);
  Result := (Taskbar <> 0) and SetForegroundWindow(Taskbar);
end;

end.
