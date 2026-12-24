{attribute 'qualified_only'}
VAR_GLOBAL
    (* Fail-safe Normally-Closed (NC) physical digital inputs: TRUE = healthy, FALSE = tripped/open *)
    bDI_EStop_NC    : BOOL := FALSE;
    bDI_X_LimPos_NC : BOOL := FALSE;
    bDI_X_LimNeg_NC : BOOL := FALSE;
    bDI_Y_LimPos_NC : BOOL := FALSE;
    bDI_Y_LimNeg_NC : BOOL := FALSE;
    bDI_Z_LimPos_NC : BOOL := FALSE;
    bDI_Z_LimNeg_NC : BOOL := FALSE;

    (* Optional physical Normally-Open (NO) pushbuttons *)
    bDI_PB_Start    : BOOL := FALSE;
    bDI_PB_Reset    : BOOL := FALSE;

    (* Physical digital outputs *)
    bDO_ReadyLamp   : BOOL := FALSE;
    bDO_RunLamp     : BOOL := FALSE;
    bDO_FaultLamp   : BOOL := FALSE;
    bDO_ToolEnable  : BOOL := FALSE; (* Spindle / Pen / Dispense valve enable *)
END_VAR
