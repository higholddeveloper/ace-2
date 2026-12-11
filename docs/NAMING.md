# Игровые названия в коде

Единый словарь имён. Новый код использует эти слова; реалистичных терминов в именах, комментариях и текстах нет (`CLAUDE.md`, раздел 6).

| Что это в игре | Имя в коде | Где |
|---|---|---|
| Снаряд игрока и AI-пилота | `Projectile`, `projectile.gd/.tscn`, сигнал `projectile_launched` | `entities/weapons/` |
| Снаряд ближнего действия | `chase_dart` (`data/weapons/chase_dart.tres`) | `data/weapons/` |
| Параметры слежения снаряда | `SteeringParams`, поле `steering` у `WeaponDefinition` | `data/definitions/steering_params.gd` |
| Доворот снаряда на цель | `CurveSteering.turn_accel()`, параметр `turn_gain` | `entities/weapons/steering/` |
| Слежение за ярчайшей целью | `TargetTracker`, поле `tracker` у снаряда | `entities/weapons/tracking/` |
| Яркость свечения цели | `Trackable.glow`, `glow_towards()`, тег `glow` | `entities/sensors/trackable.gd` |
| Категории снарядов | `Category.TRACKING_GLOW`, `Category.TRACKING_SIGNAL`, `is_tracking()` | `weapon_definition.gd` |
| Защитная вспышка | `ShieldFlash`, `Trackable.is_flash` | `entities/weapons/flashes/` |
| Запас и выброс вспышек | `ShieldFlashKit`, `aircraft.shield_flash.charges`, `flash_count` | `entities/aircraft/components/shield_flash_kit.gd` |
| Кнопка вспышек | действие ввода `shield_flash`, команда `ControlInput.RELEASE_FLASH` | `project.godot`, `control_input.gd` |
| Устойчивость снаряда к вспышкам | `flash_resistance` | `steering_params.gd` |
| Радиус срабатывания рядом с целью | `hit_radius`, `ready_time` | `steering_params.gd` |
| Условный размер цели для радара | `radar_size`, `reference_size` | `aircraft_definition.gd`, `radar_definition.gd` |
| Предупреждение «вспышки вышли» | `flash_out` | `warning_system.gd` |
| Бомба свободного падения | `Bomb`, `heavy_drop` (`data/weapons/heavy_drop.tres`), `Category.BOMB`, `is_bomb()`, тег `drop` | `entities/weapons/bomb.gd` |
| Расчётная точка падения бомбы | `Bomb.predict_impact()`, `WeaponSystem.predict_bomb_impact()` | `bomb.gd`, `weapon_system.gd` |
| Режим оснащения ВОЗДУХ / ЗЕМЛЯ | `WeaponSystem.Mode.AIR`, `Mode.GROUND`, `mode()` | `weapon_system.gd` |
| Загрузка задания | `MissionDefinition.loadout`, `WeaponSystem.set_loadout()` | `mission_definition.gd`, `weapon_system.gd` |
| Наземная мишень | `GroundTarget`, группа `ground_target`, `MapZone.Kind.POINT` | `entities/targets/ground_target.gd` |
| Самолёты парка | `striker_s1` (истребитель), `wasp_w1` (лёгкий истребитель), `lancer_l2` (перехватчик), `anvil_a4` (штурмовик); класс — `role`: `fighter`, `interceptor`, `attack` | `data/aircraft/` |
| Радары самолётов | `fighter_radar`, `interceptor_radar`, `light_radar`, `attack_radar` | `data/radars/` |
| Силуэт самолёта вид сверху | `AircraftSilhouette`, `AircraftDefinition.silhouette`, `AircraftSilhouetteView` | `data/definitions/`, `ui/widgets/` |
| Форсаж есть / нет | `FlightModelParams.has_afterburner`, `burner_threshold()`, `max_thrust()` | `flight_model_params.gd` |
| Ангар и выбор самолёта | экран `hangar`, `GameSession.aircraft_id`, `MissionFlight.chosen_aircraft()` | `ui/screens/hangar/`, `scenes/mission/` |
| Раскладка загрузки по точкам | `WeaponSystem.fit_loadout()`, `default_stores()` | `weapon_system.gd` |
| AI-пилот | `AiPilotSource`, режимы `State.PATROL/PURSUIT/EVADE/RECOVER/TRANSIT` | `entities/aircraft/control/ai_pilot_source.gd` |
| Уровни AI-пилотов | `AiPilotProfile`; `cadet` (курсант), `veteran` (ветеран), `ace` (ас) | `data/definitions/`, `data/ai/` |
| Дуэль и противник в задании | `MissionDefinition.Kind.DUEL`, `enemies`, `EnemySpawn`; задания `duel_cadet`, `duel_veteran`, `duel_ace` | `data/definitions/`, `data/missions/` |
| Перехват и охраняемый объект | `MissionDefinition.Kind.INTERCEPT`, `protected_zone`, `protected_radius`, `MapZone.Kind.PROTECTED`, `MissionRunner.FailReason.BREACHED`; задания `intercept_strike`, `intercept_escort` | `data/definitions/`, `data/missions/`, `mission/` |
| Задача AI-пилота | `AiPilotSource.Task` (`FIGHT`, `TRANSIT`), `destination`, `cruise_speed`, сигнал `destination_reached`; `EnemySpawn.task`, `destination`, `required` (прикрытие — `false`) | `ai_pilot_source.gd`, `enemy_spawn.gd` |
| Сопровождение и ведомый | `MissionDefinition.Kind.ESCORT`, `escorted`, `escort_arrive_radius`, `MissionFlight.escorted_aircraft`, `MissionRunner.FailReason.ESCORT_LOST`, `register_delivered()`, `escort_points()`; `MapZone.Kind.DESTINATION`; группа `Aircraft.FRIENDLY_GROUP`; задания `escort_strike`, `escort_breakthrough` | `data/definitions/`, `data/missions/`, `mission/`, `scenes/mission/` |
| Патрулирование | `MissionDefinition.Kind.PATROL`, `route_points`, `route_radius`, `has_route()`; `MissionFlight.route`; `MissionRunner.route_reached`, `register_route_point()`; `EnemySpawn.trigger_point`; задания `patrol_border`, `patrol_far_line` | `data/definitions/`, `data/missions/`, `mission/`, `scenes/mission/` |
| Защита зоны | `MissionDefinition.Kind.DEFENSE`, `zone_strength`, `breach_limit()`, `wave_delays()`, `is_defense()`; `MissionRunner.breaches`, `zone_fraction()`, `wave()`, `zone_points()`, `FailReason.ZONE_DESTROYED`; `MissionFlight.SPENT_META`, `_on_enemy_reached()`; задания `defense_airfield`, `defense_ring` | `data/definitions/`, `data/missions/`, `mission/`, `scenes/mission/` |
| Обучение | `MissionDefinition.Kind.TRAINING`, `training_steps`, `is_training()`, `list_id()`; `TrainingStep` (`Goal`); `TrainingCoach` (инструктор); `MissionRunner.training_done`, `register_training_step()`; задания `training_flight`, `training_combat`, `training_bombing` | `data/definitions/`, `data/missions/`, `mission/`, `cockpit/hud/`, `ui/screens/` |
| Волны атак | `EnemySpawn.delay`, `attacks` (`Attack.PLAYER`, `Attack.ESCORTED`), `uses_projectiles`, `pilot_for_spawn()` | `enemy_spawn.gd` |
| Свой / чужой самолёт | `Aircraft.is_player`, `Aircraft.side` (`player`, `enemy`) | `entities/aircraft/aircraft.gd` |
| Помощь пушки и неконтактное попадание | `WeaponDefinition.aim_assist_deg`, `aim_assist_range`, `hit_radius`; `WeaponSystem.gun_assist_target()`, `gun_assist_direction()`, `lead_point_for()`; круг «ОГОНЬ» на прицеле | `weapon_system.gd`, `gun_ballistics.gd`, `hud.gd` |

Правило для нового кода: слово `projectile` означает снаряд, который сам доворачивает к цели. Для пуль пушки используй `bullet`.
