# Flow Drive UI

A heads-up display, telemetry panels, powertrain views and the drawing of the car itself, written in Flow.

**Status.** Version 0.1.1. The HUD is checked by image and layout tests, and its adapter for `vehicle.hifi` is checked field by field against the telemetry recorder. The car presentation tests need the drive app and are not shipped with this package.

## Install

The repository is `flooooooooooow/flow-drive-ui`. Add these lines to the `flow.toml` of your program:

```toml
[paths]
physics = "flow_packages/flow-physics/src/physics"
softbody = "flow_packages/flow-physics/src/softbody"
structure = "flow_packages/flow-physics/src/structure"
deform = "flow_packages/flow-physics/src/deform"
vehicle = "flow_packages/flow-vehicle-sim/src/vehicle"
engine = "flow_packages/flow-vehicle-sim/src/engine"
aero = "flow_packages/flow-vehicle-sim/src/aero"
electric = "flow_packages/flow-vehicle-sim/src/electric"
thermal = "flow_packages/flow-vehicle-sim/src/thermal"
friction = "flow_packages/flow-vehicle-sim/src/friction"
audio = "flow_packages/flow-vehicle-sim/src/audio"
herbie = "flow_packages/flow-vehicle-sim/third_party/herbie/src"
world = "flow_packages/flow-game-engine/src/world"
render = "flow_packages/flow-game-engine/src/render"
nature = "flow_packages/flow-game-engine/src/nature"
sky = "flow_packages/flow-game-engine/src/sky"
fx = "flow_packages/flow-game-engine/src/fx"
skid = "flow_packages/flow-game-engine/src/skid"
hud = "flow_packages/flow-drive-ui/src/hud"
viz = "flow_packages/flow-drive-ui/src/viz"
carvis = "flow_packages/flow-drive-ui/src/carvis"
assets = "flow_packages/flow-drive-ui/src/assets"

[dependencies]
flow-physics = { git = "https://github.com/flooooooooooow/flow-physics", tag = "v0.1.1" }
flow-vehicle-sim = { git = "https://github.com/flooooooooooow/flow-vehicle-sim", tag = "v0.1.1" }
flow-game-engine = { git = "https://github.com/flooooooooooow/flow-game-engine", tag = "v0.1.1" }
flow-drive-ui = { git = "https://github.com/flooooooooooow/flow-drive-ui", tag = "v0.1.1" }
```

Then run `flow pkg install`.

## Use

`examples/hud/hello_hud.flow`:

```flow
# The HUD telemetry of a saloon after one second at 60 percent throttle, filled by the adapter from the
# vehicle model. A HUD layout draws from this struct.
#   flow run examples/hud/hello_hud.flow

import vehicle.hifi { HvParams, HvState, HvInput, HvResult, hvStep }
import vehicle.hifipreset { hpSaloon, hpAtSpeed }
import vehicle.drivetrain { dtrCombustionSaloon }
import vehicle.roadsurface { RoadSurface, rsfFlat }
import vehicle.metrics.rig { rgInput }
import hud.telemetry { HudTelemetry, hudTelemetryNew }
import hud.adapt_hifi { hud_fill_from_hifi }

function main() -> i32 {
    let p: HvParams = hpSaloon(dtrCombustionSaloon(), false)
    let road: RoadSurface = rsfFlat()
    let mut s: HvState = hpAtSpeed(p, 0.0, 0.0, 0.0, 20.0, 3, 20.0)
    let mut u: HvInput = rgInput()
    u.throttle = 0.6
    let t: ptr<HudTelemetry> = hudTelemetryNew()
    for i in 0 to 500 {
        let r: HvResult = hvStep(s, p, u, road, 0.002)
        s = r.state
        if i == 499 {
            hud_fill_from_hifi(t, s, r.diag, u, p, 0.0)
        }
    }
    println("speed", t.speed_ms * 3.6, "km/h  rpm", t.rpm, " gear", t.gear)
    return 0
}
```

```
speed 76.702722 km/h  rpm 3965.950163  gear 3.000000
```

## Modules

| Root | Owns | Modules | Lines |
|---|---|---|---|
| `hud` | The telemetry struct, adapters from the vehicle models, dials, meters, layouts, themes, text with an embedded font, a frame-time profiler panel | 25 | 6345 |
| `viz` | Animated views of the engine cycle, the gearbox and the tire contact | 9 | 3371 |
| `carvis` | Car meshes: loading, subdivision, baked ambient occlusion, paint, wheels, suspension, shadows, a stage for stills | 19 | 5895 |
| `assets` | Drawing a car from asset files, and a debug overlay of hardpoints and tire forces | 2 | 448 |

## Depends on

| Package | Why |
|---|---|
| `flow-vehicle-sim` | The HUD and the views read vehicle, engine, electric and thermal state |
| `flow-game-engine` | Drawing goes through `render.raster`, and the HUD reads world conditions |
| `flow-physics` | `carvis.deform_skin` skins the car body to the deformable shell |

## Test

```sh
tools/run_hud_tests.sh        # HUD: 9 programs
tools/run_viz_tests.sh        # powertrain views: 7 programs
tools/run_hud_gallery.sh      # stills of every layout
```

16 test programs. 14 pass. Two fail in this package and in the stack: `viz_test_layout` (the panel and the gearbox overlap HUD widgets) and `viz_test_render` (the frame differs from the reference hash). Both date from a HUD layout change and are open.

## Limits

- The cockpit layout is near its 1 ms budget at 1440 x 900 on a busy machine.
- The standalone vehicle model gives the HUD no tire temperatures, wear, stability control or lights. Those channels are filled only from `vehicle.hifi`.
- Gears in the gearbox view are discs seen at an angle. Tooth contact is drawn and is not computed.
- The gearbox view shows a constant efficiency because the model has one.
- The car presentation tests (`tests/carvis`) import the drive app and stay in the stack repository.
- The car pass runs on the GPU when the world renderer has its Metal backend, the car shader (`native/metal/car.metal`) is found at `build/metal/car.metal` and the frame's sky and shade triangles are on the GPU. Otherwise it runs on the CPU. `tools/build_metal.sh` of `flow-game-engine` puts the copy there.

## Documents

- [HUD](docs/hud.md): layouts, channels, budgets and tests.
- [Powertrain views](docs/powertrain-viz.md): the engine, gearbox and friction panels.
- [Car visuals](docs/car-visuals.md): meshes, paint, ambient occlusion and stills.
- [The real car](docs/real-car.md): where the car assets come from and what was changed.

## Licence

MIT. See `LICENSE`. The embedded font has its own licence in `src/hud/FONT_LICENSE.txt`. Car models: Car Concept by Eric Chadwick, Darmstadt Graphics Group GmbH (CC BY 4.0), and Audi meshes from Project Chrono (BSD 3-Clause). Sources and changes are in `THIRD_PARTY_NOTICES.md`.
