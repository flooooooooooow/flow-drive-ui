# Real car: the Chrono Audi

The simulation has an open-source car with real 3D assets and real published parameters. The car is the
`audi` vehicle of Project Chrono (`data/vehicle/audi`, BSD-3-Clause). Its data parameterises the
research-grade vehicle model (`vehicle.hifi`) and its meshes draw the car.

![Technical diagram](media/chrono_audi_diagram.png)

![Turntable](media/car_turntable.gif)

![Driving](media/car_drive.gif)

## Choice

Chrono ships complete, documented vehicle models: JSON files for hardpoints, masses, inertia, springs,
dampers, steering, brakes, driveline, engine map and tires, and OBJ meshes. The candidates were the
`sedan`, `audi`, `bmw`, `gclass` and `Nissan_Patrol` folders.

| Candidate | Finding |
|---|---|
| `audi` | Double wishbone at both axles, a PAC2002 tire file, an engine map and a six speed gearbox. Both hubs sit at the same height. The body mesh is a four door fastback with an interior, 22 962 vertices. Chosen. |
| `sedan` | Same layout and a similar mesh. The front hub sits at z = 0.25 and the rear hub at z = 0.125 in the chassis frame with the same tire, so no level ride height exists in the data. Not used. |
| `bmw` | 42 MB of meshes, over the 25 MB budget for this change. Not examined further. |
| `gclass`, `Nissan_Patrol` | 14 MB each. Not examined further. |

Quaternius and Kenney packs were not used. They carry no hardpoints, masses or tire data, so they cannot
parameterise the dynamics.

## Provenance

| Item | Value |
|---|---|
| Source | https://github.com/projectchrono/chrono, `data/vehicle/audi` |
| Commit | `f54cc661a47053011a4aacdc37a94fa1656a4316` |
| Files added upstream | commit `c185edf30`, Asher Elmquist, 2021-05-03 |
| Licence | BSD-3-Clause, copyright 2016 Project Chrono Development Team. GitHub reports the root `LICENSE` blob `a9dd341e46bccf8283488b3769fb150dfa7d130d` as BSD-3-Clause. |
| Copies | `assets/vehicles/chrono_audi/`, byte identical to upstream, checked against the git blob hashes in `upstream-blob-shas.txt` |
| Hashes | SHA-256 of every file in `assets/vehicles/chrono_audi/SOURCE.md` |
| Notices | `THIRD_PARTY_NOTICES.md` |

The data folder has no licence file of its own and no README. It does not say who modelled the meshes and
textures. The files are redistributed under the licence of the repository that holds them. A reader who
needs a stronger statement should ask the Chrono authors.

Derived files in `assets/vehicles/chrono_audi/derived/` are modified versions: baked vertex colours,
level of detail meshes, `params.json` and `linkage.json`. The base colour of the paint is replaced by a
brighter red (see Limits).

## Coordinate frames

Chrono: x forward, y left, z up, origin at the chassis reference point. Flow chassis frame: x forward,
y up, z right, origin at the sprung centre of mass. A Chrono point (x, y, z) with the centre of mass at
(cx, cy, cz) maps to (x - cx, z - cz, -(y - cy)). This is a proper rotation, so mesh winding is kept.
The left corner has z < 0.

## Parameter conversion

`tools/chrono_to_flow.py` reads the JSON files and writes `assets/vehicles/chrono_audi/derived/params.json`
and the Flow module `libraries/vehicle-sim/src/vehicle/params/chronoaudi.flow`. The module calls the builders in
`libraries/vehicle-sim/src/vehicle/params/chronocar.flow`. The generated file is checked in. `tests/assets/check_published.py`
fails if it is out of date.

