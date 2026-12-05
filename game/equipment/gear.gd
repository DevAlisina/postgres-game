extends RefCounted
# Arena balance, in rounds, seconds, points and viewport pixels.
const ITEMS := [
	["R03",34,0.10,12,2.4,2],["Switchback",27,0.085,10,2.0,4],["Meridian",20,0.19,22,2.2,1],
	["Copperline",41,0.12,14,2.7,3],["Night Rail",14,0.29,33,2.1,1],
	["Foundry",7,0.78,8,2.6,25],["Twin Arc",3,0.26,11,1.6,31],["Breaker",9,0.48,7,3.0,21],
	["Kiln",5,0.91,12,2.4,18],["Ferry",6,0.57,9,2.1,29],
	["Courier",16,0.21,15,1.45,4],["Ember",9,0.37,26,1.6,3],["Finch",23,0.15,10,1.35,6],
	["Signal",11,0.26,19,1.7,2],["Anchor",7,0.49,35,1.9,3]]
const COLORS := ["#384858","#78523d","#4c6867","#625679","#506044"]
static func pellets(id: int) -> int:
	return 5 if id >= 5 and id < 10 else 1
