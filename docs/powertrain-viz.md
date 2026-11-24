# Powertrain views

Two drawings for the driving simulation, made with the 2D drawing layer of the HUD (`hud.draw`, `hud.text`).
The gearbox view is an animated cutaway of the drivetrain with a schematic form. The engine panel is a column on
the right of the screen that slides in with the key P and shows the engine, or for the electric car the motor and
the pack. Both read one flat state struct. The code is in `libraries/ui/src/viz`, the tests in `tests/viz`, the examples in
`examples/viz`.

![Gearbox cutaway](media/viz/gearbox_00020_x1.png)

| Gearbox in third | Engine panel | Electric drive |
|---|---|---|
| ![](media/viz/gearbox_00064_x1.png) | ![](media/viz/panel_00070_x1.png) | ![](media/viz/electric_00080_x1.png) |

The recordings are a scripted launch of the drivetrain model and the crank-resolved engine, headless:
[gearbox.gif](media/viz/gearbox.gif) (two upshifts and a downshift), [panel.gif](media/viz/panel.gif) (a full
throttle pull with the automatic gearbox) and [electric.gif](media/viz/electric.gif).

## Use

```
import viz.ui { VizUi, vizUiNew, vizUiAttachEngine, vizKeysPoll, vizUiUpdate, vizUiLayout, vizUiDraw }
import viz.state { VizState, vizStateNew, vizFillFromHifi }

let u: ptr<VizUi> = vizUiNew(params.drive, eng_params_skyactiv())    # DtrParams and EngParams
vizUiAttachEngine(u, drvEngine.sys)       # only when the host does not call vizCycRecord itself
let v: ptr<VizState> = vizStateNew()

# every frame
vizKeysPoll(g, u)                                       # P, B, K
vizFillFromHifi(v, s, diag, input, params, drvEngine.sys)   # HvState, HvDiag, HvInput, HvParams
vizUiUpdate(u, v, dtFrame)                              # simulated seconds since the last frame
vizUiLayout(u, d, hudLayout)                            # 0 cockpit, 1 chase, 2 race, 3 telemetry, 4 debug
vizUiDraw(d, v, u)                                      # before hud_draw, so the HUD stays on top
hud_draw(d, t, c)
```

`d` is the `HudDisplay` of the HUD. The two entry points that `vizUiDraw` calls are also public:
`vizDrawGearbox(d, state, gearView)` in `viz.gearbox` and `vizDrawEnginePanel(d, state, panel)` in
`viz.enginepanel`. `vizUiUpdate` calls `vizGearUpdate(view, state, dt)` and `vizPanelUpdate(panel, state, dt)`.

The live example in `apps/drive/src/drive` needs three additions and nothing else:

1. `vizUiNew` once, and `vizUiAttachEngine(u, eng.sys)` once.
2. The five calls above in the frame, with `vizFillFromHifi(v, car.s, car.diag, car.input, car.p, car.eng.sys)`
   (`car` is the `DrvCar`) for the combustion car and `null` for the engine pointer of the electric car.
3. Optional: `vizCycRecord(u.pn.cyc, s)` after each `eng_step` in `drvEngStep` (`drive.drv_engine`). With that
   call the cycle table comes from the live engine and the shadow engine is not needed.

## State

`VizState` in `viz.state` is a struct of `f64`. Units are SI except where the name says otherwise. Flags are 0 or
1. `vizStateReset` sets the neutral values: zero for most fields, 1 for gear, `lambda` and the state of charge, 900
and 7200 rpm for idle and redline, 355 V for the DC link, 20 C and 25 C for the temperatures.

