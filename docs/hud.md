# HUD

A heads-up display for the driving examples. It draws a cockpit instrument cluster, a chase view
HUD, a race HUD, scrolling telemetry graphs and a debug panel into an RGB8 framebuffer, at the
device pixel size of the display. The module lives in `libraries/ui/src/hud` and does not depend on the vehicle
or world code except in the adapter modules.

![Cockpit cluster](media/hud/layouts/cockpit_trip.png)

## Use

```
import hud.hud { hud_display_new, hud_draw }
import hud.telemetry { HudTelemetry, hudTelemetryNew, hudTelemetryReset }
import hud.config { HudConfig, hudConfigNew }

let d: ptr<HudDisplay> = hud_display_new(pixels, width, height, scale)
let t: ptr<HudTelemetry> = hudTelemetryNew()
let c: ptr<HudConfig> = hudConfigNew()

# every frame, after the scene has been drawn into pixels
hudTelemetryReset(t)
t.speed_ms = ...        # fill what the vehicle has
hud_draw(d, t, c)
gfx_blit_rgb(g, 0, 0, width, height, pixels)
```

`pixels` is the buffer that `gfx_blit_rgb` takes: `width * height * 3` bytes of RGB, row 0 at the top.
`width` and `height` are device pixels and `scale` is the display scale from `gfx_metrics` (2 on a
Retina display). The HUD scales every size by `scale`, so the picture has the same layout at 1x and
2x and every edge lands on device pixels. Call `hud_display_resize` after a window resize.

`hud_draw` keeps its memory in the display: the needle springs, the 10 second histories, the fade
levels and the peak marker. One display belongs to one HUD. `drive-pro` and other callers only need
the three structs and `hud_draw`.

### Adapters

| Function | Module | Source |
|---|---|---|
| `hud_fill_from_session(t, ss)` | `hud.adapt_vehicle` | the standalone model, a `vehicle.drivesession` session |
| `hud_fill_from_hifi(t, s, d, u, p, fuelUsed)` | `hud.adapt_hifi` | the research-grade model: `HvState`, `HvDiag`, `HvInput`, `HvParams` |
| `hud_track_from_path(state, path)` | `hud.adapt_world` | the closed track of the drive example |
| `hud_track_from_world_road(state, rid)` | `hud.adapt_world` | the spline nodes of a world road |

Both fill adapters reset the struct first and write every field their model has. The fields they
leave alone stay NaN. `tests/hud/hud_test_adapt_hifi.flow` checks that the research-grade adapter
equals the columns of the telemetry recorder for the same step.

## Telemetry fields

`HudTelemetry` is a flat struct of `f64`. NaN means the value is not available, and the widgets that
need it draw a grey dash. Flags are 0 or 1. Units are SI, with temperatures in degrees Celsius.
Signs follow [vehicle-metrics.md](vehicle-metrics.md): speed and longitudinal acceleration are
positive forward, lateral acceleration, yaw and steering are positive to the left. Wheels are front
left, front right, rear left, rear right.

The column is the channel of the telemetry recorder in [vehicle-metrics.md](vehicle-metrics.md). The
standalone column says where `hud_fill_from_session` takes the value, with a dash when the model does
not have it. The last column names the engine or thermal module that holds the quantity.