| Flow parameter | Chrono source | Mapping |
|---|---|---|
| Sprung mass 1557.175 kg | chassis 1550 kg, steering link 1.889 kg, half of each control arm | arms split half to the chassis and half to the upright |
| Unsprung mass 26.32 kg per corner | wheel 11.0, tire 11.5, spindle 1.103, upright 1.397, half of the two arms | point mass at the wheel centre |
| Total mass 1662.461 kg | sum of all listed parts | exact |
| Inertia 222.8, 1053.5, 944.1 kg m2 | chassis moments about x, y, z in Chrono axes | roll, yaw, pitch in Flow axes |
| Hardpoints | upper and lower arm chassis and upright points, tie rod points, spindle centre | suspension location plus the local point, then the frame change |
| Spring 500 000 N/m, free length 0.51 m | spring block | same points as the Chrono spring, so the Flow motion ratio follows from the geometry |
| Damper 10 000 N s/m | shock block | linear: the four bilinear slopes are equal |
| Anti-roll bar | none in the data | stiffness 0 |
| Brake 900 N m per wheel | `BrakeSimple` maximum torque | pad area from T = 2 mu p A r at maximum pressure, equal on both axles |
| Gear ratios 3.401 to 0.660, final drive 5.0 | `AutomaticTransmissionSimpleMap` and the conical gear ratio 0.2 | Chrono gives output over input, Flow wants the reduction, so both are inverted |
| Driven axle: front | `Suspension Indexes: [0]` | `frontShare` 1 |
| Engine map | full and closed throttle curves, net torque | Herbie map on the union of rpm points, linear in throttle, friction terms zero so net torque is the published curve |
| Shift points | upshift 3500 rpm for gears 1 to 5 | one upshift speed for all gears, 3500 rpm |
| Rack travel 0.0812 m | pinion radius 0.3 m times 15.5 deg | `rackLimit`. Rack ratio is `rackLimit` divided by 1.4 turns of the steering wheel, an assumption |
| Tire | PAC2002 `.tir` file | see below |

### Tire

The `.tir` file is PAC2002 (MF 5.2). The Flow tire is MF 6.2. The pure slip coefficients carry over by
name. Three changes are made, and the converter prints the fields that the file does not give.

- Cornering stiffness: PAC2002 is the 6.2 form with PKY4 = 2 and PKY5 = 0.
- Camber: PAC2002 gives the camber force through SHy = PHY3 g and SVyg. MF 6.2 gives it through
  Kyg0 = Fz (PKY6 + PKY7 dfz). At nominal load PKY6 = Ky0 PHY3 / Fz0 + PVY3 and PKY7 = PVY4, which
  gives -0.880 and -0.696. The load dependence of Ky is ignored.
- Pressure: PAC2002 has no pressure terms, so they are zero.

The file has no combined slip, overturning moment or rolling resistance coefficients. These keep the
values of the saloon tire (`mfPassenger205`): RBX1 to RBY4, RCX1, RCY1, REX1, REY1, RHX1, RHY1, RVY1 to
RVY6, QSX1 to QSY8, QBZ10, QDZ10, QDZ11, SSZ1 to SSZ4, PDX3, PEY5. The carcass stiffness (`cfx`, `cfy`),
the thermal nodes and the slip limit also keep the saloon values. The vertical model is linear
(`qfz2` = 0, stiffness 280 835 N/m, damping 2000 N s/m), as the file states.

Conversion test: `tests/assets/test_asset_tire.flow` evaluates the Flow tire against the PAC2002
equations applied directly to the `.tir` coefficients (`tools/gen_tire_reference.py`), 210 points over
five loads, three cambers and the slip range.

| Quantity | Largest error | Peak force | Relative |
|---|---|---|---|
| Fx0 over kappa, all cambers | 0.000 N | 7958 N | 0 |
| Fy0 over alpha, zero camber | 8.6 N | 7692 N | 0.11 % |
| Fy0 over alpha, camber 0.05 and 0.1 rad | 329.5 N | 7692 N | 4.3 % |

The camber error is the limit of the 6.2 reformulation at 3 to 6 degrees of camber at large slip angle.
At 0.05 rad the car never reaches those values on a level road.

## Validation

`tools/run_asset_tests.sh` runs every check. Published values are typed into the tests from the JSON files
and `check_published.py` confirms that the typed values still equal the files.