`vizFillFromHifi(v, s, d, u, p, eng)` takes the state, diagnostics, input and parameters of `vehicle.hifi` and the
engine pointer `EngSys` (null when there is none). It calls `vizFillFromDrivetrain` with the same fields, which
takes the drivetrain pieces directly (`DtrParams`, `DtrState`, `DtrOut`, four wheel speeds). The headless example
uses that form because it runs the drivetrain on a bench without a body. `vizFillEngine(v, eng)` fills the engine
part alone, and `vizFillThermal(v, ec, blockC, headC)` replaces the coolant and oil temperatures with those of the
thermal module (`thermal.engcool`).

| Field | Unit | Meaning and source | Filled by |
|---|---|---|---|
| `time_s` | s | Simulation time. Set by the host (vizFillFromDrivetrain leaves 0). | `host` |
| `speed_ms` | m/s | Vehicle speed, the length of `HvState.velocity`. | `vizFillFromHifi` |
| `is_electric` | flag | 1 for the electric drive, `DtrParams.kind`. | `vizFillFromDrivetrain` |
| `front_share` | 1 | Share of drive torque to the front axle, `DtrParams.frontShare`. Above 0.01 the centre coupling is drawn. | `vizFillFromDrivetrain` |
| `gear` | 1 | Engaged gear: 0 neutral or shifting, 1 to `gear_count`, `gear_count + 1` reverse. `DtrOut.gear`. | `vizFillFromDrivetrain` |
| `gear_pending` | 1 | Gear being selected during a shift, `DtrState.pendingGear`. | `vizFillFromDrivetrain` |
| `gear_count` | 1 | Forward gears, `DtrParams.gearCount`. | `vizFillFromDrivetrain` |
| `shift_timer_s` | s | Time left in the shift, `DtrState.shiftTimer`. Above 0 means the torque is interrupted. | `vizFillFromDrivetrain` |
| `shift_time_s` | s | Length of a shift, `DtrParams.shiftTime`. | `vizFillFromDrivetrain` |
| `rpm` | rpm | Engine or motor speed, `DtrOut.rpm`. | `vizFillFromDrivetrain` |
| `rpm_idle, rpm_redline` | rpm | `DtrParams.idleRpm`, `redlineRpm`. | `vizFillFromDrivetrain` |
| `rpm_limit` | rpm | Rev limiter, `EngParams.rpm_limit` when an engine is passed, else `upshiftRpm`. | `vizFillEngine` |
| `clutch_pedal` | 0..1 | Clutch pedal, 0 engaged. `HvInput.clutch`, left at 0 for the automatic clutch (-1). | `vizFillFromDrivetrain` |
| `clutch_locked` | flag | `DtrOut.locked`. | `vizFillFromDrivetrain` |
| `clutch_slip_rads` | rad/s | Flywheel speed minus input shaft speed, `DtrOut.clutchSlip`. | `vizFillFromDrivetrain` |
| `clutch_torque_nm` | N m | Torque through the clutch, `DtrOut.clutchTorque`. This is the torque on the input shaft. | `vizFillFromDrivetrain` |
| `engine_torque_nm` | N m | Torque at the flywheel, or the motor shaft torque, `DtrOut.engineTorque`. | `vizFillFromDrivetrain` |
| `engine_power_w` | W | `DtrOut.enginePower`. | `vizFillFromDrivetrain` |
| `gear_loss_w, clutch_loss_w, diff_loss_w, coupling_loss_w` | W | Power ledger of `DtrOut`. | `vizFillFromDrivetrain` |
| `wheel_w_fl, _fr, _rl, _rr` | rad/s | Wheel speeds, `HvCorner.spin`, or the bench wheel speeds. | `vizFillFromHifi` |
| `wheel_t_fl, _fr, _rl, _rr` | N m | Wheel torque from the half-shafts, `DtrOut.t0` to `t3`. | `vizFillFromDrivetrain` |
| `throttle` | 0..1 | Pedal, or the engine throttle when an engine is passed (`EngSys.throttle`). | `vizFillFromDrivetrain, vizFillEngine` |
| `brake` | 0..1 | Brake pedal. | `vizFillFromDrivetrain` |
| `crank_deg` | deg | Reference crank angle of the engine, `EngSys.theta`. The panel keeps its own angle. | `vizFillEngine` |
| `spark_adv_deg` | deg BTDC | Spark advance, `EngSys.adv`. | `vizFillEngine` |
| `lambda` | 1 | `EngCycle.lambda` of the last cycle. | `vizFillEngine` |
| `ve` | 0..1 | Volumetric efficiency, `EngCycle.ve`. | `vizFillEngine` |
| `imep_bar, bmep_bar, pmep_bar, fmep_bar` | bar | Mean effective pressures of the last cycle, `EngCycle`. | `vizFillEngine` |
| `torque_ind_nm, torque_brake_nm` | N m | Indicated and brake torque of the last cycle. | `vizFillEngine` |
| `power_kw` | kW | Brake power of the last cycle. | `vizFillEngine` |
| `p_im_kpa, p_em_kpa` | kPa | Intake and exhaust plenum pressure, `EngSys.pim.p`, `pex.p`. | `vizFillEngine` |
| `t_exh_k` | K | Mass-weighted exhaust gas temperature, `EngCycle.t_exh`. | `vizFillEngine` |
| `p_max_bar` | bar | Peak cylinder pressure of the last cycle. | `vizFillEngine` |
| `knock` | 1 | Livengood-Wu knock integral, 1 and above is knock. `EngCycle.knock`. | `vizFillEngine` |
| `fuel_kgs` | kg/s | Fuel flow, `EngCycle.m_fuel` times rpm over 120, or `DtrOut.fuelRate`. | `vizFillEngine` |
| `bsfc_gkwh` | g/kWh | `EngCycle.bsfc`. | `vizFillEngine` |
| `fuel_cut, limiter` | flag | `EngSys.fuel_on == 0`, and rpm above `rpm_limit`. | `vizFillEngine` |
| `coolant_c, oil_c` | C | `EngSys.t_cool`, `t_oil`, or the thermal module through `vizFillThermal`. | `vizFillEngine, vizFillThermal` |
| `block_c, head_c` | C | Block and head temperature from the thermal module. Default 20. | `vizFillThermal` |
| `cycles` | 1 | Cycles finished by the engine. | `vizFillEngine` |
| `soc` | 0..1 | Battery state of charge, `DtrOut.soc`. | `vizFillFromDrivetrain` |
| `battery_power_w, battery_current_a` | W, A | Terminal power and current, positive on discharge. | `vizFillFromDrivetrain` |
| `pack_temp_c` | C | `DtrState.batteryTemperature`. | `vizFillFromDrivetrain` |
| `motor_id_a, motor_iq_a, motor_eta, motor_loss_w, inverter_loss_w, motor_torque_limit_nm` | A, 1, W, N m | The machine of `electric.drive` evaluated at the present torque and speed, about 20 times a second, by `vizPanelUpdate`. | `vizPanelUpdate` |
| `motor_temp_c, inverter_temp_c` | C | Set by the application. Default 25. | `host` |
| `dc_voltage_v` | V | DC link voltage. Default 355, the nominal pack voltage. | `host` |

