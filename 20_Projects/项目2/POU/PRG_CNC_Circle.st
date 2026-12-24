PROGRAM PRG_CNC_Circle
VAR
    (* Axis safety wrappers for SoftMotion axes Axis_X, Axis_Y, Axis_Z in Device Tree *)
    fbAxisX            : FB_AxisSafetyCtrl;
    fbAxisY            : FB_AxisSafetyCtrl;
    fbAxisZ            : FB_AxisSafetyCtrl;

    (* SoftMotion CNC interpolation & 3-axis gantry kinematics *)
    fbInterpolator     : SMC_Interpolator;
    fbTrafoGantry3     : SMC_TRAFO_Gantry3;
    fbTrafoFGantry3    : SMC_TRAFOF_Gantry3;
    fbPrePosTrafo      : SMC_TRAFO_Gantry3;
    fbCtrlX            : SMC_ControlAxisByPos;
    fbCtrlY            : SMC_ControlAxisByPos;
    fbCtrlZ            : SMC_ControlAxisByPos;

    (* Edge triggers *)
    fbTrigHome         : R_TRIG;
    fbTrigStart        : R_TRIG;
    fbTrigStop         : R_TRIG;
    fbTrigReset        : R_TRIG;

    (* State timers *)
    fbTimerBusStable   : TON;
    fbTimerEnable      : TON;
    fbTimerHome        : TON;
    fbTimerStop        : TON;
    fbTimerReset       : TON;
    fbTimerEStopCut    : TON;

    (* State machine & fault latching *)
    eState             : E_CNC_State := E_CNC_State.ST_INIT;
    eFault             : E_CNC_Fault := E_CNC_Fault.FAULT_NONE;

    (* Homing & motion completion latches *)
    bHomedX            : BOOL := FALSE;
    bHomedY            : BOOL := FALSE;
    bHomedZ            : BOOL := FALSE;
    bPrePosXDone       : BOOL := FALSE;
    bPrePosYDone       : BOOL := FALSE;
    bStopFromCnc       : BOOL := FALSE;
    bErrorNeedStop     : BOOL := FALSE;
    bAnyStopIpoPrev    : BOOL := FALSE;
    bFaultJustEntered  : BOOL := FALSE;

    (* Per-cycle command signals to FBs *)
    bPowerCmd          : BOOL := FALSE;
    bDriveStartCmd     : BOOL := FALSE;
    bResetCmd          : BOOL := FALSE;
    bHomeXCmd          : BOOL := FALSE;
    bHomeYCmd          : BOOL := FALSE;
    bHomeZCmd          : BOOL := FALSE;
    bStopCmd           : BOOL := FALSE;
    bUseEStopDec       : BOOL := FALSE;
    bMoveAbsXCmd       : BOOL := FALSE;
    bMoveAbsYCmd       : BOOL := FALSE;
    bMoveAbsZCmd       : BOOL := FALSE;
    rTargetX           : LREAL := 0.0;
    rTargetY           : LREAL := 0.0;
    rTargetZ           : LREAL := 0.0;
    bAllowJog          : BOOL := FALSE;
    bSetSWLimitsCmd    : BOOL := FALSE;

    (* CNC interpolator & axis control commands *)
    bIpoExecute        : BOOL := FALSE;
    bIpoAbort          : BOOL := FALSE;
    bIpoSlowStop       : BOOL := FALSE;
    bIpoQuickStop      : BOOL := FALSE;
    bCncCtrlEnable     : BOOL := FALSE;

    (* Pre-positioning target computed via SMC_TRAFO_Gantry3 *)
    stPrePosCart       : SMC_POSINFO;

    (* Aggregated status flags *)
    bEStopActive       : BOOL := FALSE;
    bBusReady          : BOOL := FALSE;
    bAllPowered        : BOOL := FALSE;
    bAllHomed          : BOOL := FALSE;
    bAllStopped        : BOOL := FALSE;
    bAnyLimitActive    : BOOL := FALSE;
    bLimitMaskByHome   : BOOL := FALSE;
    bLimitRecoveryOk   : BOOL := FALSE;
    rSafeOverride      : LREAL := 1.0;
    udiCycleCount      : UDINT := 0;
END_VAR

(* ======================================================================== *)
(* 1. Input Sampling, Edge Triggers & Previous-Cycle Safety Flags           *)
(* ======================================================================== *)
fbTrigHome(CLK := GVL_CNC.stCmd.bHome);
fbTrigStart(CLK := GVL_CNC.stCmd.bStart OR GVL_IO.bDI_PB_Start);
fbTrigStop(CLK := GVL_CNC.stCmd.bStop);
fbTrigReset(CLK := GVL_CNC.stCmd.bReset OR GVL_IO.bDI_PB_Reset);

(* Previous-cycle hardware/bus diagnostics (updated by FB calls at bottom)  *)
bEStopActive    := NOT GVL_IO.bDI_EStop_NC;
bBusReady       := fbAxisX.bBusOk AND fbAxisY.bBusOk AND fbAxisZ.bBusOk;
bAllPowered     := fbAxisX.bPowered AND fbAxisY.bPowered AND fbAxisZ.bPowered;
bAllHomed       := bHomedX AND bHomedY AND bHomedZ;
bAllStopped     := fbAxisX.bStopped AND fbAxisY.bStopped AND fbAxisZ.bStopped;
bAnyLimitActive :=
    fbAxisX.bLimPosActive OR fbAxisX.bLimNegActive OR
    fbAxisY.bLimPosActive OR fbAxisY.bLimNegActive OR
    fbAxisZ.bLimPosActive OR fbAxisZ.bLimNegActive;

