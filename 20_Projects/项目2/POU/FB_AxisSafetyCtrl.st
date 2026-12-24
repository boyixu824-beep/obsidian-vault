FUNCTION_BLOCK FB_AxisSafetyCtrl
VAR_IN_OUT
    Axis : AXIS_REF_SM3;
END_VAR
VAR_INPUT
    bEnablePower   : BOOL;          (* Servo regulator power-on request *)
    bDriveStart    : BOOL;          (* CiA 402 quick-stop release / drive start *)
    bReset         : BOOL;          (* Reset drive / SoftMotion errors *)
    bHome          : BOOL;          (* Trigger CiA 402 MC_Home *)
    bStop          : BOOL;          (* Trigger controlled MC_Stop *)
    bUseEStopDec   : BOOL;          (* TRUE: use rEStopDec, FALSE: use rStopDec *)
    bMoveAbs       : BOOL;          (* Trigger single-axis MC_MoveAbsolute *)
    rTargetPos     : LREAL;         (* Target position for MC_MoveAbsolute [mm] *)
    bAllowJog      : BOOL;          (* Enable manual jog only in safe idle/limit-recovery states *)
    bJogFwd        : BOOL;          (* Manual positive jog command *)
    bJogBwd        : BOOL;          (* Manual negative jog command *)
    bLimPos_NC     : BOOL;          (* Fail-safe NC positive HW limit: TRUE = ok, FALSE = tripped *)
    bLimNeg_NC     : BOOL;          (* Fail-safe NC negative HW limit: TRUE = ok, FALSE = tripped *)
    bSetSWLimits   : BOOL;          (* Rising edge applies software limits *)
    bSWLimEnable   : BOOL;          (* Activate software limits *)
    rSWLimPos      : LREAL;         (* Positive software limit [mm] *)
    rSWLimNeg      : LREAL;         (* Negative software limit [mm] *)
    stCfg          : ST_AxisConfig; (* Axis dynamics & homing configuration *)
END_VAR
VAR_OUTPUT
    bBusOk         : BOOL;          (* EtherCAT / CANopen axis communication operational *)
    bPowered       : BOOL;          (* Servo powered on & ready *)
    bInErrorStop   : BOOL;          (* Axis in PLCopen ErrorStop state *)
    bStandStill    : BOOL;          (* Axis in PLCopen StandStill state *)
    bStopping      : BOOL;          (* Axis in PLCopen Stopping state *)
    bStopped       : BOOL;          (* Axis is not moving (Disabled or StandStill or ErrorStop) *)
    bHomeDone      : BOOL;          (* MC_Home Done *)
    bMoveAbsDone   : BOOL;          (* MC_MoveAbsolute Done *)
    bStopDone      : BOOL;          (* MC_Stop Done *)
    bResetDone     : BOOL;          (* MC_Reset Done *)
    bSWLimDone     : BOOL;          (* SMC_SetSoftwareLimits bDone *)
    bLimPosActive  : BOOL;          (* TRUE when positive HW limit tripped *)
    bLimNegActive  : BOOL;          (* TRUE when negative HW limit tripped *)
    bSWLimitActive : BOOL;          (* TRUE when software limit exceeded *)
    bAnyError      : BOOL;          (* Consolidated axis / FB error *)
    eErrorID       : SMC_ERROR;     (* First active SoftMotion FB error ID *)
    dwDriveErrorID : DWORD;         (* Drive-reported CiA 402 error code *)
    rActPos        : LREAL;         (* Actual axis position [mm] *)
END_VAR
VAR
    fbCheckComm    : SMC_CheckAxisCommunication;
    fbReadStatus   : MC_ReadStatus;
    fbReadPos      : MC_ReadActualPosition;
    fbReadAxisErr  : MC_ReadAxisError;
    fbPower        : MC_Power;
    fbReset        : MC_Reset;
    fbSetSWLim     : SMC_SetSoftwareLimits;
    fbHome         : MC_Home;
    fbStop         : MC_Stop;
    fbMoveAbs      : MC_MoveAbsolute;
    fbJog          : MC_Jog;

    bSafeJogFwd    : BOOL;
    bSafeJogBwd    : BOOL;
END_VAR

(* ------------------------------------------------------------------------ *)
(* 1. Fail-safe NC limit switch decoding & bus/status monitoring             *)
(* ------------------------------------------------------------------------ *)
bLimPosActive := NOT bLimPos_NC;
bLimNegActive := NOT bLimNeg_NC;

fbCheckComm(
    Axis    := Axis,
    bEnable := TRUE
);
bBusOk := fbCheckComm.bValid AND fbCheckComm.bOperational;

fbReadStatus(
    Axis   := Axis,
    Enable := TRUE
);

fbReadPos(
    Axis   := Axis,
    Enable := TRUE
);

fbReadAxisErr(
    Axis   := Axis,
    Enable := TRUE
);

