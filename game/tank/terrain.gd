extends RefCounted
## Identical height and bridge equations to the approved Pages world.mjs.
const HALF := 120.0
static func height(x: float,z: float) -> float:
	var long_wave := 2.9+1.25*sin(x*.027+z*.009)+1.35*cos(z*.039-x*.012)
	var hills := 2.5*exp(-(pow(x+68,2)+pow(z+76,2))/1150)+3.7*exp(-(pow(x-64,2)+pow(z-82,2))/1700)
	var detail := .32*sin(x*.105+z*.071)+.21*cos(z*.14-x*.045)
	var grade := 2.5+.15*sin((x-50)*.045)*smoothstep(40,60,absf(x-50))
	var h := lerpf(grade,long_wave+hills+detail,smoothstep(4.8,23,absf(z-12)))
	var r := Vector2((x-50)/33,(z-12)/26).length()
	return lerpf(-1.3+2*r*r,h,smoothstep(.66,1.21,r))

static func bridge(x: float,z: float) -> bool:
	return x>=10 and x<=90 and absf(z-12)<=4.6

static func deck(x: float,z: float) -> float:
	return maxf(height(x,z),2.5) if bridge(x,z) else height(x,z)

static func wet(x: float,z: float) -> bool:
	return not bridge(x,z) and Vector2((x-50)/36,(z-12)/29).length()<1 and height(x,z)<.55
