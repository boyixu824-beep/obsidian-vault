{attribute 'qualified_only'}
{attribute 'strict'}
TYPE E_CNC_State :
(
    ST_INIT := 0,
    ST_DISABLED,
    ST_ENABLING,
    ST_WAIT_HOME,
    ST_HOME_Z,
    ST_HOME_XY,
    ST_READY,
    ST_PREPOS_Z,
    ST_PREPOS_XY,
    ST_CNC_RUN,
    ST_CNC_STOPPING,
    ST_RETRACT_Z,
    ST_DONE,
    ST_RESETTING,
    ST_ERROR,
    ST_ESTOP
);
END_TYPE