| Field | Unit | Telemetry column | Standalone model | Engine or thermal module |
|---|---|---|---|---|
| `time_s` | s | `time_s` | session clock | |
| `speed_ms` | m/s | `speed_ms` | `forwardSpeed` | |
| `accel_long_ms2` | m/s^2 | `ax_ms2` | acceleration along the body forward axis | |
| `accel_lat_ms2` | m/s^2 | `ay_ms2` | minus the acceleration along body right | |
| `yaw_rate_rads` | rad/s | `yaw_rate_rads` | angular velocity about Y | |
| `sideslip_rad` | rad | `sideslip_rad` | | |
| `heading_rad` | rad | `yaw_rad` | from the forward axis | |
| `pos_x_m`, `pos_z_m` | m | `x_m`, `z_m` | position | |
| `throttle` | 1 | `throttle` | inputs | |
| `brake` | 1 | `brake_pedal` | inputs | |
| `clutch` | 1 | none (`HvInput.clutch`, inverted) | | `vehicle.drivetrain` |
| `steer_wheel_rad` | rad | `steer_wheel_rad` | road wheel angle over `maxSteer` times the lock | `vehicle.steersys` |
| `steer_lock_rad` | rad | none | constant 7.85 | |
| `rpm` | rpm | `engine_rpm` | `drivelineRpm` | `engine.eng_engine` `omega` |
| `rpm_idle`, `rpm_redline`, `rpm_shift` | rpm | none | `idleRpm`, `redlineRpm`, `upshiftRpm` | `DtrParams` |
| `gear` | 1 | `gear` | `drive.gear`, 1 for the electric car | `vehicle.drivetrain` |
| `gear_count` | 1 | none | `gearCount` | `DtrParams` |
| `clutch_slip_rads` | rad/s | `clutch_slip_rads` | engine speed minus the speed the wheels impose | `vehicle.drivetrain` |
| `engine_torque_nm` | N m | `engine_torque_nm` | `shaftTorque` | `engine.eng_engine` |
| `engine_power_w` | W | `engine_power_w` | torque times `shaftSpeed` | |
| `coolant_c` | C | none | | `engine.eng_engine` `t_cool`, in K |
| `oil_c` | C | none | | `engine.eng_engine` `t_oil`, in K |
| `oil_pressure_kpa` | kPa | none | | |
| `intake_c` | C | none | | `engine.eng_engine` `pim` |
| `boost_kpa` | kPa | none | | `engine.eng_engine` `pim.p` minus ambient |
| `fuel_level` | 0 to 1 | none | | |
| `fuel_rate_kgs` | kg/s | `fuel_flow_kgs` | `fuelPower` over 43 MJ/kg | `engine.eng_engine` |
| `fuel_used_kg` | kg | `fuel_used_kg` | | |
| `is_electric` | flag | none | `ss.electric` | `DtrParams.kind` |
| `soc` | 0 to 1 | `soc` | battery state of charge | `herbie.battery` |
| `battery_power_w` | W | `battery_power_w` | `batteryTerminalPower` | `herbie.battery` |
| `battery_current_a` | A | `battery_current_a` | `batteryCurrent` | |
| `motor_temp_c` | C | none | | `herbie.motors` |
| `pack_temp_c` | C | none | `batteryTemperature` | `herbie.thermal` |
| `fz_{fl,fr,rl,rr}_n` | N | `fz_*_n` | `WheelDiag.normal` | |
| `tire_surface_*_c` | C | `tire_surface_*_c` | | tire thermal model |
| `tire_carcass_*_c` | C | `tire_carcass_*_c` | | tire thermal model |
| `tire_pressure_*_pa` | Pa | `tire_pressure_*_pa` | | |
| `brake_temp_*_c` | C | `brake_temp_*_c` | brake disc `ThermalState` | `herbie.thermal` |
| `util_*` | 1 | `util_*` | from `fx`, `fy`, friction and load | |
| `wear_*` | 0 to 1 | none | | |
| `abs_active`, `tc_active`, `esc_active` | flag | none | `abs` and `tc` from slip against the thresholds, no ESC | `BksOut` flags |
| `check_engine`, `oil_pressure_low`, `battery_warning` | flag | none | | |
| `handbrake_on`, `seatbelt_open`, `door_open` | flag | none | | |
| `lights_low`, `lights_high` | flag | none | | |
| `turn_left`, `turn_right`, `hazard` | flag | none | | |
| `damage` | 0 to 1 | none | | |
| `odo_m`, `trip_m` | m | none | | |
| `clock_s` | s | none | | |
| `outside_c` | C | none | | |
| `ambient_light` | 0 to 1 | none | | |
| `lap` | 1 | `lap` | laps plus one | |
| `lap_time_s` | s | `split_s` | lap timer | `vehicle.metrics.laptimer` |
| `last_lap_s`, `best_lap_s` | s | none | lap timer | |
| `sector` | 0 to 2 | `sector` | | |
| `sector{1,2,3}_s`, `best_sector{1,2,3}_s` | s | none | | |
| `delta_s` | s | none | | |
| `position`, `field_size` | 1 | none | | |
| `gap_ahead_s`, `gap_behind_s` | s | none | | |
| `track_progress` | 0 to 1 | none | nearest path node over the node count | |
| `frame_ms`, `physics_ms`, `draw_distance_m` | ms, m | none | | |

