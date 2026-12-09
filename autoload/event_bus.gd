extends Node
## Глобальная шина событий. Только сигналы о значимых игровых событиях, без логики.
## Источник события не знает о подписчиках: интерфейс, звук и миссия слушают шину независимо.
## Внутри одного самолёта компоненты общаются локальными сигналами, а не через шину.

@warning_ignore_start("unused_signal")

# --- Бой ---
signal aircraft_destroyed(aircraft: Node3D, killer: Node3D)
signal weapon_fired(shooter: Node3D, weapon_id: StringName)
signal projectile_launched(projectile: Node3D, target: Node3D)
signal lock_acquired(owner: Node3D, target: Node3D)
signal lock_lost(owner: Node3D)

# --- Предупреждения кабины (level — Palette.Alert) ---
signal warning_raised(warning_id: StringName, level: int)
signal warning_cleared(warning_id: StringName)

# --- Миссия ---
signal mission_started(mission_id: StringName)
signal objective_updated(objective_id: StringName, state: int)
signal mission_ended(success: bool)

@warning_ignore_restore("unused_signal")
