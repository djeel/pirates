extends Node
## WeaponStats — Static data for PvP weapons

const WEAPONS = {
	"pistol": {
		"damage": 50.0,
		"fire_delay": 1.5,
		"reload_delay": 1.07,
		"max_ammo": 1,
		"spread": 0.05,
		"ray_dist": 100.0,
		"name": "Pistol"
	},
	"sniper": {
		"damage": 70.0,
		"fire_delay": 2.25,
		"reload_delay": 1.42,
		"max_ammo": 1,
		"spread": 0.0, # ADS spread
		"hipfire_spread": 0.5, # Hipfire inaccuracy - VERY high
		"ray_dist": 500.0,
		"name": "Eye of Reach"
	},
	"blunderbuss": {
		"damage": 10.0, # Per pellet (10 pellets)
		"pellets": 10,
		"fire_delay": 1.8,
		"reload_delay": 1.07,
		"max_ammo": 1,
		"spread": 0.2,
		"ray_dist": 15.0,
		"name": "Blunderbuss"
	}
}

const SWAP_TIME = 0.3
const COMBO_WINDOW = 0.25 # 2-tap time window
const BANANA_HEAL = 20.0