Fields with a blank last two columns come from the application. `hud.demo_app` shows one way to keep
them: the odometer, fuel level, a first-order engine thermal model, the lights, the signals, the
sectors and the delta against the best lap. It is synthetic and used by the examples only.

`hudFieldNames()` lists every field in order, and `tests/hud/hud_test_behavior.flow` checks that the
list has one name per struct field.

## Configuration

`HudConfig` is a plain struct. `hudConfigNew()` gives the defaults.

| Field | Meaning | Default |
|---|---|---|
| `visible` | draw the HUD at all | 1 |
| `layout` | `HUD_LAYOUT_COCKPIT`, `CHASE`, `RACE`, `TELEMETRY`, `DEBUG` | cockpit |
| `widgets` | mask of `HUD_W_*` bits; a widget draws when the layout has it and its bit is set | all except debug |
| `mfd_page` | page of the multi-function display: trip, tires, drive, power | 0 |
| `speed_unit` | `HUD_SPEED_KMH` or `HUD_SPEED_MPH`; also sets km or miles for distances | km/h |
| `temp_unit` | `HUD_TEMP_C` or `HUD_TEMP_F` | C |
| `fuel_unit` | `HUD_FUEL_L100`, `HUD_FUEL_KML`, `HUD_FUEL_MPG` | L/100 km |
| `palette` | `HUD_PALETTE_DEFAULT` or `HUD_PALETTE_SAFE` | default |
| `night` | `HUD_NIGHT_OFF`, `ON`, `AUTO` | off |
| `auto_brightness` | scale the brightness with `ambient_light` | 0 |
| `brightness` | colour multiplier, 0.05 to 1 | 1 |
| `opacity` | opacity of everything the HUD draws | 1 |
| `panel_alpha` | opacity of panel backgrounds | 0.62 |
| `ui_scale` | extra size factor on top of the layout factor | 1 |
| `tach_digital`, `speed_digital` | digital form of the tachometer and the speedometer | 0 |
| `redline_flash` | flash the red zone at the redline | 1 |
| `shift_start` | fraction of the shift rpm where the first shift light comes on | 0.86 |
| `shift_leds` | number of shift lights | 11 |
| `needle_damping` | 0 for no damping, larger is slower | 1 |
| `fade_seconds` | time for a widget to fade in or out | 0.25 |
| `tach_max_rpm`, `speed_max_kmh` | axis maxima, 0 for automatic | 0 |

The widget bits are `HUD_W_TACH`, `SPEED`, `GEAR`, `SHIFT`, `PEDALS`, `ASSIST`, `STEER`, `GMETER`,
`ENGINE`, `TIRES`, `WARN`, `SIGNALS`, `ODO`, `MINIMAP`, `LAP`, `GRAPHS`, `DEBUG` and `MFD`.
`hudWidgetToggle(c, bit)` flips one.

Text labels come from a table in `hud.theme`. `hudSetLabel(state, id, text)` replaces any of them, so
the HUD has no fixed language. Icons are vector drawings and carry no text, apart from the letters
on the ABS icon. Numbers are formatted from the config and use no locale.

### Keys

`hud.keys` reads the keyboard through a gfx window (`hudKeysPoll`), or takes key codes from the host
(`hudKeyPress`). The codes are macOS key codes.

| Key | Action |
|---|---|
| 1 2 3 4 5 | cockpit, chase, race, telemetry, debug layout |
| 0 | show or hide the HUD |
| U | speed unit |
| Y | temperature unit |
| F | fuel unit |
| P | palette |
| I | night mode: off, on, automatic |
| O | opacity: 100, 75, 50 percent |
| 8 and 9 | brightness down and up |
| comma and period | previous and next page of the multi-function display |
| G | debug overlay |

The world drive example uses T, the square brackets, N, M, V, H, minus and equals. The HUD keys
avoid those.

## Layouts

All layouts are placed in a 1440 x 900 point design space and scaled by the smaller of the display
width over 1440 and height over 900 (never below 0.6) times `ui_scale`. Each group is anchored to a
screen edge, so a wider window keeps the margins.

### Cockpit cluster

A tachometer and a speedometer with a gear box between them, shift lights above, turn signals, a row
of warning lights and a multi-function display. A steering wheel rim sits across the bottom of the
screen and turns with the steering angle. The display has four pages, changed with the comma and
period keys.