| Quantity | Published or derived | Converted | Error |
|---|---|---|---|
| Total mass | 1662.461 kg (sum of parts) | 1662.461 kg | below 1e-9 |
| Unsprung mass per corner | 26.3215 kg | 26.3215 kg | below 1e-9 |
| Wheelbase | 2.9215 m (1.4412 + 1.4803) | 2.9215 m | below 1e-12 |
| Wheelbase declared in `audi_Vehicle.json` | 2.776 m | 2.9215 m | the declared value is 4.98 % short and does not match the axle locations in the same file |
| Track | 1.5958 m (2 x 0.7979) | 1.5958 m | below 1e-12 |
| Inertia roll, yaw, pitch | 222.8, 1053.5, 944.1 | same | exact |
| Spring, free length, damper | 500 000, 0.51, 10 000 | same | exact |
| Brake torque both axles | 900 N m | 900.000 N m | below 1e-6 |
| Engine torque at 1000, 2000, 4000, 6500 rpm | 172.8, 250, 245.6, 145.4 N m | same | below 1e-9 |
| Closed throttle at 3000.01 and 6000.01 rpm | -68, -95 N m | same | below 1e-6 |
| Half throttle at 4500 rpm | 76.15005 N m | 76.15005 | below 1e-6 |
| Final drive, gears 1 and 6 | 5.0, 3.401, 0.660 | same | below 1e-12 |
| Static front share of weight | 50.627 % (point masses about the axles) | 50.646 % after 4 s of settling | 0.019 points |
| Static total load | 16 303.2 N | 16 304.4 N | 0.007 % |
| Axle loads | | 8257 N front, 8047 N rear | |
| Design camber, toe | 0, 0 | 0, 0 | below 1e-9 |

The static loads come from the full vehicle step with the brake on and the springs, tires and linkage in
the loop. At rest the front and rear corner travel is 30.8 mm and 30.0 mm and the centre of mass sits at
0.719 m, 30 mm below the design pose.

### Linkage kinematics at the design pose

Reported by `examples/assets/kin_report.flow`, left corner. The front and rear linkages are the same file.

| Quantity | Front | Rear |
|---|---|---|
| Camber, toe | 0.00, 0.00 deg | 0.00, 0.00 deg |
| Caster | 5.38 deg | 5.38 deg |
| Kingpin inclination | 10.01 deg | 10.01 deg |
| Scrub radius | 5.1 mm | 5.0 mm |
| Mechanical trail | 12.2 mm | 12.2 mm |
| Roll centre height | 162 mm | 162 mm |
| Roll centre migration | -2.23 m/m | -2.23 m/m |
| Motion ratio | 0.519 | 0.519 |
| Camber gain | -19.3 deg/m | -19.3 deg/m |
| Bump steer | -35.9 deg/m | -35.9 deg/m |
| Steer ratio | 421 deg/m of rack | fixed |
| Anti-dive, anti-squat | 5.8 %, -11.7 % | 5.8 %, 0 |

Caster, kingpin inclination, roll centre height, motion ratio and camber gain lie in the ranges of road
cars. Two values do not:

- Bump steer of -36 deg/m is 3.6 degrees per 100 mm of wheel travel. The tie rod of the published linkage
  is horizontal at hub height and is not matched to the arms. A tuned road car stays under about 2 deg/m.
- Full rack travel of 0.0812 m at 421 deg/m gives 34 degrees at the wheel, against the 25 degrees
  in `Maximum Steering Angle`.

### Dynamic properties that follow from the data

| Quantity | Value | Comment |
|---|---|---|
| Wheel rate | 134 869 N/m | 500 000 N/m times the squared motion ratio |
| Ride frequency, front | 2.94 Hz | on the sprung corner mass. Road cars sit near 1.2 Hz. The Chrono spring is stiff |
| Centre of mass height | 0.749 m | published as z = 0.55 plus the ground offset. High for a four door car |
| Roll inertia | 222.8 kg m2 | radius of gyration 0.38 m. Low for a car of this width |

These are the published numbers. They make the car stiff in heave and quick in roll. Tuning them would
make a different car.

## Mesh loader