## Keyboard

| Key | Action |
|---|---|
| P | Show or hide the engine panel. It slides in from the right edge in about a third of a second. |
| B | Show or hide the gearbox view. It slides in from the left. |
| K | Switch the gearbox view between the cutaway and the schematic. |

The codes are the macOS codes of `stdlib/gfx.flow` (35, 11, 40). `vizKeysPoll(g, u)` reads them from the window and
`vizKeyPress(u, code)` takes a code from the host. The HUD uses P for the palette (`hud.keys`). A host that wants both
can move one of them. The codes are the constants `VIZK_P`, `VIZK_B` and `VIZK_K` in `viz.ui`, and the HUD
constant is `HUDK_P`. B and K are free in `drive_pro` and in the HUD.

## Layout rules

All sizes are in HUD points, scaled by the display scale and the layout factor
`k = min(width / 1440, height / 900)`, never below 0.6 (`hud.hud.hud_layout_factor`). The gearbox view is 930 x 290
points and is anchored to the top left. The panel is 340 x 508 points and is anchored to the top right. Both are
translucent (86 and 84 percent) and are clipped to their rectangles. `vizUiLayout(u, d, hudLayout)` places them
for the layout that the HUD shows.

| HUD layout | Panel | Gearbox view |
|---|---|---|
| Cockpit | Top 8, right edge 12 from the border, 504 points of height. The cluster starts at y 520. | Left 12, top 200. Ends at y 490, above the cluster. |
| Chase | Top 8, right edge 12, full height. | Left 12, top 200. |
| Race | Top 204, right edge 272 from the border, which is left of the map, the assist lights and the pedals. | Left 12, top 200, narrowed to end 8 points before the panel when it is open. |
| Telemetry | Top 8, right edge 12. | Left 676, right of the graphs. Narrowed to fit, and the table is dropped below a scale of 0.62. |
| Debug | Top 8, right edge 12. | Left 12, top 200. |

