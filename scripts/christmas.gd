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