| Trip | Tires | Drive | Power |
|---|---|---|---|
| ![](media/hud/layouts/cockpit_trip.png) | ![](media/hud/layouts/cockpit_tires.png) | ![](media/hud/layouts/cockpit_drive.png) | ![](media/hud/layouts/cockpit_power.png) |

The electric car shows the battery, the power in kilowatts with regeneration to the left of the zero
mark, and the motor and pack temperatures.

![Electric](media/hud/layouts/cockpit_ev.png)

### Chase

A compact ring with the rpm arc, the speed and the gear, the shift lights, and thin pedal bars. The
turn signals and the warning lights appear when they are lit.

![Chase](media/hud/layouts/chase.png)

### Race

Lap timer with sector boxes and the delta bar, position and gaps, the track minimap, the tire panel,
pedals, assist lights, the g-force meter and the shift lights.

![Race](media/hud/layouts/race.png)

### Telemetry

Time series of the last 10 seconds: speed, throttle, brake, steering and the four tire loads.

![Telemetry](media/hud/layouts/telemetry.png)

### Debug

Frame time and frame rate, physics step time, HUD time, resolution and scale, draw distance and a
frame time graph. Any layout can show the same panel with the debug bit (key G).

![Debug](media/hud/layouts/debug.png)

### Recordings

The recordings below are the scripted drive of the standalone model: a launch, the shifts, the
corners, the brakes and two laps of the closed track. The scene behind the HUD is drawn from the pose
of the car by `hud.backdrop`.

| Cockpit | Chase | Race | Telemetry | Debug |
|---|---|---|---|---|
| ![](media/hud/cockpit.gif) | ![](media/hud/chase.gif) | ![](media/hud/race.gif) | ![](media/hud/telemetry.gif) | ![](media/hud/debug.gif) |

PNG stills of the same run at 1440 x 900 and at 2880 x 1800 are in `docs/media/hud/stills`.

## Widgets

| Widget | Image | Notes |
|---|---|---|
| Tachometer | ![](media/hud/widgets/tach.png) | red zone from the redline that flashes, damped needle, digital form |
| Speedometer | ![](media/hud/widgets/speed.png) | km/h or mph, digital readout, digital form |
| Gear | ![](media/hud/widgets/gear.png) | R, N and gears, a clutch slip bar under the digit |
| Shift lights | ![](media/hud/widgets/shift_lights.png) | fill toward the shift point, flash past it |
| Pedals and assists | ![](media/hud/widgets/pedals_assists.png) | clutch, brake, throttle; ABS, TC and ESC lights |
| Steering | ![](media/hud/widgets/steering.png) | wheel turned by the damped angle |
| G-force meter | ![](media/hud/widgets/gmeter.png) | friction circle, trail, peak ring |
| Engine | ![](media/hud/widgets/engine_ice.png) | coolant, oil, intake, boost, fuel, consumption |
| Electric drive | ![](media/hud/widgets/engine_ev.png) | state of charge, power with regeneration, temperatures |
| Tires | ![](media/hud/widgets/tires.png) | temperature colour, load, grip use, wear, brake disc glow |
| Warning lights | ![](media/hud/widgets/warnings.png) | twelve vector icons |
| Signals | ![](media/hud/widgets/signals.png) | blink at 1.5 Hz |
| Odometer, clock | ![](media/hud/widgets/odo_clock.png) | distance in km or miles, clock, outside temperature |
| Lap timer | ![](media/hud/widgets/lap.png) | sectors, delta bar |
| Position | ![](media/hud/widgets/position.png) | rank and gaps |
| Minimap | ![](media/hud/widgets/minimap.png) | outline from the road spline, car, other cars |
| Graphs | ![](media/hud/widgets/graphs.png) | last 10 seconds |
| Debug | ![](media/hud/widgets/debug.png) | timing and resolution |
| Compact ring | ![](media/hud/widgets/compact.png) | the chase and race gauge |

## Behaviour

- Needles are second-order springs. The tachometer needle uses 26 rad/s and a damping ratio of 0.78,
  which overshoots a step by about 2 percent. The speed needle is critically damped. Frames up to
  0.1 s long stay stable. `needle_damping` scales the response.
- At the redline the red zone and the rpm number flash five times a second.
- Shift lights fill from `rpm_shift * shift_start` to `rpm_shift`. Past the shift point all lights
  flash at 7 Hz in the last colour. The flash holds for 0.2 s after the rpm falls, so a quick upshift
  stays visible.