When a rectangle does not fit it is scaled down, with a floor of 0.55 for the gearbox. The panel is scaled by
`min(1, free height / 508)`, which is 0.992 in the cockpit layout. The views never cover the speedometer,
tachometer, gear, shift lights, pedals, assist lights, minimap, lap box or tire box of the layout they run with.
`tests/viz/viz_test_layout.flow` checks that for every layout at 1440 x 900, 2880 x 1800 and 1920 x 1080 against
the rectangles of the HUD widgets. The debug layout has no rectangle list in that test and is only checked against
the display bounds.

## Gearbox view

The box of `vehicle.drivetrain` is drawn as a three-shaft box: input shaft, countershaft, output shaft, the
constant-mesh pair, six forward pairs and a reverse pair with an idler, three synchronisers and a reverse ring, a
shift rail with forks, the clutch (flywheel and friction disc), the final drive with the differential, and the two
wheels. The electric car has a motor and one reduction pair instead.

![Cutaway](media/viz/gearbox_00064_x2.png)

Tooth counts come from `viz.gears.vizBoxNew`. A search over the tooth sum of a pair and the constant-mesh pair
finds integer tooth counts with one module, so every pair has the same centre distance, that reproduce each ratio of
the model. Pitch circles are drawn at `z * module / 2`. The tolerance is 1.5 percent of each ratio
(`VIZ_TOOTH_TOL`) and the result is inside it.

| Gear | Model ratio | Teeth on the countershaft | Teeth on the output shaft | Ratio from the teeth | Error |
|---|---|---|---|---|---|
| Constant mesh | | 31 on the input shaft | 37 | 1.194 | |
| 1 | 3.60 | 17 | 51 | 3.581 | -0.54 % |
| 2 | 2.20 | 24 | 44 | 2.188 | -0.54 % |
| 3 | 1.50 | 30 | 38 | 1.512 | +0.79 % |
| 4 | 1.14 | 35 | 33 | 1.125 | -1.29 % |
| 5 | 0.90 | 39 | 29 | 0.888 | -1.39 % |
| 6 | 0.75 | 42 | 26 | 0.739 | -1.48 % |
| Reverse | 3.40 | 20 | 57 (idler of 14) | 3.402 | +0.05 % |
| Final drive | 3.90 | 10 | 39 | 3.900 | 0 |

The numbers on the shafts, the table and the torque flow use the ratio of the model. The tooth counts decide the
size and the motion of the gears.

How it moves.

- Every shaft angle is the integral of the true shaft speed times one common factor. The input shaft speed is the
  flywheel speed less the clutch slip. The output shaft speed is the mean speed of the driven wheels times the
  final drive. With a gear in, the input shaft follows the output through the ratio. In neutral the free gears
  turn at the speed the countershaft gives them, which is not the speed of the output shaft, and the ring of the
  synchroniser slides between them. The ratios between all speeds are exact.