`libraries/physics/src/physics/meshio.flow` loads Wavefront OBJ into arrays that `render3d` can draw: `v` with optional
`r g b`, `vn`, `f` in all four corner forms with any polygon size, negative indices, `o` and `g` groups,
`usemtl` and `mtllib` with the `Kd` colour. Textures are not read. A model carries colour as vertex colours
or material `Kd`. Glossiness, normal maps and opacity maps are ignored.

`render3d` holds one mesh of at most 16 384 vertices and 24 576 triangles per draw call. The loader cuts a
model into parts under a vertex cap, with local vertex numbering per part, and `objDraw` draws them one
after another. glTF is not needed, because the chosen asset is OBJ.

`tools/bake_audi_mesh.py` prepares the meshes. The renderer has no textures, so the base colour textures
are sampled at every mesh corner and stored as vertex colours. Opacity below 0.6 on the body marks glass,
which is drawn dark. The tail lamp area is coloured by position because the textures carry no lamp colour.

| Mesh | Vertices | Triangles | Parts |
|---|---|---|---|
| Body detail 0 | 38 999 | 41 868 | 3 |
| Body detail 1 | 3 995 | 8 233 | 1 |
| Body detail 2 | 683 | 1 522 | 1 |
| Wheel detail 0 | 4 295 | 5 704 | 1 |
| Wheel detail 1 | 937 | 2 105 | 1 |
| Wheel detail 2 | 264 | 576 | 1 |

Details 1 and 2 come from vertex clustering on a grid of 0.07 m and 0.22 m (wheel 0.03 m and 0.07 m). The
detail 0 file has 442 more vertices than the bake tool reports, because corners on the cut between two
parts appear in both.

Load time for the three body levels and three wheel levels, 5.2 MB of text: 19.5 ms on this machine.

## Car renderer

`libraries/ui/src/assets/carrender.flow` draws the car.

- The body pitches and rolls with the vehicle orientation.
- Each wheel is its own mesh at the solved hub. It takes the rotation of the solved upright, which
  includes steer and camber, and rolls about its axle by the spin angle. The right wheel is the same mesh
  turned half a turn.
- Suspension links are rods between the hardpoints, with the upright and tie rod outer points taken from
  the linkage solution and the spring bottom from the spring point of the solved pose.
- Brake discs are rings behind the rim. Their colour follows the disc temperature of the vehicle state,
  grey below 300 C, dull red at 450 C, orange near 650 C and yellow white above 800 C.
- Lamps are sprites. The tail lamps brighten with the brake and the headlamps and reverse lamps switch on.
- Level of detail: detail 0 below 7 m, detail 1 below 22 m, detail 2 beyond, or fixed by the caller.

### Interface for callers

```
import assets.carrender { CarModel, CarView, CarLights, CarPose, CarStats, crLoad, crDraw, crDrawPose, crPoseFromHifi, crWithBrakeTemp }

let model: CarModel = crLoad("assets/vehicles/chrono_audi/derived")
let view: CarView = CarView { viewProj: vpPtr, eye: eyeVec3d, toLight: v3(0.4, 0.8, 0.3) }
let lights: CarLights = CarLights { head: true, brake: braking, reverse: false }
let stats: CarStats = crDraw(model, params, state, view, lights, -1)
```

`params` is an `HvParams` and `state` an `HvState` of `vehicle.hifi`. `crDraw` reads the body position and
orientation, the solved pose of each corner (wheel centre, upright rotation, steer), the wheel spin
angle, the suspension travel through the solved linkage and the disc temperature. It submits triangles to
`render3d` and leaves clearing, the ground and presentation to the caller. A state that is not an
`HvState` can fill a `CarPose` and call `crDrawPose`. `vp` is the 4 x 4 view-projection matrix as a
`ptr<f32>` in the row-major form of `render3d`. Parameters for the car come from
`vehicle.params.chronoaudi.caHifi()`, with `caAtRest` and `caAtSpeed` for initial states.

The world frame is +Y up and the body frame +X forward, +Y up, +Z right, as in `docs/vehicle/chassis.md`.
Wheel spin is positive for forward rolling.

