# Fusion post processors for Snapmaker CNC

| File | Use |
| --- | --- |
| `snapmaker.cps` | 3-axis milling on Snapmaker Original, Snapmaker 2.0 and Artisan |
| `snapmaker-baxis.cps` | 4-axis milling with the rotary module on Snapmaker 2.0 (A250, A350) and Artisan |
| `*.tools` | Tool libraries |

**Always check the generated G-code, and run a new program in the air first.**

## Installation

1. Copy the `.cps` file to your personal posts folder. On Windows this is `%APPDATA%\Autodesk\Fusion 360 CAM\Posts`.
2. In Fusion, open the Manufacture workspace and create an NC program with the post "Snapmaker CNC (Original, 2.0, Artisan)" or "Snapmaker CNC with rotary module (2.0, Artisan)".
3. Select your machine and CNC module in the post properties.

The posts need post engine revision 45702 or newer. Every current version of Fusion has it.

## CNC modules

`M3 P` sets the spindle speed in percent, so the same value means a different speed on each module.

| Module | Speed range | `M3 P100` | 12000 RPM |
| --- | --- | --- | --- |
| 200W (Artisan, 2.0) | 8000 to 18000 RPM | 18000 RPM | `M3 P67` |
| 50W (2.0) | 6000 to 12000 RPM | 12000 RPM | `M3 P100` |
| Original | fixed | full speed | not adjustable |

A speed outside the range is limited, with a warning in the log and a comment in the file. The Original always gets `M3 P100`.

The posts do not use `M3 S`. The 200W module reads it as RPM, but the 50W module does not support RPM.

## Properties

| Property | Default | Meaning |
| --- | --- | --- |
| Machine and CNC module | Artisan, 200W | Speed range and names in the job header |
| Park position | Default | 2.0 and Artisan: Z to the top, X0, workpiece to the front. Original: X0 Y0 at the retract height |
| Rapid feedrate | 3000 mm/min | Feedrate of every `G0` move |
| Write job header | on | Frame, time estimate and preview in the format of Snapmaker Luban |
| Write preview image | on | Preview image in the job header |

Moving Z to the top and the workpiece to the front relies on the software endstops of the firmware. This was checked in the source code of the Snapmaker 2.0 and Artisan firmware, but not for the Original.

## One program, one tool, one zero point

The machines cannot change tools or work offsets within a program. The post stops with an error if a program contains:

- different tools or a forced tool change
- different work offsets, or setups with different origins
- an operation without a spindle speed, or a tool that turns counterclockwise
- a Manual NC "Stop", because the firmware ignores `M0`

Post process each tool and each setup separately.

## Rotary module

**The origin must be on the rotation axis, with Y along the axis.** The firmware does not know where the axis is (no `G43.4` or `G68.2`), so all positions are calculated from the origin. In Fusion, place the origin in the center of the stock, not on its surface. On the machine, set the origin to the same point.

The A150 is not listed because the rotary module does not work with it.

`snapmaker-baxis.cps` has these additional properties:

| Property | Default | Meaning |
| --- | --- | --- |
| Rotation clearance | 10 mm | Distance between the tool and the outermost edge of the stock while the workpiece turns between operations |
| Reverse rotation | off | Turns B the other way. With "off", B90 turns the side facing X+ to the top, as in Luban |
| Check origin | on | Rejects programs with an origin on the surface or outside of the stock |

The rotation clearance only knows the stock. Check the distance to the chuck, the tailstock and your clamps yourself.

At the end, B turns back to 0 after Z is raised. After several turns this can take a while.

## Changes compared to v20180725

The following applies to `snapmaker.cps`.

### Fixed

- The spindle speed of the tool is used. Before, every program ran at `M3 P100`.
- The speed changes between operations and is restored after drilling cycles that stop the spindle.
- Dwell times are written in seconds (`G4 S`). Before, `G4 P` made the firmware wait milliseconds.
- Every `G0` sets its feedrate. Before, the firmware used the `G0` feedrate of an earlier job.
- Line breaks in comments no longer turn into G-code.
- Manual NC "Pass through" is written to the file.

### Safer moves

- Z and X/Y never move at the same time on the way to an operation. Z is raised first and lowered last.
- The spindle starts above the start point, not at the beginning of the program.
- At the end, Z is raised first, then the spindle stops, then the machine parks.
- Programs that the machine cannot run are rejected, see above.

### Added

- Selection of machine and CNC module
- Selection of the park position
- Job header with frame, time estimate and preview image

The frame describes the center of the tool, so the cutter reaches beyond it by its radius. The time estimate ignores acceleration. Moves from "Pass through" are not part of either.

## Changes in `snapmaker-baxis.cps`

The old file was a generic Fanuc post. The new one is based on `snapmaker.cps`, so everything above applies to it as well. In addition:

- Z is raised before the workpiece turns between operations and at the end. Before, B turned at the height where the last operation ended.
- Drilling works. Before, holes were written as `G81` to `G89`, which the firmware does not know.
- The tool moves along the workpiece at the programmed feedrate. The firmware counts degrees like millimeters. Before, a pure rotation at a radius of 25 mm ran at only 44% of the programmed feedrate.
- The spindle speed is written as `M3 P`. Before, it was `M03 S`, which the 50W module does not support.
- Arcs are written as short lines with a tolerance of 0.002 mm. Before, the tolerance was 0.2 mm.
- Programs with an origin that cannot be on the rotation axis are rejected.
- Settings that had no use on a Snapmaker are gone, such as subprograms, coolant, tool preload and inverse time feed.

B turns at 45 degrees per second at most. Close to the axis the tool can therefore be slower than programmed.