- The common factor makes the fastest element turn at most 7 degrees per drawn frame, with a rate that still rises
  with rpm. The label shows the slow motion as `SLOW MOTION 1:n`, or `REAL TIME` when the true motion is slower than
  the limit. At 3000 rpm and 60 frames per second the factor is about 1:60.
- Meshing gears take their phase from the gear they mesh with (`vzMeshPhase`), so the teeth interleave in every
  frame. Gears that share a shaft turn together.
- During a shift the model sets the gear to neutral for `shiftTime`, 0.25 s. The ring of the old gear goes to
  neutral in the first 35 percent, the rail moves, and the new ring slides in during the last 35 percent
  (`vizSyncSlide`). The shift bar and the amber bands in the torque history show the interruption.
- Power flow is coloured by the torque on each element, from grey to orange as `sqrt(|T| / 600 N m)`, with the
  torque in newton metres on the input shaft, the countershaft and the output shaft. Negative output torque (engine
  braking) draws the output bar in green.
- The clutch disc takes a colour from the friction power, slip times torque, smoothed, with 30 kW as full scale.
  The gap between flywheel and disc follows the pedal.
- The differential shows the carrier, the two spider gears and the two wheels at their own speeds. The spider gears
  turn at half the speed difference. With a front share above 0.01 a centre coupling shows the speeds of the front
  and rear axle.
- The schematic is the same box as bars whose length is the pitch diameter. The bars of a meshing pair touch, and the
  ticks on each bar move at the surface speed of the gear.

![Schematic](media/viz/gearbox_schematic.png)

The table shows for every gear the ratio, the input rpm that gear would give at the present wheel speed, the
output rpm, the torque in, the torque out and the efficiency. The row of the engaged gear uses the clutch torque and
is shaded. Other rows use the engine torque, so they show what the gear would deliver. The efficiency is the
constant `DtrParams.gearEfficiency` of the model, 0.96. The model has no dependence on gear, speed or load, so the
column does not vary.

## Engine panel

Combustion engine.

- Cylinders: one column per cylinder (four or six, from the engine parameters). Each column draws the crank, the
  rod, the piston and the two valves at the crank angle of that cylinder, the gas in the chamber, the spark plug and a
  label with the stroke. The crank angle of cylinder k is the reference angle less its firing offset
  (`eng_cyl_angle`). The number under a column is lit amber in the 35 degrees before firing TDC and orange in the 25
  degrees after. The firing order is read from the engine geometry and printed (1 3 4 2 or 1 5 3 6 2 4).
- Slider-crank: the pose comes from `vizPose`, which places the crank pin at `(a sin t, a cos t)` and finds the
  wrist pin on the cylinder axis at distance `l` from it. The distance of the piston from top dead centre is then
  `a (1 - cos t) + l - sqrt(l^2 - a^2 sin^2 t)`. The test compares it with the exact formula. The drawing is to
  scale at 0.44 point per millimetre for the four cylinder engine, valve lift included.
- Valves: lift is the cosine of the engine (`eng_lift_i`, `eng_lift_e`). An open valve is drawn in colour with flow
  arrows.
- Combustion: the burned zone grows from the plug as a kernel whose area follows the burned mass fraction of the
  recorded cycle. The ring at its edge takes a colour from the heat release rate, the slope of the burned fraction,
  scaled to its peak in the cycle. The burned zone takes its colour from the burned gas temperature and the unburned
  zone from the unburned temperature. The spark shows as a flash at the spark angle of the cycle.
- Pressure-volume diagram: the loop of the last cycle of cylinder 1 as a faint trace, the last 120 degrees as a bright
  trace that fades toward the past, and a dot at the present angle.