### Debug overlay

`libraries/ui/src/assets/cardebug.flow` exports `cdDraw(params, state, diag, viewProj, forceScale)`. It draws linkage
lines, hardpoints, the centre of mass and the tire force arrows (fz green, fx red, fy blue) in 3D.
`render3d` tests lines against the depth buffer, so the overlay is hidden by the body. The example draws the
car with detail 3, which leaves the body out. `examples/assets/car_debug.flow` shows it in a braking left
turn. Nothing in the live drive example calls it.

![Debug overlay](media/car_debug.png)

## Performance

`examples/assets/car_perf.flow`, headless, this machine with a load average of 8 to 60 from other jobs.
Times are the mean of 20 frames of one car plus a gradient clear. The car is 6 m from the camera unless noted.

| Detail | Triangles | 320 x 240 | 640 x 480 | Pixels shaded at 640 x 480 |
|---|---|---|---|---|
| 0 | 64 908 | 8.97 ms | 14.28 ms | 141 629 |
| 1 | 16 877 | 2.61 ms | 5.72 ms | 133 583 |
| 2 | 4 050 | 1.23 ms | 3.14 ms | 123 593 |
| 1 at 25 m | 16 877 | | 1.74 ms | 6 918 |
| 2 at 60 m | 4 050 | | 0.42 ms | 1 147 |

`render3d` allocates at most 640 x 480 (`R3D_MAX_W`, `R3D_MAX_H`), so 1440 x 900 cannot be measured. From
the slope between the two sizes the estimate at 1440 x 900 is about 37 ms at detail 0, 19 ms at detail 1
and 11 ms at detail 2 for a car that fills the same share of the picture. This is an extrapolation.
Triangle counts include the four wheels and the suspension links.

## Limits

- No textures. Colour is baked at the vertices, so fine detail such as the grille mesh, badge and lamp
  interiors is lost. The mesh is 22 962 positions, so large features read well.
- The base colour of the paint in the texture is almost black red. It relies on metallic reflection that
  `render3d` lacks, so the baked paint colour is set to (0.52, 0.04, 0.05).
- The mesh includes an interior. It is visible through the glass only as dark glass.
- The Chrono data is a generic model. Its springs, inertia and centre of mass height are as published
  and differ from a real production car. The data does not name a make or model year.
- The tire file lacks combined slip, overturning and rolling resistance coefficients, so those come from
  another tire (listed above).
- The differential locking limit of the Chrono driveline is not mapped. The Flow differential is open.
- The car is front driven and spins its wheels in first gear at full throttle (the engine delivers about
  12 kN at the wheels and the front axle carries about 8 kN of traction). `examples/assets/car_drive.flow` turns
  traction control on and starts the car at 70 km/h.
- The Flow vehicle model keeps its own limits (`docs/vehicle/chassis.md`). Link masses, bushings and
  rollover are not modelled.
- Brake discs and linkage rods are simple shapes, since Chrono has no meshes for them.
- Bump stops are the Flow preset values. Chrono does not state any.

## Reproduce

```
tools/run_asset_tests.sh                                   # all checks, about 1 minute
python3 -I tools/chrono_to_flow.py                         # regenerate parameters
python3 -I tools/gen_tire_reference.py                     # regenerate the tire reference
python3 -I tools/bake_audi_mesh.py                         # regenerate the baked meshes
python3 -I tools/draw_car_diagram.py                       # regenerate the diagram
flow run examples/assets/kin_report.flow                   # linkage table
flow run examples/assets/car_perf.flow                     # performance
flow record examples/assets/car_turntable.flow --frames 48 --stride 1 --fps 16 --gif docs/media/car_turntable.gif
flow record examples/assets/car_drive.flow --frames 130 --stride 1 --fps 20 --gif docs/media/car_drive.gif
flow record examples/assets/car_debug.flow --frames 30 --stride 1 --fps 15 --gif docs/media/car_debug.gif
```

The Python tools need `numpy`, `Pillow` and `matplotlib`. The records run headless and open no window.