- The delta bar fills to the left in the faster colour and to the right in the slower colour, over one
  second each way, smoothed with a 0.15 s time constant.
- `HUD_PALETTE_SAFE` uses the Okabe and Ito colours. Throttle is blue and brake is orange, good is
  sky blue and bad is orange, and the tire map runs from blue through white to orange.
- Night mode multiplies colours by 0.45. Automatic night switches on below 0.3 ambient light, or
  between 20:00 and 06:00 when there is no light sensor. Automatic brightness scales by
  `0.4 + 0.6 * ambient_light`.
- A widget fades in and out over `fade_seconds`. Changing the layout restarts every fade.
- Missing values draw a grey dash. Missing tire values draw the tire in grey.

## Drawing layer

`hud.draw` is usable on its own. Coordinates are points, scaled by `scale`; angles are in radians
with y down.

| Primitive | Function |
|---|---|
| Rectangle, snapped to device pixels | `hdRect` |
| Rectangle with exact fractional edges | `hdRectAA` |
| Rounded rectangle, fill or stroke | `hdRRect` |
| Line with butt or round caps | `hdLine` |
| Circle, ring, arc stroke | `hdCircle`, `hdRing`, `hdArc` |
| Polygon, any winding | `hdPoly` |
| Linear gradient, alpha, brightness, opacity | `hdGradient`, `hdColor`, `hdBrightness`, `hdOpacity` |
| Clip rectangle, origin | `hdClip`, `hdOrigin` |
| Text with alignment | `hdText` in `hud.text` |

Edges are anti-aliased from signed distance, or from exact area for rectangles, slanted lines,
polygons and glyphs. Everything clips to the framebuffer. `tests/hud/hud_test_draw.flow` checks the
coverage against analytic values: a horizontal line a quarter pixel off centre gives 0.25 and 0.75,
the area of lines, circles, arcs, triangles and a concave polygon matches the geometry, and shapes
across or outside the framebuffer edges leave the guard bytes around the buffer untouched.

`tests/hud/hud_test_gauge.flow` renders a tachometer, a speedometer, a gear box and shift lights at
scale 2 and compares the FNV-1a hash of the pixels with the value recorded for the reference image
`tests/hud/reference/gauge.png`.

### Text

Text is drawn from glyph outlines at the pixel size of the display, rasterised with exact area
coverage and cached per size and quarter pixel position. Characters 32 to 126 are available, and the
tilde draws the degree sign. Digits have equal width.

The outlines are DejaVu Sans and DejaVu Sans Bold. The font data was generated by
`tools/hud_gen_font.py` from the font files that ship with matplotlib. The glyph outlines are copied
unchanged apart from flattening the curves to line segments. The licence is the Bitstream Vera
licence with the DejaVu changes in the public domain, recorded in `libraries/ui/src/hud/FONT_LICENSE.txt`. The
licence allows use, copying and distribution of the font software and requires the notice to stay
with it. It does not restrict the use of the rendered text. The name "Bitstream Vera" is not used for
anything in this repository.

The built-in bitmap font (`stdlib/text.flow`) is 5 x 7 pixels and was not used. At Retina size it is
too small, and the platform text of `gfx_text_ex` varies by backend.

## Performance

`hud_draw` per frame, measured with `flow run tests/hud/hud_bench.flow` on this Mac (Apple silicon,
other agents were running builds at the same time). 300 frames per case after 60 warm-up frames, with
the telemetry changing every frame. Times are in milliseconds. Both sizes are a 1440 x 900 point
design, so 2880 x 1800 is scale 2 and has four times the pixels.

| Layout | 1440 x 900 median | mean | 95th percentile | 2880 x 1800 median | mean |
|---|---|---|---|---|---|
| Cockpit | 0.84 | 1.00 | 1.30 | 2.73 | 2.89 |
| Chase | 0.13 | 0.14 | 0.15 | 0.45 | 0.49 |
| Race | 0.57 | 0.61 | 0.84 | 1.78 | 1.92 |
| Telemetry | 0.68 | 0.69 | 0.94 | 1.86 | 2.19 |
| Debug | 0.16 | 0.18 | 0.25 | 0.52 | 0.55 |

