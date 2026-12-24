{attribute 'qualified_only'}
VAR_GLOBAL
    (* Operator command & status interfaces *)
    stCmd    : ST_CNC_HMI_Cmd;
    stStatus : ST_CNC_HMI_Status;

    (* Task cycle time in microseconds: MUST match Motion/EtherCAT bus task cycle (4 ms = 4000 us) *)
    c_dwIpoTimeUs : DWORD := 4000;

    (* Workpiece / CNC coordinate parameters [mm] *)
    rSafeZ           : LREAL := 50.0;  (* Must match CNC_Circle Start Position Z *)
    rWorkZThreshold  : LREAL := 1.0;   (* Tool output enabled only when Z <= this threshold *)
    rStartX          : LREAL := 0.0;   (* Must match CNC_Circle Start Position X *)
    rStartY          : LREAL := 0.0;   (* Must match CNC_Circle Start Position Y *)

    (* Workpiece / tool offsets passed to SMC_TRAFO_Gantry3 & SMC_TRAFOF_Gantry3 [mm] *)
    rOffsetX         : LREAL := 0.0;
    rOffsetY         : LREAL := 0.0;
    rOffsetZ         : LREAL := 0.0;

    (* Safety policy flags *)
    bRequireRehomeAfterEStop     : BOOL := TRUE;
    bIgnoreHWLimitsDuringHoming  : BOOL := FALSE;
    bUseSoftwareLimits           : BOOL := TRUE;

    (* Software position limits [mm] *)
    rSWLimXMin : LREAL := -2.0;
    rSWLimXMax : LREAL := 220.0;
    rSWLimYMin : LREAL := -2.0;
    rSWLimYMax : LREAL := 220.0;
    rSWLimZMin : LREAL := -5.0;
    rSWLimZMax : LREAL := 60.0;

    (* Per-axis dynamic & homing configurations *)
    stCfgX : ST_AxisConfig := (
        rHomePos    := 0.0,
        rPrePosVel  := 30.0,
        rPrePosAcc  := 150.0,
        rPrePosDec  := 150.0,
        rPrePosJerk := 1000.0,
        rJogVel     := 15.0,
        rJogAcc     := 100.0,
        rJogDec     := 100.0,
        rJogJerk    := 1000.0,
        rStopDec    := 300.0,
        rStopJerk   := 2000.0,
        rEStopDec   := 800.0,
        rGapVel     := 30.0,
        rGapAcc     := 150.0,
        rGapDec     := 150.0,
        rGapJerk    := 1000.0
    );

    stCfgY : ST_AxisConfig := (
        rHomePos    := 0.0,
        rPrePosVel  := 30.0,
        rPrePosAcc  := 150.0,
        rPrePosDec  := 150.0,
        rPrePosJerk := 1000.0,
        rJogVel     := 15.0,
        rJogAcc     := 100.0,
        rJogDec     := 100.0,
        rJogJerk    := 1000.0,
        rStopDec    := 300.0,
        rStopJerk   := 2000.0,
        rEStopDec   := 800.0,
        rGapVel     := 30.0,
        rGapAcc     := 150.0,
        rGapDec     := 150.0,
        rGapJerk    := 1000.0
    );

    stCfgZ : ST_AxisConfig := (
        rHomePos    := 50.0,   (* Z+ UP: home to safe top position 50.0 mm *)
        rPrePosVel  := 20.0,   (* Conservative Z dynamics *)
        rPrePosAcc  := 100.0,
        rPrePosDec  := 100.0,
        rPrePosJerk := 800.0,
        rJogVel     := 10.0,
        rJogAcc     := 80.0,
        rJogDec     := 80.0,
        rJogJerk    := 800.0,
        rStopDec    := 250.0,
        rStopJerk   := 1500.0,
        rEStopDec   := 600.0,
        rGapVel     := 20.0,
        rGapAcc     := 100.0,
        rGapDec     := 100.0,
        rGapJerk    := 800.0
    );
END_VAR