bLimitMaskByHome :=
    GVL_CNC.bIgnoreHWLimitsDuringHoming AND
    ((eState = E_CNC_State.ST_HOME_Z) OR (eState = E_CNC_State.ST_HOME_XY));

(* Clamp override to safe [0.0, 2.0] range; 1.0 = 100% *)
rSafeOverride := LIMIT(0.0, GVL_CNC.stCmd.rOverride, 2.0);

(* Default single-cycle pulse commands *)
bResetCmd        := FALSE;
bHomeXCmd        := FALSE;
bHomeYCmd        := FALSE;
bHomeZCmd        := FALSE;
bStopCmd         := FALSE;
bUseEStopDec     := FALSE;
bMoveAbsXCmd     := FALSE;
bMoveAbsYCmd     := FALSE;
bMoveAbsZCmd     := FALSE;
bAllowJog        := FALSE;
bSetSWLimitsCmd  := FALSE;
bIpoAbort        := FALSE;
bIpoSlowStop     := FALSE;
bIpoQuickStop    := FALSE;
bFaultJustEntered := FALSE;

(* ======================================================================== *)
(* 2. Global Priority Safety Supervisor                                     *)
(* ======================================================================== *)
(* Priority 1: Hardware E-Stop (fail-safe NC dropped) *)
IF bEStopActive THEN
    IF eState <> E_CNC_State.ST_ESTOP THEN
        eState            := E_CNC_State.ST_ESTOP;
        eFault            := E_CNC_Fault.FAULT_ESTOP_ACTIVE;
        bIpoExecute       := FALSE;
        bIpoAbort         := TRUE;
        bCncCtrlEnable    := FALSE;
        bStopFromCnc      := FALSE;
        bFaultJustEntered := TRUE;
        IF GVL_CNC.bRequireRehomeAfterEStop THEN
            bHomedX := FALSE;
            bHomedY := FALSE;
            bHomedZ := FALSE;
        END_IF;
    END_IF;

(* Priority 2: Fieldbus Communication Lost (ignore during initial startup) *)
ELSIF (eState <> E_CNC_State.ST_INIT) AND (eState <> E_CNC_State.ST_ESTOP) AND (NOT bBusReady) THEN
    IF eState <> E_CNC_State.ST_ERROR THEN
        eState            := E_CNC_State.ST_ERROR;
        eFault            := E_CNC_Fault.FAULT_BUS_COMM_LOST;
        bPowerCmd         := FALSE;
        bDriveStartCmd    := FALSE;
        bIpoExecute       := FALSE;
        bIpoAbort         := TRUE;
        bCncCtrlEnable    := FALSE;
        bErrorNeedStop    := FALSE;
        bHomedX           := FALSE;
        bHomedY           := FALSE;
        bHomedZ           := FALSE;
        bFaultJustEntered := TRUE;
    END_IF;

(* Priority 3: Hardware Limit Switch Tripped (unless masked during homing) *)
ELSIF (eState <> E_CNC_State.ST_INIT)
  AND (eState <> E_CNC_State.ST_ESTOP)
  AND (eState <> E_CNC_State.ST_ERROR)
  AND (eState <> E_CNC_State.ST_RESETTING)
  AND bAnyLimitActive
  AND (NOT bLimitMaskByHome) THEN

    IF fbAxisZ.bLimPosActive THEN
        eFault := E_CNC_Fault.FAULT_HW_LIMIT_Z_POS;
    ELSIF fbAxisZ.bLimNegActive THEN
        eFault := E_CNC_Fault.FAULT_HW_LIMIT_Z_NEG;
    ELSIF fbAxisX.bLimPosActive THEN
        eFault := E_CNC_Fault.FAULT_HW_LIMIT_X_POS;
    ELSIF fbAxisX.bLimNegActive THEN
        eFault := E_CNC_Fault.FAULT_HW_LIMIT_X_NEG;
    ELSIF fbAxisY.bLimPosActive THEN
        eFault := E_CNC_Fault.FAULT_HW_LIMIT_Y_POS;
    ELSE
        eFault := E_CNC_Fault.FAULT_HW_LIMIT_Y_NEG;
    END_IF;

    eState            := E_CNC_State.ST_ERROR;
    bIpoExecute       := FALSE;
    bIpoAbort         := TRUE;
    bCncCtrlEnable    := FALSE;
    bErrorNeedStop    := TRUE;
    bHomedX           := FALSE;
    bHomedY           := FALSE;
    bHomedZ           := FALSE;
    bFaultJustEntered := TRUE;