- Pressure against crank angle: the last cycle with the lift curves of both valves below it, the spark angle, the
  angle of 50 percent burned (from the burned mass fraction scaled between its value at the spark and its maximum)
  and a cursor.
- Torque pulsation: the gas torque of all cylinders over the cycle with the indicated mean and a cursor.
- Numbers: indicated and brake torque, power, BMEP, IMEP, volumetric efficiency, lambda, spark advance, exhaust
  temperature, manifold pressure, throttle, fuel flow, BSFC, coolant and oil temperature, peak pressure, pumping MEP
  and the knock integral with a lamp. The bar under the title shows rpm with the limiter mark. A red chip says
  `FUEL CUT` or `REV LIMIT`.

How the animation is fed. The panel never calls the thermodynamics for the drawing. `viz.cycle` keeps a table of
360 bins (2 degrees) over the 720 degree cycle with the pressure, the two zone temperatures, the burned mass
fraction and the gas torque of cylinder 1. `vizCycRecord(cycle, sys)` reads the state after an engine step and
writes the bin of the crank angle. When the crank passes the end of the cycle the buffer becomes the last cycle and
its metrics (peak pressure, spark, burn angles, net work) are computed once. The panel replays the last cycle by
interpolation at the crank angle of each cylinder, so all cylinders show the same cycle shifted by their offsets.
Two ways fill the table.

- The host calls `vizCycRecord(u.pn.cyc, sys)` after each `eng_step` of its own engine. The cost is a few reads and
  writes per crank step.
- Without that call, `vizUiAttachEngine` creates a shadow engine (`viz.shadow`). It shares the property tables of the
  live engine, is held at the live speed, throttle, spark and fuel state, and takes 30 crank steps (2 degrees each) per
  frame, so the table refreshes every 12 frames. This is the way the headless example runs. The table then holds a
  steady cycle at the present operating point and lags the live engine in a fast transient. It is a second engine,
  and its cost is the number of steps it takes, `u.stepsLast` per frame.

The panel has its own crank angle. It advances by the engine speed times the frame time, and when that would exceed
9 degrees per frame (scaled with rpm the same way as the gearbox) it is shown in slow motion with the factor in the
title row. At 3000 rpm and 60 frames per second the factor is about 1:48.

Electric drive. The panel shows the motor (a stator with twelve coils lit by the torque and a rotor with eight
magnets turning at the motor speed), the torque, shaft power and torque limit, an efficiency map with the operating
point, the dq currents as a vector in the current plane, the pack power of the last 6 s, the state of charge, the
pack and the losses. The vehicle uses the DC machine of Herbie. The panel evaluates the permanent magnet machine of
`libraries/vehicle-sim/src/electric` (`el_drive`, `el_torque_limit`) at the same torque and speed about 20 times a second of simulated
time, with the torque clamped to the limit of that machine. The currents, efficiency and losses are therefore those
of the `electric` model. The machine in the vehicle has its own. The efficiency map has 22 x 12 cells of `el_drive`,
filled two cells per frame at start.

![Electric](media/viz/electric_00080_x1.png)

## Verification

`tools/run_viz_tests.sh` runs every test in `tests/viz`. Each test is a program that prints `PASS name n checks`.

