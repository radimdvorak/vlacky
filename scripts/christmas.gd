extends RefCounted
## Vánoční mód: kdy je prosinec a který stav světa z toho plyne.
## Měsíc bere ze systémových hodin, pokud ho test nebo render skript nepřepíše
## (`world.calendar_month`); hodiny se nikdy nemění.

const DECEMBER := 12


## The month to use: the override when it is a real month, otherwise the system clock.
static func month(override := 0) -> int:
	if override >= 1 and override <= 12: return override
	return int(Time.get_date_dict_from_system().month)


static func is_december(override := 0) -> bool:
	return month(override) == DECEMBER


## Where the snowman stands beside a feature, in the feature's own frame (Vector2.INF: none).
## Beside a cottage it stands right of the front, clear of the door, the walls and the exit
## where residents step out; beside a playground it stands past the fence on the right.
const SNOWMAN_SPOTS := {"cottage": Vector2(66, 36), "playground": Vector2(226, 96)}
## How close a tap must come to the snowman's feet, in the feature's frame.
const SNOWMAN_TAP_RADIUS := 26.0


static func snowman_spot(kind: String) -> Vector2:
	return SNOWMAN_SPOTS.get(kind, Vector2.INF)
