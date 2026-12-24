TYPE ST_AxisConfig :
STRUCT
    rHomePos          : LREAL := 0.0;      (* Homing reference position [mm] *)
    rPrePosVel        : LREAL := 30.0;     (* Pre-positioning / retract velocity [mm/s] *)
    rPrePosAcc        : LREAL := 150.0;    (* Pre-positioning acceleration [mm/s^2] *)
    rPrePosDec        : LREAL := 150.0;    (* Pre-positioning deceleration [mm/s^2] *)
    rPrePosJerk       : LREAL := 1000.0;   (* Pre-positioning jerk [mm/s^3] *)
    rJogVel           : LREAL := 15.0;     (* Manual jog velocity [mm/s] *)
    rJogAcc           : LREAL := 100.0;    (* Manual jog acceleration [mm/s^2] *)
    rJogDec           : LREAL := 100.0;    (* Manual jog deceleration [mm/s^2] *)
    rJogJerk          : LREAL := 1000.0;   (* Manual jog jerk [mm/s^3] *)
    rStopDec          : LREAL := 300.0;    (* Normal MC_Stop deceleration [mm/s^2] *)
    rStopJerk         : LREAL := 2000.0;   (* Normal MC_Stop jerk [mm/s^3] *)
    rEStopDec         : LREAL := 800.0;    (* E-Stop controlled deceleration [mm/s^2] *)
    rGapVel           : LREAL := 30.0;     (* SMC_ControlAxisByPos gap bridging velocity [mm/s] *)
    rGapAcc           : LREAL := 150.0;    (* SMC_ControlAxisByPos gap acceleration [mm/s^2] *)
    rGapDec           : LREAL := 150.0;    (* SMC_ControlAxisByPos gap deceleration [mm/s^2] *)
    rGapJerk          : LREAL := 1000.0;   (* SMC_ControlAxisByPos gap jerk [mm/s^3] *)
END_STRUCT
END_TYPE