| Test | Checks | Result |
|---|---|---|
| `viz_test_gears` | Tooth counts reproduce every ratio within 1.5 percent and share a centre distance. Shaft speeds follow the ratios. Torque through the box conserves power: output power is eta times input power driving and input power over eta coasting. On the heavy bench of `test_dtr_gearbox` the output torque of the drawing times the final drive and the differential equals the wheel torque of the drivetrain model. | worst bench error 0.17 percent (gear 1), 0.01 percent in gear 6 |
| `viz_test_geometry` | The drawn piston distance, rod angle and rod length against the exact slider-crank formulas over 721 angles. Cylinder phases against the firing order of the inline four (1-3-4-2) and six (1-5-3-6-2-4), one firing every 720 / n degrees. Valve lift peaks and closes where the engine says. | formula errors below 1e-12 |
| `viz_test_pv` | Area of the loop in the cycle table against the net indicated work of cylinder 1 that the engine accumulates in its own run at 0.5 degree steps, at 3000 rpm, 1500 rpm and 5000 rpm. Peak pressure and spark angle of the table. Replay returns the recorded bins. | area within 0.08 percent of the engine work, peak pressure within 0.3 percent |
| `viz_test_layout` | Rectangles inside the display, off the HUD widgets of each layout, not overlapping each other, at three display sizes. Nothing drawn outside the two rectangles with the clip on and with the clip off. | 0 pixels outside in all 30 runs |
| `viz_test_render` | FNV-1a hash of a rendered 1440 x 900 frame against the committed reference `tests/viz/reference/frame.png`. A changed torque gives a different hash. | hash 1748088089 |
| `viz_test_behavior` | Keys, slide, rotation limit and ratio preservation in slow motion, real time at low speed, synchroniser ring during a shift, the fill functions, motor panel against `pm_torque`. | |

![Reference frame](../tests/viz/reference/frame.png)

The pressure-volume test caught an error of the first version. Bins were filled at the edge of the bin but read at the
centre, which shifted the pressure by one degree against the volume and gave an area 3.8 percent too large. The
bins now hold the state at their own angle.

## Performance

`tests/viz/viz_bench.flow` times `vizUiDraw` for 300 frames after 60 warm-up frames with the state changing every
frame, on this Mac (Apple silicon) while other agents were building (load average 13 to 15). Milliseconds, median of two
runs. The layout is the same at both sizes, so 2880 x 1800 has four times the pixels.

| View | 1440 x 900 | 2880 x 1800 |
|---|---|---|
| Gearbox, cutaway | 0.42 to 0.44 | 1.10 to 1.14 |
| Engine panel, combustion | 0.18 to 0.19 | 0.53 to 0.55 |
| Both | 0.61 to 0.64 | 1.58 to 1.63 |
| Electric: motor panel and reduction view | 0.61 | 1.87 to 1.95 |

The 95th percentile of the combined view is 0.73 to 0.83 ms at 1440 x 900 and 1.96 to 2.05 ms at 2880 x 1800. The
budget of about 2 ms for both views at 1440 x 900 is met with a factor of three. The machine was shared, so the worst
single frames reach 1 to 3 ms.

Other costs per frame.

- The shadow engine that feeds the cycle table takes 30 crank steps of 2 degrees per frame, 0.19 ms. With the host
  hook `vizCycRecord` instead, the cost is a few reads and writes per engine step.
- `vizUiUpdate` for the gearbox and the panel is a few dozen arithmetic operations. The efficiency map of the
  electric drive evaluates `el_drive` for two cells per frame during its first 132 frames. The motor itself is
  evaluated 20 times a second of simulated time.
- The replay of the cycle table is one interpolation per channel per cylinder.

Before and after. A sampling profile of the combined view at 1440 x 900 put 39 percent of the samples in `hdRun`
(the span fill under the translucent panels, the gear discs and the chart backgrounds), 13 percent in `hdAccLine`
(the line strokes of the charts), 9 percent in `hdSpan`, 8 percent each in `hdPolyGen` (the teeth) and `vzEllipse`,
6 percent in `hdBlendPx` and 4 percent in glyph blits. Two changes followed. Each gear drew its back face with all
teeth, and now draws only a plain disc there, which halves the tooth polygons. The valve lift curves drew 120
segments each and now draw 60. The gearbox went from 0.56 to 0.70 ms to 0.42 to 0.44 ms in runs under the same load.
The panel backgrounds and the translucent fills remain the largest part and were left as they are.

## Limits

- The gearbox efficiency is the constant of the model. The drawing shows no gear or load dependence because the model has none.
- The differential, the final drive and the clutch heat are the model's own quantities. The front axle of an all
  wheel drive car is drawn as the centre coupling and the front wheel speeds. No front differential is drawn.