(* Priority 4: Drive / SoftMotion Axis Fault *)
ELSIF (eState <> E_CNC_State.ST_INIT)
  AND (eState <> E_CNC_State.ST_ESTOP)
  AND (eState <> E_CNC_State.ST_ERROR)
  AND (eState <> E_CNC_State.ST_RESETTING)
  AND (fbAxisX.bAnyError OR fbAxisY.bAnyError OR fbAxisZ.bAnyError) THEN

    IF fbAxisZ.bAnyError THEN
        eFault := E_CNC_Fault.FAULT_AXIS_Z_ERROR;
    ELSIF fbAxisX.bAnyError THEN
        eFault := E_CNC_Fault.FAULT_AXIS_X_ERROR;
    ELSE
        eFault := E_CNC_Fault.FAULT_AXIS_Y_ERROR;
    END_IF;

    eState            := E_CNC_State.ST_ERROR;
    bIpoExecute       := FALSE;
    bIpoAbort         := TRUE;
    bCncCtrlEnable    := FALSE;
    bErrorNeedStop    := TRUE;
    bFaultJustEntered := TRUE;
END_IF;

(* ======================================================================== *)
(* 3. Update State Timers (called unconditionally every scan)               *)
(* ======================================================================== *)
fbTimerBusStable(IN := (eState = E_CNC_State.ST_INIT) AND bBusReady, PT := T#200MS);
fbTimerEnable(IN := (eState = E_CNC_State.ST_ENABLING), PT := T#5S);
fbTimerHome(IN := (eState = E_CNC_State.ST_HOME_Z) OR (eState = E_CNC_State.ST_HOME_XY), PT := T#60S);
fbTimerStop(IN := (eState = E_CNC_State.ST_CNC_STOPPING) AND (NOT bStopFromCnc), PT := T#3S);
fbTimerReset(IN := (eState = E_CNC_State.ST_RESETTING), PT := T#3S);
fbTimerEStopCut(IN := (eState = E_CNC_State.ST_ESTOP) AND (NOT bFaultJustEntered), PT := T#500MS);

(* ======================================================================== *)
(* 4. Main CNC State Machine                                                *)
(* ======================================================================== *)
CASE eState OF

    E_CNC_State.ST_INIT:
        bPowerCmd      := FALSE;
        bDriveStartCmd := FALSE;
        bIpoExecute    := FALSE;
        bCncCtrlEnable := FALSE;
        IF fbTimerBusStable.Q THEN
            IF fbAxisX.bInErrorStop OR fbAxisY.bInErrorStop OR fbAxisZ.bInErrorStop THEN
                eState := E_CNC_State.ST_ERROR;
                IF fbAxisZ.bInErrorStop THEN
                    eFault := E_CNC_Fault.FAULT_AXIS_Z_ERROR;
                ELSIF fbAxisX.bInErrorStop THEN
                    eFault := E_CNC_Fault.FAULT_AXIS_X_ERROR;
                ELSE
                    eFault := E_CNC_Fault.FAULT_AXIS_Y_ERROR;
                END_IF;
            ELSE
                eState := E_CNC_State.ST_DISABLED;
            END_IF;
        END_IF;

    E_CNC_State.ST_DISABLED:
        bPowerCmd      := FALSE;
        bDriveStartCmd := FALSE;
        bIpoExecute    := FALSE;
        bCncCtrlEnable := FALSE;
        IF GVL_CNC.stCmd.bServoEnable THEN
            eState := E_CNC_State.ST_ENABLING;
        END_IF;

    E_CNC_State.ST_ENABLING:
        bPowerCmd      := TRUE;
        bDriveStartCmd := TRUE;
        IF NOT GVL_CNC.stCmd.bServoEnable THEN
            bPowerCmd      := FALSE;
            bDriveStartCmd := FALSE;
            eState         := E_CNC_State.ST_DISABLED;
        ELSIF bAllPowered THEN
            bSetSWLimitsCmd := GVL_CNC.bUseSoftwareLimits;
            IF bAllHomed THEN
                eState := E_CNC_State.ST_READY;
            ELSE
                eState := E_CNC_State.ST_WAIT_HOME;
            END_IF;
        ELSIF fbTimerEnable.Q THEN
            eFault         := E_CNC_Fault.FAULT_ENABLE_TIMEOUT;
            bPowerCmd      := FALSE;
            bDriveStartCmd := FALSE;
            bErrorNeedStop := FALSE;
            eState         := E_CNC_State.ST_ERROR;
        END_IF;

    E_CNC_State.ST_WAIT_HOME:
        bPowerCmd      := TRUE;
        bDriveStartCmd := TRUE;
        bAllowJog      := TRUE;
        IF NOT GVL_CNC.stCmd.bServoEnable THEN
            eState := E_CNC_State.ST_DISABLED;
        ELSIF fbTrigHome.Q THEN
            bHomedX := FALSE;
            bHomedY := FALSE;
            bHomedZ := FALSE;
            eState  := E_CNC_State.ST_HOME_Z;
        END_IF;

    E_CNC_State.ST_HOME_Z:
        bPowerCmd      := TRUE;
        bDriveStartCmd := TRUE;
        bHomeZCmd      := TRUE;
        IF fbTrigStop.Q OR (NOT GVL_CNC.stCmd.bServoEnable) THEN
            bHomeZCmd    := FALSE;
            bStopFromCnc := FALSE;
            eState       := E_CNC_State.ST_CNC_STOPPING;
        ELSIF fbAxisZ.bHomeDone THEN
            bHomedZ := TRUE;
            eState  := E_CNC_State.ST_HOME_XY;
        ELSIF fbTimerHome.Q THEN
            bHomeZCmd      := FALSE;
            eFault         := E_CNC_Fault.FAULT_HOME_TIMEOUT;
            bErrorNeedStop := TRUE;
            eState         := E_CNC_State.ST_ERROR;
        END_IF;

    E_CNC_State.ST_HOME_XY:
        bPowerCmd      := TRUE;
        bDriveStartCmd := TRUE;
        bHomeXCmd      := NOT bHomedX;
        bHomeYCmd      := NOT bHomedY;
        IF fbAxisX.bHomeDone THEN
            bHomedX := TRUE;
        END_IF;
        IF fbAxisY.bHomeDone THEN
            bHomedY := TRUE;
        END_IF;
        IF fbTrigStop.Q OR (NOT GVL_CNC.stCmd.bServoEnable) THEN
            bHomeXCmd    := FALSE;
            bHomeYCmd    := FALSE;
            bStopFromCnc := FALSE;
            eState       := E_CNC_State.ST_CNC_STOPPING;
        ELSIF bHomedX AND bHomedY THEN
            eState := E_CNC_State.ST_READY;
        ELSIF fbTimerHome.Q THEN
            bHomeXCmd      := FALSE;
            bHomeYCmd      := FALSE;
            eFault         := E_CNC_Fault.FAULT_HOME_TIMEOUT;
            bErrorNeedStop := TRUE;
            eState         := E_CNC_State.ST_ERROR;
        END_IF;

    E_CNC_State.ST_READY:
        bPowerCmd      := TRUE;
        bDriveStartCmd := TRUE;
        bAllowJog      := TRUE;
        bIpoExecute    := FALSE;
        bCncCtrlEnable := FALSE;
        IF NOT GVL_CNC.stCmd.bServoEnable THEN
            eState := E_CNC_State.ST_DISABLED;
        ELSIF fbTrigHome.Q THEN
            bHomedX := FALSE;
            bHomedY := FALSE;
            bHomedZ := FALSE;
            eState  := E_CNC_State.ST_HOME_Z;
        ELSIF fbTrigStart.Q AND (NOT GVL_CNC.stCmd.bPause) THEN
            eState := E_CNC_State.ST_PREPOS_Z;
        END_IF;

    E_CNC_State.ST_PREPOS_Z:
        (* Lift Z to safe height (transformed with rOffsetZ) before moving XY *)
        bPowerCmd      := TRUE;
        bDriveStartCmd := TRUE;
        rTargetZ       := fbPrePosTrafo.dz;
        bMoveAbsZCmd   := TRUE;
        IF fbTrigStop.Q OR (NOT GVL_CNC.stCmd.bServoEnable) THEN
            bMoveAbsZCmd := FALSE;
            bStopFromCnc := FALSE;
            eState       := E_CNC_State.ST_CNC_STOPPING;
        ELSIF fbAxisZ.bMoveAbsDone THEN
            bMoveAbsZCmd := FALSE;
            bPrePosXDone := FALSE;
            bPrePosYDone := FALSE;
            eState       := E_CNC_State.ST_PREPOS_XY;
        END_IF;

    E_CNC_State.ST_PREPOS_XY:
        (* Move X and Y to CNC start position (0, 0) + offsets *)
        bPowerCmd      := TRUE;
        bDriveStartCmd := TRUE;
        rTargetX       := fbPrePosTrafo.dx;
        rTargetY       := fbPrePosTrafo.dy;
        bMoveAbsXCmd   := NOT bPrePosXDone;
        bMoveAbsYCmd   := NOT bPrePosYDone;
        IF fbAxisX.bMoveAbsDone THEN
            bPrePosXDone := TRUE;
        END_IF;
        IF fbAxisY.bMoveAbsDone THEN
            bPrePosYDone := TRUE;
        END_IF;
        IF fbTrigStop.Q OR (NOT GVL_CNC.stCmd.bServoEnable) THEN
            bMoveAbsXCmd := FALSE;
            bMoveAbsYCmd := FALSE;
            bStopFromCnc := FALSE;
            eState       := E_CNC_State.ST_CNC_STOPPING;
        ELSIF bPrePosXDone AND bPrePosYDone THEN
            bMoveAbsXCmd := FALSE;
            bMoveAbsYCmd := FALSE;
            eState       := E_CNC_State.ST_CNC_RUN;
        END_IF;

    E_CNC_State.ST_CNC_RUN:
        bPowerCmd      := TRUE;
        bDriveStartCmd := TRUE;
        bIpoExecute    := TRUE;
        bIpoSlowStop   := GVL_CNC.stCmd.bPause;
        bCncCtrlEnable := TRUE;

        IF fbInterpolator.bError THEN
            eFault         := E_CNC_Fault.FAULT_INTERPOLATOR_ERROR;
            bIpoExecute    := FALSE;
            bIpoAbort      := TRUE;
            bCncCtrlEnable := FALSE;
            bErrorNeedStop := TRUE;
            eState         := E_CNC_State.ST_ERROR;
        ELSIF fbCtrlX.bError THEN
            eFault         := E_CNC_Fault.FAULT_CTRL_AXIS_X_ERROR;
            bIpoExecute    := FALSE;
            bIpoAbort      := TRUE;
            bCncCtrlEnable := FALSE;
            bErrorNeedStop := TRUE;
            eState         := E_CNC_State.ST_ERROR;
        ELSIF fbCtrlY.bError THEN
            eFault         := E_CNC_Fault.FAULT_CTRL_AXIS_Y_ERROR;
            bIpoExecute    := FALSE;
            bIpoAbort      := TRUE;
            bCncCtrlEnable := FALSE;
            bErrorNeedStop := TRUE;
            eState         := E_CNC_State.ST_ERROR;
        ELSIF fbCtrlZ.bError THEN
            eFault         := E_CNC_Fault.FAULT_CTRL_AXIS_Z_ERROR;
            bIpoExecute    := FALSE;
            bIpoAbort      := TRUE;
            bCncCtrlEnable := FALSE;
            bErrorNeedStop := TRUE;
            eState         := E_CNC_State.ST_ERROR;
        ELSIF fbTrigStop.Q OR (NOT GVL_CNC.stCmd.bServoEnable) THEN
            bStopFromCnc := TRUE;
            eState       := E_CNC_State.ST_CNC_STOPPING;
        ELSIF fbInterpolator.bDone THEN
            bIpoExecute    := FALSE;
            bCncCtrlEnable := FALSE;
            udiCycleCount  := udiCycleCount + 1;
            eState         := E_CNC_State.ST_DONE;
        END_IF;

    E_CNC_State.ST_CNC_STOPPING:
        bPowerCmd      := TRUE;
        bDriveStartCmd := TRUE;
        IF bStopFromCnc THEN
            (* Phase 1: Decelerate cleanly on CNC path via bQuick_Stop *)
            bIpoExecute    := TRUE;
            bIpoQuickStop  := TRUE;
            bCncCtrlEnable := TRUE;
            IF (ABS(fbInterpolator.dVel) <= 0.01)
               OR (fbInterpolator.iStatus = SMC_INT_STATUS.IPO_WAIT)
               OR (fbInterpolator.iStatus = SMC_INT_STATUS.IPO_FINISHED)
               OR (NOT fbInterpolator.bBusy) THEN
                bIpoExecute    := FALSE;
                bIpoQuickStop  := FALSE;
                bIpoAbort      := TRUE;
                bCncCtrlEnable := FALSE;
                bStopFromCnc   := FALSE;
            END_IF;
        ELSE
            (* Phase 2: Issue MC_Stop until axes settle, then release Execute *)
            bIpoExecute    := FALSE;
            bCncCtrlEnable := FALSE;
            bStopCmd       := NOT (fbAxisX.bStopDone AND fbAxisY.bStopDone AND fbAxisZ.bStopDone);
            IF (NOT bStopCmd) AND bAllStopped THEN
                IF NOT GVL_CNC.stCmd.bServoEnable THEN
                    eState := E_CNC_State.ST_DISABLED;
                ELSIF bHomedZ AND bAllPowered THEN
                    eState := E_CNC_State.ST_RETRACT_Z;
                ELSE
                    eState := E_CNC_State.ST_WAIT_HOME;
                END_IF;
            ELSIF fbTimerStop.Q THEN
                bStopCmd := FALSE;
                IF NOT GVL_CNC.stCmd.bServoEnable THEN
                    eState := E_CNC_State.ST_DISABLED;
                ELSIF bHomedZ AND bAllPowered THEN
                    eState := E_CNC_State.ST_RETRACT_Z;
                ELSE
                    eState := E_CNC_State.ST_WAIT_HOME;
                END_IF;
            END_IF;
        END_IF;

    E_CNC_State.ST_RETRACT_Z:
        bPowerCmd      := TRUE;
        bDriveStartCmd := TRUE;
        rTargetZ       := fbPrePosTrafo.dz;
        bMoveAbsZCmd   := TRUE;
        IF NOT GVL_CNC.stCmd.bServoEnable THEN
            bMoveAbsZCmd := FALSE;
            eState       := E_CNC_State.ST_DISABLED;
        ELSIF fbAxisZ.bMoveAbsDone THEN
            bMoveAbsZCmd := FALSE;
            IF bAllHomed THEN
                eState := E_CNC_State.ST_READY;
            ELSE
                eState := E_CNC_State.ST_WAIT_HOME;
            END_IF;
        END_IF;

    E_CNC_State.ST_DONE:
        bPowerCmd      := TRUE;
        bDriveStartCmd := TRUE;
        bIpoExecute    := FALSE;
        bCncCtrlEnable := FALSE;
        IF NOT GVL_CNC.stCmd.bServoEnable THEN
            eState := E_CNC_State.ST_DISABLED;
        ELSIF (NOT GVL_CNC.stCmd.bStart) AND (NOT GVL_IO.bDI_PB_Start) AND (NOT fbInterpolator.bBusy) THEN
            eState := E_CNC_State.ST_READY;
        END_IF;

    E_CNC_State.ST_ERROR:
        bIpoExecute    := FALSE;
        bCncCtrlEnable := FALSE;

        (* Hold MC_Stop until axes stop, then release Execute so axis leaves Stopping *)
        IF bErrorNeedStop AND bBusReady THEN
            bStopCmd := NOT (fbAxisX.bStopDone AND fbAxisY.bStopDone AND fbAxisZ.bStopDone);
            IF (NOT bStopCmd) OR bAllStopped THEN
                bErrorNeedStop := FALSE;
                bStopCmd       := FALSE;
            END_IF;
        END_IF;

        (* Allow directional jog recovery when fault is a HW limit and drives are ready *)
        bLimitRecoveryOk :=
            bBusReady AND (NOT bEStopActive) AND bAllPowered AND
            (NOT fbAxisX.bInErrorStop) AND (NOT fbAxisY.bInErrorStop) AND (NOT fbAxisZ.bInErrorStop) AND
            (
                (eFault = E_CNC_Fault.FAULT_HW_LIMIT_X_POS) OR
                (eFault = E_CNC_Fault.FAULT_HW_LIMIT_X_NEG) OR
                (eFault = E_CNC_Fault.FAULT_HW_LIMIT_Y_POS) OR
                (eFault = E_CNC_Fault.FAULT_HW_LIMIT_Y_NEG) OR
                (eFault = E_CNC_Fault.FAULT_HW_LIMIT_Z_POS) OR
                (eFault = E_CNC_Fault.FAULT_HW_LIMIT_Z_NEG)
            );

        IF bLimitRecoveryOk THEN
            bAllowJog := TRUE;
        END_IF;

        IF (NOT GVL_CNC.stCmd.bServoEnable) AND (NOT bErrorNeedStop) THEN
            bPowerCmd      := FALSE;
            bDriveStartCmd := FALSE;
        ELSIF GVL_CNC.stCmd.bServoEnable AND bBusReady AND (NOT bEStopActive) AND (NOT bErrorNeedStop) THEN
            bPowerCmd      := TRUE;
            bDriveStartCmd := TRUE;
        END_IF;

        IF fbTrigReset.Q AND bBusReady AND (NOT bEStopActive) THEN
            bErrorNeedStop := FALSE;
            bStopCmd       := FALSE;
            eState         := E_CNC_State.ST_RESETTING;
        END_IF;

    E_CNC_State.ST_ESTOP:
        bIpoExecute    := FALSE;
        bCncCtrlEnable := FALSE;
        bUseEStopDec   := TRUE;

        (* Brief controlled deceleration before dropping servo power & engaging Z brake *)
        IF (NOT fbTimerEStopCut.Q) AND (NOT bAllStopped) AND bBusReady THEN
            bStopCmd := TRUE;
        ELSE
            bStopCmd       := FALSE;
            bPowerCmd      := FALSE;
            bDriveStartCmd := FALSE;
        END_IF;

        IF (NOT bEStopActive) AND fbTrigReset.Q THEN
            eState := E_CNC_State.ST_RESETTING;
        END_IF;

    E_CNC_State.ST_RESETTING:
        bIpoExecute    := FALSE;
        bCncCtrlEnable := FALSE;
        bResetCmd      := TRUE;

        IF (NOT fbAxisX.bInErrorStop) AND (NOT fbAxisY.bInErrorStop) AND (NOT fbAxisZ.bInErrorStop) THEN
            bResetCmd := FALSE;
            IF bAnyLimitActive THEN
                (* Drive ErrorStop is cleared; stay in ST_ERROR to allow reverse jog off limit *)
                eState := E_CNC_State.ST_ERROR;
            ELSE
                eFault := E_CNC_Fault.FAULT_NONE;
                IF NOT GVL_CNC.stCmd.bServoEnable THEN
                    eState := E_CNC_State.ST_DISABLED;
                ELSIF NOT bAllPowered THEN
                    eState := E_CNC_State.ST_ENABLING;
                ELSIF bAllHomed THEN
                    eState := E_CNC_State.ST_READY;
                ELSE
                    eState := E_CNC_State.ST_WAIT_HOME;
                END_IF;
            END_IF;
        ELSIF fbTimerReset.Q THEN
            bResetCmd := FALSE;
            eState    := E_CNC_State.ST_ERROR;
        END_IF;

END_CASE;

(* ======================================================================== *)
(* 5. Unconditional Per-Cycle Motion & CNC Pipeline Calls                   *)
(* ======================================================================== *)

(* 5.1 Pre-positioning inverse kinematics so target matches CNC Start Position *)
stPrePosCart.dX := GVL_CNC.rStartX;
stPrePosCart.dY := GVL_CNC.rStartY;
stPrePosCart.dZ := GVL_CNC.rSafeZ;

fbPrePosTrafo(
    pi       := stPrePosCart,
    dOffsetX := GVL_CNC.rOffsetX,
    dOffsetY := GVL_CNC.rOffsetY,
    dOffsetZ := GVL_CNC.rOffsetZ
);

(* 5.2 Axis wrappers (must be called before Interpolator/ControlAxisByPos) *)
fbAxisX(
    Axis         := Axis_X,
    bEnablePower := bPowerCmd,
    bDriveStart  := bDriveStartCmd,
    bReset       := bResetCmd,
    bHome        := bHomeXCmd,
    bStop        := bStopCmd,
    bUseEStopDec := bUseEStopDec,
    bMoveAbs     := bMoveAbsXCmd,
    rTargetPos   := rTargetX,
    bAllowJog    := bAllowJog,
    bJogFwd      := GVL_CNC.stCmd.bJogXPos,
    bJogBwd      := GVL_CNC.stCmd.bJogXNeg,
    bLimPos_NC   := GVL_IO.bDI_X_LimPos_NC,
    bLimNeg_NC   := GVL_IO.bDI_X_LimNeg_NC,
    bSetSWLimits := bSetSWLimitsCmd,
    bSWLimEnable := GVL_CNC.bUseSoftwareLimits,
    rSWLimPos    := GVL_CNC.rSWLimXMax,
    rSWLimNeg    := GVL_CNC.rSWLimXMin,
    stCfg        := GVL_CNC.stCfgX
);

fbAxisY(
    Axis         := Axis_Y,
    bEnablePower := bPowerCmd,
    bDriveStart  := bDriveStartCmd,
    bReset       := bResetCmd,
    bHome        := bHomeYCmd,
    bStop        := bStopCmd,
    bUseEStopDec := bUseEStopDec,
    bMoveAbs     := bMoveAbsYCmd,
    rTargetPos   := rTargetY,
    bAllowJog    := bAllowJog,
    bJogFwd      := GVL_CNC.stCmd.bJogYPos,
    bJogBwd      := GVL_CNC.stCmd.bJogYNeg,
    bLimPos_NC   := GVL_IO.bDI_Y_LimPos_NC,
    bLimNeg_NC   := GVL_IO.bDI_Y_LimNeg_NC,
    bSetSWLimits := bSetSWLimitsCmd,
    bSWLimEnable := GVL_CNC.bUseSoftwareLimits,
    rSWLimPos    := GVL_CNC.rSWLimYMax,
    rSWLimNeg    := GVL_CNC.rSWLimYMin,
    stCfg        := GVL_CNC.stCfgY
);

fbAxisZ(
    Axis         := Axis_Z,
    bEnablePower := bPowerCmd,
    bDriveStart  := bDriveStartCmd,
    bReset       := bResetCmd,
    bHome        := bHomeZCmd,
    bStop        := bStopCmd,
    bUseEStopDec := bUseEStopDec,
    bMoveAbs     := bMoveAbsZCmd,
    rTargetPos   := rTargetZ,
    bAllowJog    := bAllowJog,
    bJogFwd      := GVL_CNC.stCmd.bJogZPos,
    bJogBwd      := GVL_CNC.stCmd.bJogZNeg,
    bLimPos_NC   := GVL_IO.bDI_Z_LimPos_NC,
    bLimNeg_NC   := GVL_IO.bDI_Z_LimNeg_NC,
    bSetSWLimits := bSetSWLimitsCmd,
    bSWLimEnable := GVL_CNC.bUseSoftwareLimits,
    rSWLimPos    := GVL_CNC.rSWLimZMax,
    rSWLimNeg    := GVL_CNC.rSWLimZMin,
    stCfg        := GVL_CNC.stCfgZ
);

(* 5.3 CNC Interpolator: CNC_Circle must use Compile mode = SMC_OutQueue + Check velocities *)
fbInterpolator(
    bExecute         := bIpoExecute,
    poqDataIn        := ADR(CNC_Circle),
    bSlow_Stop       := bIpoSlowStop,
    bEmergency_Stop  := bEStopActive OR bAnyStopIpoPrev,
    bWaitAtNextStop  := FALSE,
    dOverride        := rSafeOverride,
    iVelMode         := SMC_INT_VELMODE.QUADRATIC_SMOOTH,
    dwIpoTime        := GVL_CNC.c_dwIpoTimeUs,
    bAbort           := bIpoAbort,
    bQuick_Stop      := bIpoQuickStop,
    dQuickDeceleration := 500.0,
    dJerkMax         := 2000.0,
    dQuickStopJerk   := 5000.0
);

(* 5.4 3D Gantry Inverse Kinematics: Cartesian SMC_POSINFO -> Axis X/Y/Z setpoints *)
fbTrafoGantry3(
    pi       := fbInterpolator.piSetPosition,
    dOffsetX := GVL_CNC.rOffsetX,
    dOffsetY := GVL_CNC.rOffsetY,
    dOffsetZ := GVL_CNC.rOffsetZ
);

(* 5.5 Write Setpoints to Physical SoftMotion Axes with Gap Protection *)
fbCtrlX(
    Axis             := Axis_X,
    iStatus          := fbInterpolator.iStatus,
    bEnable          := bCncCtrlEnable AND fbInterpolator.bWorking,
    bAvoidGaps       := TRUE,
    fSetPosition     := fbTrafoGantry3.dx,
    fGapVelocity     := GVL_CNC.stCfgX.rGapVel,
    fGapAcceleration := GVL_CNC.stCfgX.rGapAcc,
    fGapDeceleration := GVL_CNC.stCfgX.rGapDec,
    fGapJerk         := GVL_CNC.stCfgX.rGapJerk
);

fbCtrlY(
    Axis             := Axis_Y,
    iStatus          := fbInterpolator.iStatus,
    bEnable          := bCncCtrlEnable AND fbInterpolator.bWorking,
    bAvoidGaps       := TRUE,
    fSetPosition     := fbTrafoGantry3.dy,
    fGapVelocity     := GVL_CNC.stCfgY.rGapVel,
    fGapAcceleration := GVL_CNC.stCfgY.rGapAcc,
    fGapDeceleration := GVL_CNC.stCfgY.rGapDec,
    fGapJerk         := GVL_CNC.stCfgY.rGapJerk
);

fbCtrlZ(
    Axis             := Axis_Z,
    iStatus          := fbInterpolator.iStatus,
    bEnable          := bCncCtrlEnable AND fbInterpolator.bWorking,
    bAvoidGaps       := TRUE,
    fSetPosition     := fbTrafoGantry3.dz,
    fGapVelocity     := GVL_CNC.stCfgZ.rGapVel,
    fGapAcceleration := GVL_CNC.stCfgZ.rGapAcc,
    fGapDeceleration := GVL_CNC.stCfgZ.rGapDec,
    fGapJerk         := GVL_CNC.stCfgZ.rGapJerk
);

(* Latch bStopIpo for next cycle Interpolator.bEmergency_Stop feedback *)
bAnyStopIpoPrev := fbCtrlX.bStopIpo OR fbCtrlY.bStopIpo OR fbCtrlZ.bStopIpo;

(* 5.6 3D Gantry Forward Kinematics for Visu / Trace Cartesian Position *)
fbTrafoFGantry3(
    DriveX   := Axis_X,
    DriveY   := Axis_Y,
    DriveZ   := Axis_Z,
    dOffsetX := GVL_CNC.rOffsetX,
    dOffsetY := GVL_CNC.rOffsetY,
    dOffsetZ := GVL_CNC.rOffsetZ,
    minX     := GVL_CNC.rSWLimXMin,
    maxX     := GVL_CNC.rSWLimXMax,
    minY     := GVL_CNC.rSWLimYMin,
    maxY     := GVL_CNC.rSWLimYMax
);

(* ======================================================================== *)
(* 6. Update HMI Status & Physical Digital Outputs                          *)
(* ======================================================================== *)
GVL_CNC.stStatus.eState                := eState;
GVL_CNC.stStatus.eFault                := eFault;
GVL_CNC.stStatus.bBusReady             := bBusReady;
GVL_CNC.stStatus.bAllPowered           := bAllPowered;
GVL_CNC.stStatus.bAllHomed             := bAllHomed;
GVL_CNC.stStatus.bRunning              := (eState = E_CNC_State.ST_CNC_RUN) OR (eState = E_CNC_State.ST_PREPOS_Z) OR (eState = E_CNC_State.ST_PREPOS_XY);
GVL_CNC.stStatus.bPaused               := (eState = E_CNC_State.ST_CNC_RUN) AND GVL_CNC.stCmd.bPause;
GVL_CNC.stStatus.bDone                 := (eState = E_CNC_State.ST_DONE);
GVL_CNC.stStatus.bAnyLimitActive       := bAnyLimitActive;
GVL_CNC.stStatus.bEStopActive          := bEStopActive;
GVL_CNC.stStatus.bLimitRecoveryAllowed := bLimitRecoveryOk;
GVL_CNC.stStatus.rActPosX              := fbAxisX.rActPos;
GVL_CNC.stStatus.rActPosY              := fbAxisY.rActPos;
GVL_CNC.stStatus.rActPosZ              := fbAxisZ.rActPos;
GVL_CNC.stStatus.rCartPosX             := fbTrafoFGantry3.dx;
GVL_CNC.stStatus.rCartPosY             := fbTrafoFGantry3.dy;
GVL_CNC.stStatus.rCartPosZ             := fbTrafoFGantry3.dz;
GVL_CNC.stStatus.rPathVel              := fbInterpolator.dVel;
GVL_CNC.stStatus.diActGCodeLine        := fbInterpolator.iActObjectSourceNo;
GVL_CNC.stStatus.eIpoStatus            := fbInterpolator.iStatus;
GVL_CNC.stStatus.eIpoErrorID           := fbInterpolator.wErrorID;
GVL_CNC.stStatus.eAxisXErrorID         := fbAxisX.eErrorID;
GVL_CNC.stStatus.eAxisYErrorID         := fbAxisY.eErrorID;
GVL_CNC.stStatus.eAxisZErrorID         := fbAxisZ.eErrorID;
GVL_CNC.stStatus.dwDriveXErrorID       := fbAxisX.dwDriveErrorID;
GVL_CNC.stStatus.dwDriveYErrorID       := fbAxisY.dwDriveErrorID;
GVL_CNC.stStatus.dwDriveZErrorID       := fbAxisZ.dwDriveErrorID;
GVL_CNC.stStatus.eCtrlXErrorID         := fbCtrlX.iErrorID;
GVL_CNC.stStatus.eCtrlYErrorID         := fbCtrlY.iErrorID;
GVL_CNC.stStatus.eCtrlZErrorID         := fbCtrlZ.iErrorID;
GVL_CNC.stStatus.udiCycleCount         := udiCycleCount;

GVL_IO.bDO_ReadyLamp := (eState = E_CNC_State.ST_READY);
GVL_IO.bDO_RunLamp   := (eState = E_CNC_State.ST_CNC_RUN) OR (eState = E_CNC_State.ST_PREPOS_Z) OR (eState = E_CNC_State.ST_PREPOS_XY);
GVL_IO.bDO_FaultLamp := (eState = E_CNC_State.ST_ERROR) OR (eState = E_CNC_State.ST_ESTOP);
GVL_IO.bDO_ToolEnable :=
    (eState = E_CNC_State.ST_CNC_RUN) AND
    (NOT GVL_CNC.stCmd.bPause) AND
    (NOT bEStopActive) AND
    (NOT bAnyLimitActive) AND
    (fbTrafoFGantry3.dz <= GVL_CNC.rWorkZThreshold);
