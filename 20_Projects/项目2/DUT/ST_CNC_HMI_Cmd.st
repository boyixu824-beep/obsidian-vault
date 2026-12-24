TYPE ST_CNC_HMI_Cmd :
STRUCT
    bServoEnable  : BOOL := FALSE; (* Enable servo power on X/Y/Z *)
    bHome         : BOOL := FALSE; (* Rising edge starts Z-first homing *)
    bStart        : BOOL := FALSE; (* Rising edge starts pre-positioning & CNC circle *)
    bPause        : BOOL := FALSE; (* Level signal for feed hold during CNC run *)
    bStop         : BOOL := FALSE; (* Rising edge executes controlled stop & Z retract *)
    bReset        : BOOL := FALSE; (* Rising edge clears faults/drives *)
    rOverride     : LREAL := 1.0;  (* Speed override factor: 1.0 = 100%, 0.2 = 20% *)
    bJogXPos      : BOOL := FALSE; (* Manual jog X+ *)
    bJogXNeg      : BOOL := FALSE; (* Manual jog X- *)
    bJogYPos      : BOOL := FALSE; (* Manual jog Y+ *)
    bJogYNeg      : BOOL := FALSE; (* Manual jog Y- *)
    bJogZPos      : BOOL := FALSE; (* Manual jog Z+ *)
    bJogZNeg      : BOOL := FALSE; (* Manual jog Z- *)
END_STRUCT
END_TYPE
