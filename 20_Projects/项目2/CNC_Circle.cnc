( ============================================================================ )
( CODESYS SoftMotion CNC Program: CNC_Circle                                  )
( Standard: DIN 66025                                                          )
( Units: mm, mm/s, mm/s^2                                                      )
( Coordinate Convention: Z+ UP, Z=50mm Safe Height, Z=0mm Work Surface         )
( CNC Editor Settings:                                                         )
(   Compile mode   = SMC_OutQueue                                              )
(   Start position = X: 0.0, Y: 0.0, Z: 50.0                                   )
(   Preprocessing  = Check velocities ENABLED                                  )
( Circle Geometry: Center = X100 Y100, Radius = 50mm, CW Full Circle           )
( ============================================================================ )
N010 G90
N020 G17
N030 G99
N040 G00 Z50 FF50 EF200 EF-200
N050 G00 X50 Y100 FF50 EF200 EF-200
N060 G00 Z10 FF40 EF200 EF-200
N070 G01 Z0 F15 E100 E-100
N080 G02 X50 Y100 I50 J0 F30 E150 E-150
N090 G01 Z10 F20 E150 E-150
N100 G00 Z50 FF50 EF200 EF-200
N110 G00 X0 Y0 FF50 EF200 EF-200
