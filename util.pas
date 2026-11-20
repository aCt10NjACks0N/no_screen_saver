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
// Windows silently drops it when the foreground window belongs to an elevated process.
procedure SendKeepAliveKey;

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

procedure SendKeepAliveKey;
var
  Inputs: array [0 .. 1] of TInput;
begin
  FillChar(Inputs, SizeOf(Inputs), 0);
  Inputs[0].Itype := INPUT_KEYBOARD;
  Inputs[0].ki.wVk := VK_F15;
  Inputs[1] := Inputs[0];
  Inputs[1].ki.dwFlags := KEYEVENTF_KEYUP;
  SendInput(Length(Inputs), Inputs[0], SizeOf(TInput));
end;

end.
