TYPE ST_CNC_HMI_Status :
STRUCT
    eState                : E_CNC_State := E_CNC_State.ST_INIT;
    eFault                : E_CNC_Fault := E_CNC_Fault.FAULT_NONE;
    bBusReady             : BOOL := FALSE;
    bAllPowered           : BOOL := FALSE;
    bAllHomed             : BOOL := FALSE;
    bRunning              : BOOL := FALSE;
    bPaused               : BOOL := FALSE;
    bDone                 : BOOL := FALSE;
    bAnyLimitActive       : BOOL := FALSE;
    bEStopActive          : BOOL := FALSE;
    bLimitRecoveryAllowed : BOOL := FALSE;
    rActPosX              : LREAL := 0.0;
    rActPosY              : LREAL := 0.0;
    rActPosZ              : LREAL := 0.0;
    rCartPosX             : LREAL := 0.0;
    rCartPosY             : LREAL := 0.0;
    rCartPosZ             : LREAL := 0.0;
    rPathVel              : LREAL := 0.0;
    diActGCodeLine        : DINT := -1;
    eIpoStatus            : SMC_INT_STATUS := SMC_INT_STATUS.IPO_UNKNOWN;
    eIpoErrorID           : SMC_ERROR := SMC_ERROR.SMC_NO_ERROR;
    eAxisXErrorID         : SMC_ERROR := SMC_ERROR.SMC_NO_ERROR;
    eAxisYErrorID         : SMC_ERROR := SMC_ERROR.SMC_NO_ERROR;
    eAxisZErrorID         : SMC_ERROR := SMC_ERROR.SMC_NO_ERROR;
    dwDriveXErrorID       : DWORD := 0;
    dwDriveYErrorID       : DWORD := 0;
    dwDriveZErrorID       : DWORD := 0;
    eCtrlXErrorID         : SMC_ERROR := SMC_ERROR.SMC_NO_ERROR;
    eCtrlYErrorID         : SMC_ERROR := SMC_ERROR.SMC_NO_ERROR;
    eCtrlZErrorID         : SMC_ERROR := SMC_ERROR.SMC_NO_ERROR;
    udiCycleCount         : UDINT := 0;
END_STRUCT
END_TYPE