- Gears are discs seen at an angle, so a pair meshes at the tips of two ellipses. The tooth contact is a rendering of the
  phase. No contact is simulated. Helical gears, bearings, oil and the housing are not modelled.
- Slow motion is needed at any rpm above about 50. The label shows the factor and the angles keep the true ratios.
- The cycle table holds one cycle of cylinder 1, replayed for all cylinders. Cycle to cycle variation does not
  appear. With the shadow engine the table follows the operating point with a delay of a few cycles in a transient.
- The headless recording runs the drivetrain on a bench. It has no body, so speeds are wheel speeds times the wheel
  radius, and the live example in `apps/drive/src/drive` has not been wired to the views. Nobody opened a window.
- The race layout moves the panel left of the HUD widgets, so it ends 272 points from the right border.
- The rectangle list for the debug layout is not checked. The key P is also the palette key of the HUD.

## Compiler problems

Found with `flow` 2.0.0 on this Mac.

1. A bundle of more than 99 modules breaks the rename of private functions that share a name. `flowc` writes
   `#define approach __flowc_m<index>_approach` for the module with the higher index (`compiler/src/resolve.flow`, near
   line 3066) and writes the index with at most two digits, `48 + mi / 10` and `48 + mi % 10`. From index 100 the
   first character is `:` and from 110 it is `;`. clang then stops with `expected identifier or '('` and `invalid
   suffix '_approach' on integer constant`. `vehicle.driveinput` and `drive.drv_gearbox` both define a private
   `approach`. The reproducer is below. Any program that links `drive.drv_session` and enough other modules to pass
   100 reproduces it. The headless example avoids the drive session and runs the drivetrain on its bench for that
   reason.

```
import "stdlib/gfx.flow"
import drive.drv_session { DrvSes, drvSesNew }
import drive.drv_gearbox { GBX_AUTO }
import viz.ui { VizUi }
import hud.hud { hud_draw }
import electric.drive { el_params_default }
function main() -> i32 {
    let s: DrvSes = drvSesNew(false, GBX_AUTO, 2.0)
    println(s.time)
    return 0
}
```

   Run with `flow record repro.flow --frames 1 --out build/rec` from the repository root. The generated C has
   `#define approach __flowc_m;0_approach`, which is index 110. Without the last two imports the index is 99 and the
   program builds.

2. `//` is not a comment in Flow. The parse error is `unexpected token '/'`, without the line.
3. `println` prints a float with six decimals, so errors below 1e-6 print as zero. The tests print them scaled.

## Commands

```
tools/run_viz_tests.sh                       # all tests in tests/viz
tools/run_viz_tests.sh pv layout             # selected tests
flow run tests/viz/viz_bench.flow            # cost per frame of each view at two sizes
flow run examples/viz/viz_still.flow         # still frames of both views from a fixed state, into build/
tools/run_viz_record.sh                      # GIFs and PNG stills of the three scenes, into docs/media/viz
tools/run_viz_record.sh gearbox              # one scene
```

The recording runs `examples/viz/viz_drive_record.flow` under `flow record`:

```
VIZ_KASE=0 VIZ_FF=48 FLOW_GFX_RECORD_SCALE=1 flow record examples/viz/viz_drive_record.flow --frames 128 --skip 1 \
    --out build/viz_rec --gif docs/media/viz/gearbox.gif --fps 20 --width 600
```

`VIZ_KASE` is 0 for the gearbox scene, 1 for the panel and 2 for the electric drive. `VIZ_FF` fast forwards frames of
0.05 s. `FLOW_GFX_RECORD_SCALE=2` records at 2880 x 1800. `VIZ_STILLS=prefix` with `VIZ_STILL_FRAMES=a,b,c` writes
PPM stills. Run from the repository root, because the engine map is read from a relative path.
