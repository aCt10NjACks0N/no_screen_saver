unit util;

interface

uses
  System.SysUtils, System.Classes, System.Types, Windows;

type
  EXECUTION_STATE = DWORD;

const
  ES_SYSTEM_REQUIRED = $00000001;
  ES_DISPLAY_REQUIRED = $00000002;
  ES_USER_PRESENT = $00000004;
  ES_AWAYMODE_REQUIRED = $00000040;
  ES_CONTINUOUS = $80000000;

  const
  POWER_REQUEST_CONTEXT_VERSION = 0;
  POWER_REQUEST_CONTEXT_DETAILED_STRING = 2;
  POWER_REQUEST_CONTEXT_SIMPLE_STRING = 1;

function SetThreadExecutionState(esFlags: EXECUTION_STATE): EXECUTION_STATE;
  stdcall; external 'kernel32.dll' name 'SetThreadExecutionState';

type
  PReasonContext = ^TReasonContext;

  EOsFunc = class(Exception);
  EOFNoFileinfo = class(EOsFunc);

  EPowerRequestFailed = class(EOsFunc)
    ErrorCode: Word;
  end;

  TReasonContext = record
    Version: LongINT;
    Flags: DWORD;
    case Boolean of
      False:
        (SimpleReasonString: PWideChar;
        );
      True:
        (Detailed: record LocalizedReasonModule: HMODULE;
          LocalizedReasonId: LongINT;
          ReasonStringCount: LongINT;
          ReasonStrings: PPWideChar;
        end;
        );
  end;

  TPowerRequestType = (PowerRequestDisplayRequired = 0, PowerRequestSystemRequired = 1, PowerRequestAwayModeRequired = 2,
    PowerRequestExecutionRequired = 3);

type
  TPowerCreateRequest = function(_Context: PReasonContext): THandle; stdcall;
  TPowerSetRequest = function(_Handle: THandle; _RequestType: TPowerRequestType): LongBool; stdcall;
  TPowerClearRequest = function(_Handle: THandle; _RequestType: TPowerRequestType): LongBool; stdcall;

type
  TPowerRequestHandler = class(TInterfacedObject, IInterface)
  private
    FDllHandle: HMODULE;
    FRequestHandle: THandle;
    PowerCreateRequest: TPowerCreateRequest;
    PowerSetRequest: TPowerSetRequest;
    PowerClearRequest: TPowerClearRequest;
    FContext: TReasonContext;
    FReason: array [0 .. 255] of WideChar;
  public
    constructor Create(const _Reason: WideString; _RequestType: TPowerRequestType);
    destructor Destroy; override;
  end;

implementation


constructor TPowerRequestHandler.Create(const _Reason: WideString; _RequestType: TPowerRequestType);
var
  LastError: DWORD;
  Error: EPowerRequestFailed;
begin
  inherited Create;
  FDllHandle := SafeLoadLibrary('C:\Windows\System32\kernel32.dll');
  PowerCreateRequest := GetProcAddress(FDllHandle, 'PowerCreateRequest');
  PowerSetRequest := GetProcAddress(FDllHandle, 'PowerSetRequest');
  PowerClearRequest := GetProcAddress(FDllHandle, 'PowerClearRequest');
  if not Assigned(PowerCreateRequest) or not Assigned(PowerSetRequest) or not Assigned(PowerClearRequest) then
    raise EOsFunc.Create(('Could not initialize the PowerXxxxRequest functions from kernel32.'));

  Assert(Length(_Reason) < 255);
  Move(_Reason[1], FReason[0], Length(_Reason) * SizeOf(WideChar) + 1);

  FContext.Version := POWER_REQUEST_CONTEXT_VERSION;
  FContext.Flags := POWER_REQUEST_CONTEXT_SIMPLE_STRING;
  FContext.SimpleReasonString := @FReason[0];

  FRequestHandle := PowerCreateRequest(@FContext);
  if FRequestHandle = INVALID_HANDLE_VALUE then
  begin
    LastError := GetLastError;
    if LastError <> 0 then
      Error := EPowerRequestFailed.CreateFmt(('PowerCreateRequest failed with error code %d. (%s)'), [LastError, SysErrorMessage(LastError)])
    else
      Error := EPowerRequestFailed.CreateFmt(('PowerCreateRequest failed with error code %d. (unknown error)'), [LastError]);
    Error.ErrorCode := LastError;
    raise Error;
  end;

  if not PowerSetRequest(FRequestHandle, _RequestType) then
  begin
    LastError := GetLastError;
    if LastError <> 0 then
      Error := EPowerRequestFailed.CreateFmt(('PowerCreateRequest failed with error code %d. (%s)'), [LastError, SysErrorMessage(LastError)])
    else
      Error := EPowerRequestFailed.CreateFmt(('PowerCreateRequest failed with error code %d. (unknown error)'), [LastError]);
    Error.ErrorCode := LastError;
    raise Error;
  end;
end;

destructor TPowerRequestHandler.Destroy;
begin
  if FRequestHandle <> INVALID_HANDLE_VALUE then
    CloseHandle(FRequestHandle);
  if FDllHandle <> 0 then
    FreeLibrary(FDllHandle);
  inherited;
end;

end.