With every widget switched on the cockpit costs 0.90 ms at the median and the race layout 0.65 ms.
The cockpit is the only layout that comes close to 1 ms at 1440 x 900. Its median is under 1 ms and
its mean is at the limit, because the machine was shared and the worst frames include a context
switch. The first frame of a size also fills the glyph cache.

Costs come from filling the large translucent cluster panel and the dial faces. Rectangles, circles
and rings fill rows as spans and evaluate the distance field only near edges. Glyphs are cached
bitmaps.

## Tests and commands

```
tools/run_hud_tests.sh                    # all tests in tests/hud
tools/run_hud_tests.sh draw text          # selected tests
flow run tests/hud/hud_bench.flow         # per frame cost of every layout
tools/run_hud_gallery.sh                  # every layout and widget to docs/media/hud
tools/run_hud_record.sh                   # the scripted drive: GIFs and stills of every layout
tools/run_hud_record.sh race              # one layout
python3 tools/hud_gen_font.py             # regenerate libraries/ui/src/hud/fontdata.flow
python3 tools/hud_png.py in.ppm out.png   # PPM to PNG
```

| Test | What it checks |
|---|---|
| `hud_test_draw` | coverage against analytic values, edges, clipping, blending, gradients |
| `hud_test_text` | glyph metrics, ink position, alignment, clipping, number formatting |
| `hud_test_gauge` | the hash of a rendered gauge image |
| `hud_test_behavior` | needle damping, redline flash, shift lights, delta colours, palette, night mode, opacity, fades, units, missing values, keys, every layout at three sizes |
| `hud_test_adapt` | the standalone adapter against a launch, a turn and a brake |
| `hud_test_adapt_hifi` | the research-grade adapter against the telemetry recorder columns |

The headless example is `examples/hud/hud_drive_record.flow`. It runs under `flow record`:

```
FLOW_GFX_RECORD_SCALE=1 flow record examples/hud/hud_drive_record.flow --frames 301 --skip 6 \
    --keys "1-3:18" --out build/hud_rec --gif docs/media/hud/cockpit.gif --fps 10 --width 720
```

`FLOW_GFX_RECORD_SCALE=2` gives a 2880 x 1800 framebuffer. `HUD_FF=n` fast-forwards n frames before the
first one is shown. `HUD_STILLS=prefix` with `HUD_STILL_FRAMES=a,b,c` writes PPM stills.

## Limits

- The cockpit layout is near the 1 ms budget at 1440 x 900 on a busy machine. A cache of the static
  dial faces would lower it, and was not done.
- The standalone model has no tire temperatures, wear, stability control, clutch pedal, lights or
  cabin values, so those widgets show dashes with it. The research-grade adapter provides the tire
  temperatures and the assist flags. Coolant, oil and intake temperature are not part of the vehicle
  state of either model.
- The adapter for the research-grade model is tested against the telemetry recorder columns. It was
  not run in a live drive window.
- The scripted drive uses the standalone model and its closed track. The scene behind the HUD is a
  simple road view from `hud.backdrop`. The world renderer is not used.
- Text covers ASCII only. The font is DejaVu, which is wide, so labels need room.
- The gauge hash was made on arm64 macOS and depends on the C library sine and cosine.
- Layouts are designed for a window at least 720 x 450 points. Below that the size is clamped at 0.6
  and widgets can overlap.
- Key codes are macOS codes.
- The performance clock is `clock_gettime_nsec_np`, which exists on macOS only.

## Compiler notes

Found while writing the module with `flow` 2.0.0.

- `for i in a to b` counts down when `a` is greater than `b`. A clipped loop with an empty range then
  ran backwards over the whole unclipped range and drew outside its area. Every loop in `libraries/ui/src/hud`
  uses `to b step 1`, which never runs backwards. `tests/hud/hud_test_draw.flow` has a case for shapes
  that lie outside the framebuffer.
- A program that crashes under `flow run` prints nothing after the banner. `--sanitize=asan,ub` shows
  the fault. It found an out-of-range write in the polygon rasteriser and a signed overflow in a hash.
- A function that returns a struct costs a call (see compiler-notes.md item 9), so the drawing loops
  use scalars and pointers.
- An `extern` declaration of a system function that has a different prototype in a header, such as
  `snprintf` with a fixed argument list, can conflict with another module that declares it. The
  number formatting writes digits itself.