(* ------------------------------------------------------------------------ *)
(* 2. Power, Reset & Software Limits (unconditional per-cycle FB calls)     *)
(* ------------------------------------------------------------------------ *)
fbPower(
    Axis         := Axis,
    Enable       := bBusOk,
    bRegulatorOn := bEnablePower AND bBusOk,
    bDriveStart  := bDriveStart AND bBusOk
);

(* MC_Reset must only be triggered when the axis is actually in ErrorStop *)
fbReset(
    Axis    := Axis,
    Execute := bReset AND fbReadStatus.Errorstop
);

fbSetSWLim(
    Axis                  := Axis,
    bExecute              := bSetSWLimits AND bBusOk,
    SWL_Activated         := bSWLimEnable,
    SWL_Positive          := rSWLimPos,
    SWL_Negative          := rSWLimNeg,
    SWL_Error_Deceleration := stCfg.rStopDec,
    SWL_Error_MaxDistance := 5.0
);

(* ------------------------------------------------------------------------ *)
(* 3. Homing, Stop, Single-Axis Move & Directional-Interlocked Jog          *)
(* ------------------------------------------------------------------------ *)
bPowered := fbPower.Status;

fbHome(
    Axis     := Axis,
    Execute  := bHome AND bPowered,
    Position := stCfg.rHomePos
);

fbStop(
    Axis         := Axis,
    Execute      := bStop AND bBusOk,
    Deceleration := SEL(bUseEStopDec, stCfg.rStopDec, stCfg.rEStopDec),
    Jerk         := stCfg.rStopJerk
);

fbMoveAbs(
    Axis         := Axis,
    Execute      := bMoveAbs AND bPowered,
    Position     := rTargetPos,
    Velocity     := stCfg.rPrePosVel,
    Acceleration := stCfg.rPrePosAcc,
    Deceleration := stCfg.rPrePosDec,
    Jerk         := stCfg.rPrePosJerk,
    Direction    := MC_Direction.current,
    BufferMode   := MC_BUFFER_MODE.Aborting
);

(* Directional jog interlock: block further motion into an active HW limit *)
bSafeJogFwd := bAllowJog AND bPowered AND NOT bLimPosActive AND bJogFwd AND NOT bJogBwd;
bSafeJogBwd := bAllowJog AND bPowered AND NOT bLimNegActive AND bJogBwd AND NOT bJogFwd;

fbJog(
    Axis         := Axis,
    JogForward   := bSafeJogFwd,
    JogBackward  := bSafeJogBwd,
    Velocity     := stCfg.rJogVel,
    Acceleration := stCfg.rJogAcc,
    Deceleration := stCfg.rJogDec,
    Jerk         := stCfg.rJogJerk
);

(* ------------------------------------------------------------------------ *)
(* 4. Consolidated Status & Error Aggregation                               *)
(* ------------------------------------------------------------------------ *)
bInErrorStop   := fbReadStatus.Errorstop;
bStandStill    := fbReadStatus.StandStill;
bStopping      := fbReadStatus.Stopping;
bStopped       := fbReadStatus.Disabled OR fbReadStatus.StandStill OR fbReadStatus.Errorstop;
bHomeDone      := fbHome.Done;
bMoveAbsDone   := fbMoveAbs.Done;
bStopDone      := fbStop.Done;
bResetDone     := fbReset.Done;
bSWLimDone     := fbSetSWLim.bDone;
bSWLimitActive := fbReadAxisErr.SWEndSwitchActive;

IF fbReadPos.Valid THEN
    rActPos := fbReadPos.Position;
END_IF;

IF fbReadAxisErr.Valid THEN
    dwDriveErrorID := fbReadAxisErr.AxisErrorID;
ELSE
    dwDriveErrorID := 0;
END_IF;

bAnyError :=
    fbReadStatus.Errorstop OR
    (fbReadAxisErr.Valid AND fbReadAxisErr.AxisError) OR
    fbCheckComm.bError OR
    fbPower.Error OR
    fbHome.Error OR
    fbStop.Error OR
    fbMoveAbs.Error OR
    fbJog.Error OR
    fbSetSWLim.bError;

eErrorID := SMC_ERROR.SMC_NO_ERROR;
IF fbPower.Error THEN
    eErrorID := fbPower.ErrorID;
ELSIF fbHome.Error THEN
    eErrorID := fbHome.ErrorID;
ELSIF fbMoveAbs.Error THEN
    eErrorID := fbMoveAbs.ErrorID;
ELSIF fbStop.Error THEN
    eErrorID := fbStop.ErrorID;
ELSIF fbJog.Error THEN
    eErrorID := fbJog.ErrorID;
ELSIF fbCheckComm.bError THEN
    eErrorID := fbCheckComm.eErrorID;
ELSIF fbReset.Error THEN
    eErrorID := fbReset.ErrorID;
ELSIF fbReadStatus.Error THEN
    eErrorID := fbReadStatus.ErrorID;
ELSIF fbReadAxisErr.Error THEN
    eErrorID := fbReadAxisErr.ErrorID;
END_IF;
