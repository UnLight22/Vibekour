# Wall Climb + Wall Rebound

## Files
- MODIFIED `player.gd`: your newer controller (with `horizontal_fov`, FOV impulse, no jump during slide) plus both mechanics.
- ADDED `wall_notifications.gd`: the two notifications. Your HUD script was not provided, so it is not modified.
- ADDED `tests/`: headless test project. Do NOT copy it into your game.

## Installation
1. Commit or back up your project.
2. Replace the contents of your current player script with `player.gd` (keep your file name). Values overridden in the Inspector are kept.
3. Copy `wall_notifications.gd` into the project. In your main scene add a `CanvasLayer` node and attach that script.
4. Walls must be on a layer included in `wall_mask` (default layer 1) and in the player's collision mask.
5. If your HUD uses `match` on `get_movement_mode()`, add `&"WALL_CLIMB"` and `&"WALL_REBOUND"`.

To run the tests: copy `player.gd` and `wall_notifications.gd` into `tests/`, then run `godot --path tests --fixed-fps 60` (needs a window, because mouse capture does not work with `--headless`).

## Input Map
No new actions.

## Controls
- Climb: in the air, hold forward into a wall with at least 6 m/s toward it. S or crouch lets go. A/D steer.
- Rebound: press jump while climbing, or in the air next to a wall. WASD (or the camera, with no keys held) bends the direction.

## How it works
Climb: after `move_and_slide()`, a near-vertical collision plus enough speed into the wall enters `WALL_CLIMB`.
Upward speed = 5.5 + (speed - 6) * 0.6 (plus 20% of the jump's upward speed, capped at 11), then drops by about 13.7 m/s^2.
Contact is kept with one or two short rays. It ends when upward speed reaches 1.5, the wall ends, or you let go.

Rebound: push = 6 + 0.35 * speed (max 14) along the wall normal, plus 80% of the speed along the wall,
rotated 35% toward your aim, blended in over 0.08 s. It is an `AIRBORNE` window (0.22 s), not a separate state.
The speed from just before hitting a wall is remembered for 0.25 s, so a late press still counts.

Anti-spam: 0.25 s cooldown, no reuse of the same wall until you land or move 6 m along it, and each chained rebound gives 15% less height.

## Changes to existing code (and why)
- `State`: `WALL_CLIMB` appended, so old values are unchanged.
- `_physics_process`: rebound check before jump (one press cannot do both), climb branch, climb gravity, wall detection after the move.
- `_try_jump`: ignored while climbing. `_try_start_dash`: cancels the rebound blend.
- `_update_state`, `_update_timers`: keep the climb state; reset wall memory on landing.
- `_move_air`: rebound blend and short steering lock. `_move_ground`: clears the blend.
- `add_impulse`, `begin/end_external_movement`: cancel climb/rebound so future hooks are not overridden.
- `get_movement_mode`: two new names. `_update_fov`: uses full speed on walls. `_process`: slight camera tilt.

## New exported parameters
| Group | Name | Default |
|---|---|---|
| Ściany (wspólne) | `wall_mask` | 1 |
| Ściany (wspólne) | `wall_max_normal_y` | 0.2 |
| Ściany (wspólne) | `wall_contact_tolerance` | 0.45 |
| Ściany (wspólne) | `wall_reuse_distance` | 6.0 |
| Ściany (wspólne) | `wall_camera_tilt_degrees` | 2.5 |
| Wall Climb | `wall_climb_enabled` | true |
| Wall Climb | `climb_min_entry_speed` | 6.0 |
| Wall Climb | `climb_min_facing` | 0.6 |
| Wall Climb | `climb_initial_up_speed` | 5.5 |
| Wall Climb | `climb_speed_scaling` | 0.6 |
| Wall Climb | `climb_max_speed` | 11.0 |
| Wall Climb | `climb_vertical_carry` | 0.2 |
| Wall Climb | `climb_deceleration` | 6.0 |
| Wall Climb | `climb_gravity_multiplier` | 0.35 |
| Wall Climb | `climb_steer_speed` | 3.0 |
| Wall Climb | `climb_steer_strength` | 10.0 |
| Wall Climb | `climb_min_up_speed` | 1.5 |
| Wall Climb | `climb_fall_push` | 2.0 |
| Wall Climb | `climb_ledge_forward_speed` | 4.0 |
| Wall Rebound | `wall_rebound_enabled` | true |
| Wall Rebound | `rebound_min_speed` | 6.0 |
| Wall Rebound | `rebound_base_strength` | 6.0 |
| Wall Rebound | `rebound_speed_scaling` | 0.35 |
| Wall Rebound | `rebound_max_strength` | 14.0 |
| Wall Rebound | `rebound_momentum_retention` | 0.8 |
| Wall Rebound | `rebound_direction_influence` | 0.35 |
| Wall Rebound | `rebound_up_speed` | 7.5 |
| Wall Rebound | `rebound_chain_up_multiplier` | 0.85 |
| Wall Rebound | `rebound_max_speed` | 22.0 |
| Wall Rebound | `rebound_cooldown` | 0.25 |
| Wall Rebound | `rebound_blend_time` | 0.08 |
| Wall Rebound | `rebound_state_time` | 0.22 |
| Wall Rebound | `rebound_impact_memory` | 0.25 |

## Test results (Godot 4.4.1, scenes built in code, scripted input)
| Test | Result |
|---|---|
| Scripts parse, player loads | pass |
| Walk / sprint / jump | 5.5 m/s / 9.0 m/s / pass |
| Slide blocks jump; edge boost | pass |
| Climb at 4 m/s; walking into a wall; low obstacle | no climb (correct) |
| Climb height at 6.5 / 9 / 13 / 18 m/s | 1.06 / 1.82 / 3.37 / 4.37 m |
| Sprint-jump into climb, then rebound | pass |
| Climb over a 3 m ledge; A/D steering | pass |
| Rebound at 0, 30, 55, -55 degrees | pass |
| Rebound speed from 8 vs 18 m/s | 9.1 vs 13.5 m/s |
| Rebound below minimum speed; same-wall spam | blocked (correct) |
| Chain between walls 5 m apart | 7 rebounds, then landed |
| Climb top at 30 / 60 / 144 physics Hz | 3.93 / 3.93 / 3.95 m |
| Notification script | pass |

## Not tested
Your real scenes, city and HUD; feel with a real mouse and keyboard; air dash and air dash into a wall; `add_impulse` and external movement during a climb; speed lines (no such script was provided).
